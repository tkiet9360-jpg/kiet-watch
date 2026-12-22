-- KIET WATCH - TIEN LEN MIEN NAM (2-4 nguoi)
-- Chay mot lan trong Supabase SQL Editor. Tao bang/function rieng, khong sua game cu.
begin;

create table if not exists public.kw_tienlen_games (
  room_code text primary key,
  state jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.kw_tienlen_games enable row level security;
revoke all on public.kw_tienlen_games from anon, authenticated;

create or replace function public.kw_tienlen_combo(p_cards jsonb)
returns jsonb
language plpgsql immutable
set search_path = public, pg_temp
as $$
declare
  n int;
  ranks int[];
  suits int[];
  r int;
  s int;
  distinct_r int;
  distinct_s int;
  hi int;
  lo int;
  typ text;
begin
  if jsonb_typeof(p_cards) <> 'array' then return null; end if;
  n := jsonb_array_length(p_cards);
  if n < 1 or n > 13 then return null; end if;
  if exists (
    select 1 from jsonb_array_elements(p_cards) c
    where jsonb_typeof(c) <> 'object'
       or coalesce(c->>'r','') !~ '^(3|4|5|6|7|8|9|10|11|12|13|14|15)$'
       or coalesce(c->>'s','') !~ '^[0-3]$'
  ) then return null; end if;
  if (select count(distinct (c->>'r')||':'||(c->>'s')) from jsonb_array_elements(p_cards) c) <> n then return null; end if;
  select array_agg((c->>'r')::int order by (c->>'r')::int),
         array_agg((c->>'s')::int order by (c->>'r')::int,(c->>'s')::int),
         count(distinct (c->>'r')::int),count(distinct (c->>'s')::int),
         max((c->>'r')::int),min((c->>'r')::int)
    into ranks,suits,distinct_r,distinct_s,hi,lo
    from jsonb_array_elements(p_cards) c;

  if n=1 then typ:='single';
  elsif n=2 and distinct_r=1 then typ:='pair';
  elsif n=3 and distinct_r=1 then typ:='triple';
  elsif n=4 and distinct_r=1 then typ:='four';
  elsif distinct_r=n and hi<15 and hi-lo=n-1
        and (select count(*) from unnest(ranks) x where x=15)=0 then typ:='straight';
  elsif n>=6 and n%2=0 and distinct_r=n/2
        and (select count(*) from (select (c->>'r')::int rr,count(*) cc from jsonb_array_elements(p_cards) c group by 1) q where cc<>2)=0
        and hi<15 and hi-lo=n/2-1 then typ:='consecutive_pairs';
  else return null;
  end if;
  return jsonb_build_object('type',typ,'high',hi,'length',n,'suit',coalesce((select max((c->>'s')::int) from jsonb_array_elements(p_cards) c where (c->>'r')::int=hi),0));
end;
$$;

create or replace function public.kw_tienlen_action(
  p_room text,
  p_action text,
  p_payload jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  uid uuid := auth.uid();
  st jsonb;
  ps jsonb;
  me jsonb;
  pid text;
  host_id text;
  order_ids text[];
  nplayers int;
  mypos int;
  nextpos int;
  nextid text;
  hand jsonb;
  chosen jsonb;
  combo jsonb;
  lastcombo jsonb;
  lastcards jsonb;
  lastplayer text;
  pass_count int;
  winner text;
  deck jsonb;
  public_players jsonb;
  item jsonb;
  k text;
  same_type boolean;
  beats boolean := false;
  rank_counts jsonb;
  i int;
  j int;
  r int;
  s int;
  tmp jsonb;
  result_state jsonb;
begin
  if uid is null then raise exception 'Ban can dang nhap.'; end if;
  if p_room is null or p_room !~ '^[A-Z0-9]{4,12}$' then raise exception 'Ma phong khong hop le.'; end if;
  if p_action not in ('state','join','start','play','pass','leave') then raise exception 'Thao tac khong hop le.'; end if;

  if p_action='join' then
    insert into public.kw_tienlen_games(room_code,state)
    values(p_room,jsonb_build_object(
      'host',uid::text,'players','[]'::jsonb,'started',false,'firstLead',false,'turn',null,
      'pile','[]'::jsonb,'lastPlayer',null,'lastCombo',null,'passes',0,'winner',null
    )) on conflict(room_code) do nothing;
  end if;

  select state into st from public.kw_tienlen_games where room_code=p_room for update;
  if st is null then
    if p_action='state' then
      return jsonb_build_object('game','tienlen','state',jsonb_build_object('players','[]'::jsonb,'started',false,'turn',null,'pile','[]'::jsonb,'lastPlayer',null,'lastCombo',null,'passes',0,'winner',null,'host',null,'myHand','[]'::jsonb));
    end if;
    raise exception 'Chua co ban Tien Len trong phong. Hay bam Tham gia.';
  end if;

  ps:=coalesce(st->'players','[]'::jsonb);
  host_id:=st->>'host';
  pid:=uid::text;
  nplayers:=jsonb_array_length(ps);
  mypos:=null;
  for i in 0..greatest(nplayers-1,0) loop
    if nplayers>0 and ps->i->>'id'=pid then mypos:=i; exit; end if;
  end loop;

  if p_action='join' then
    if coalesce((st->>'started')::boolean,false) then raise exception 'Van da bat dau, khong the vao them.'; end if;
    if mypos is null then
      if nplayers>=4 then raise exception 'Phong Tien Len da du 4 nguoi.'; end if;
      ps:=ps||jsonb_build_array(jsonb_build_object('id',pid,'name',left(coalesce(p_payload->>'name','Nguoi choi'),32),'hand','[]'::jsonb));
      st:=jsonb_set(st,'{players}',ps);
    end if;

  elsif p_action='leave' then
    if coalesce((st->>'started')::boolean,false) then raise exception 'Khong the roi giua van dang dien ra.'; end if;
    if mypos is null then raise exception 'Ban chua tham gia.'; end if;
    select coalesce(jsonb_agg(v order by ord),'[]'::jsonb) into ps
      from jsonb_array_elements(ps) with ordinality e(v,ord) where v->>'id'<>pid;
    st:=jsonb_set(st,'{players}',ps);
    if host_id=pid then
      if jsonb_array_length(ps)>0 then st:=jsonb_set(st,'{host}',to_jsonb(ps->0->>'id'));
      else st:=jsonb_set(st,'{host}', 'null'::jsonb); end if;
    end if;

  elsif p_action='start' then
    if pid<>host_id then raise exception 'Chi chu phong tao ban moi duoc bat dau.'; end if;
    if coalesce((st->>'started')::boolean,false) then raise exception 'Van da bat dau.'; end if;
    nplayers:=jsonb_array_length(ps);
    if nplayers<2 or nplayers>4 then raise exception 'Can tu 2 den 4 nguoi de bat dau.'; end if;
    deck:='[]'::jsonb;
    for r in 3..15 loop
      for s in 0..3 loop
        deck:=deck||jsonb_build_array(jsonb_build_object('r',r,'s',s));
      end loop;
    end loop;
    -- Fisher-Yates shuffle
    for i in reverse 52..2 loop
      j:=1+floor(random()*i)::int;
      tmp:=deck->(i-1);
      deck:=jsonb_set(deck,array[(i-1)::text],deck->(j-1),false);
      deck:=jsonb_set(deck,array[(j-1)::text],tmp,false);
    end loop;
    order_ids:='{}';
    for i in 0..nplayers-1 loop
      order_ids:=array_append(order_ids,ps->i->>'id');
      hand:='[]'::jsonb;
      for j in 0..12 loop hand:=hand||jsonb_build_array(deck->(i*13+j)); end loop;
      ps:=jsonb_set(ps,array[i::text,'hand'],hand,false);
    end loop;
    -- First player holding 3 of spades starts.
    nextid:=null;
    for i in 0..nplayers-1 loop
      if exists(select 1 from jsonb_array_elements(ps->i->'hand') c where (c->>'r')::int=3 and (c->>'s')::int=0) then nextid:=ps->i->>'id'; exit; end if;
    end loop;
    st:=jsonb_set(st,'{players}',ps);
    st:=jsonb_set(st,'{started}','true'::jsonb);
    st:=jsonb_set(st,'{turn}',to_jsonb(nextid));
    st:=jsonb_set(st,'{pile}','[]'::jsonb);
    st:=jsonb_set(st,'{lastPlayer}','null'::jsonb);
    st:=jsonb_set(st,'{lastCombo}','null'::jsonb);
    st:=jsonb_set(st,'{passes}','0'::jsonb);
    st:=jsonb_set(st,'{winner}','null'::jsonb);\n    st:=jsonb_set(st,'{firstLead}','false'::jsonb);

  elsif p_action in ('play','pass') then
    if mypos is null then raise exception 'Ban chua tham gia ban Tien Len.'; end if;
    if not coalesce((st->>'started')::boolean,false) then raise exception 'Chu phong chua bat dau van.'; end if;
    if st->>'winner' is not null and st->>'winner'<>'null' then raise exception 'Van da ket thuc.'; end if;
    if st->>'turn'<>pid then raise exception 'Chua den luot cua ban.'; end if;
    hand:=ps->mypos->'hand';
    lastcards:=coalesce(st->'lastCombo'->'cards','[]'::jsonb);
    lastplayer:=st->>'lastPlayer';
    if p_action='play' then
      chosen:=p_payload->'cards';
      combo:=public.kw_tienlen_combo(chosen);
      if combo is null then raise exception 'Bo bai khong hop le. Chi ho tro le, doi, ba, tu quy, sanh va doi thong.'; end if;
      if jsonb_array_length(chosen)>jsonb_array_length(hand) then raise exception 'Ban khong du la bai nay.'; end if;
      for i in 0..jsonb_array_length(chosen)-1 loop
        if not exists(select 1 from jsonb_array_elements(hand) c where c->>'r'=chosen->i->>'r' and c->>'s'=chosen->i->>'s') then
          raise exception 'La bai khong nam trong tay ban.';
        end if;
      end loop;
      if lastplayer is not null and lastplayer<>'null' and lastplayer<>pid then
        lastcombo:=st->'lastCombo'->'combo';
        same_type:=combo->>'type'=lastcombo->>'type' and (combo->>'length')::int=(lastcombo->>'length')::int;
        if same_type then
          beats:=(combo->>'high')::int>(lastcombo->>'high')::int
            or ((combo->>'high')::int=(lastcombo->>'high')::int and (combo->>'suit')::int>(lastcombo->>'suit')::int);
        elsif combo->>'type'='four' and lastcombo->>'type'='single' and (lastcombo->>'high')::int=15 then
          beats:=true;
        elsif combo->>'type'='consecutive_pairs' and lastcombo->>'type'='single' and (lastcombo->>'high')::int=15 then
          beats:=true;
        elsif combo->>'type'='consecutive_pairs' and lastcombo->>'type'='pair' and (lastcombo->>'high')::int=15 then
          beats:=true;
        elsif combo->>'type'='four' and lastcombo->>'type'='pair' and (lastcombo->>'high')::int=15 then
          beats:=true;
        end if;
        if not beats then raise exception 'Bo bai khong chat duoc luot truoc.'; end if;
      else
        -- First lead of the round must contain 3 of spades.
        if coalesce((st->>'firstLead')::boolean,false)=false then
          if not exists(select 1 from jsonb_array_elements(chosen) c where (c->>'r')::int=3 and (c->>'s')::int=0) then
            raise exception 'Luot dau tien phai danh la 3 bich.';
          end if;
        end if;
      end if;
      select coalesce(jsonb_agg(h order by ord),'[]'::jsonb) into hand
      from jsonb_array_elements(hand) with ordinality e(h,ord)
      where not exists(select 1 from jsonb_array_elements(chosen) c where c->>'r'=h->>'r' and c->>'s'=h->>'s');
      ps:=jsonb_set(ps,array[mypos::text,'hand'],hand,false);
      st:=jsonb_set(st,'{players}',ps);
      st:=jsonb_set(st,'{pile}',coalesce(st->'pile','[]'::jsonb)||jsonb_build_array(jsonb_build_object('player',pid,'name',ps->mypos->>'name','cards',chosen)));
      st:=jsonb_set(st,'{lastPlayer}',to_jsonb(pid));\n      st:=jsonb_set(st,'{firstLead}','true'::jsonb);
      st:=jsonb_set(st,'{lastCombo}',jsonb_build_object('cards',chosen,'combo',combo));
      st:=jsonb_set(st,'{passes}','0'::jsonb);
      if jsonb_array_length(hand)=0 then st:=jsonb_set(st,'{winner}',to_jsonb(pid)); end if;
    else
      if lastplayer is null or lastplayer='null' or lastplayer=pid then raise exception 'Ban dang dan dau, khong the bo luot.'; end if;
      st:=jsonb_set(st,'{passes}',to_jsonb(coalesce((st->>'passes')::int,0)+1));
    end if;

    if st->>'winner' is null or st->>'winner'='null' then
      nplayers:=jsonb_array_length(ps);
      order_ids:='{}';
      for i in 0..nplayers-1 loop order_ids:=array_append(order_ids,ps->i->>'id'); end loop;
      mypos:=array_position(order_ids,pid);
      if p_action='pass' and (st->>'passes')::int>=nplayers-1 then
        st:=jsonb_set(st,'{turn}',to_jsonb(lastplayer));
        st:=jsonb_set(st,'{lastPlayer}','null'::jsonb);
        st:=jsonb_set(st,'{lastCombo}','null'::jsonb);
        st:=jsonb_set(st,'{passes}','0'::jsonb);
      else
        nextpos:=mypos;
        for i in 1..nplayers loop
          nextpos:=(nextpos % nplayers)+1;
          nextid:=order_ids[nextpos];
          if exists(select 1 from jsonb_array_elements(ps) p where p->>'id'=nextid and jsonb_array_length(p->'hand')>0) then exit; end if;
        end loop;
        st:=jsonb_set(st,'{turn}',to_jsonb(nextid));
      end if;
    end if;
  elsif p_action='state' then
    null;
  end if;

  update public.kw_tienlen_games set state=st,updated_at=now() where room_code=p_room;

  public_players:='[]'::jsonb;
  for i in 0..jsonb_array_length(coalesce(st->'players','[]'::jsonb))-1 loop
    item:=st->'players'->i;
    if item->>'id'=pid then
      public_players:=public_players||jsonb_build_array(jsonb_build_object('id',item->>'id','name',item->>'name','cardsLeft',jsonb_array_length(item->'hand'),'hand',item->'hand'));
    else
      public_players:=public_players||jsonb_build_array(jsonb_build_object('id',item->>'id','name',item->>'name','cardsLeft',jsonb_array_length(item->'hand')));
    end if;
  end loop;
  result_state:=jsonb_build_object(
    'host',st->'host','players',public_players,'started',st->'started','turn',st->'turn',
    'pile',coalesce(st->'pile','[]'::jsonb),'lastPlayer',st->'lastPlayer',
    'lastCombo',st->'lastCombo','passes',st->'passes','winner',st->'winner',
    'myHand',coalesce((select p->'hand' from jsonb_array_elements(st->'players') p where p->>'id'=pid),'[]'::jsonb)
  );
  return jsonb_build_object('game','tienlen','state',result_state);
end;
$$;

revoke all on function public.kw_tienlen_action(text,text,jsonb) from public, anon;
grant execute on function public.kw_tienlen_action(text,text,jsonb) to authenticated;
revoke all on function public.kw_tienlen_combo(jsonb) from public, anon, authenticated;
commit;
