-- KIET WATCH authoritative multiplayer games v1
-- Run once in Supabase SQL Editor. Does not modify existing tables or user data.
begin;

create table if not exists public.kw_game_sessions (
  room_code text not null,
  game text not null check (game in ('caro','bship')),
  state jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (room_code, game)
);
alter table public.kw_game_sessions enable row level security;
revoke all on public.kw_game_sessions from anon, authenticated;
create or replace function public.kw_validate_bship_fleet(p_cells jsonb)
returns boolean
language plpgsql immutable
set search_path = public, pg_temp
as $$
declare
  cells int[];
  remaining int[];
  component int[];
  frontier int[];
  next_frontier int[];
  v int;
  n int;
  r int;
  c int;
  rr int;
  cc int;
  candidate int;
  lengths int[] := '{}';
  expected int[] := array[2,3,3,4,5];
begin
  if jsonb_typeof(p_cells) <> 'array' or jsonb_array_length(p_cells) <> 17 then return false; end if;
  select array_agg(x::int order by x::int) into cells
  from jsonb_array_elements_text(p_cells) e(x)
  where x ~ '^[0-9]{1,2}$' and x::int between 0 and 99;
  if cells is null or cardinality(cells) <> 17 then return false; end if;
  if (select count(distinct x) from unnest(cells) x) <> 17 then return false; end if;
  remaining := cells;
  while cardinality(remaining) > 0 loop
    v := remaining[1];
    component := array[v];
    frontier := array[v];
    remaining := array_remove(remaining,v);
    while cardinality(frontier) > 0 loop
      next_frontier := '{}';
      foreach n in array frontier loop
        r := n / 10; c := n % 10;
        foreach candidate in array remaining loop
          rr := candidate / 10; cc := candidate % 10;
          if candidate = any(remaining) and ((abs(rr-r)=1 and cc=c) or (abs(cc-c)=1 and rr=r)) then
            component := array_append(component,candidate);
            next_frontier := array_append(next_frontier,candidate);
            remaining := array_remove(remaining,candidate);
          end if;
        end loop;
      end loop;
      frontier := next_frontier;
    end loop;
    if cardinality(component) not in (2,3,4,5) then return false; end if;
    if (select count(distinct x/10) from unnest(component) x) > 1
       and (select count(distinct x%10) from unnest(component) x) > 1 then return false; end if;
    lengths := array_append(lengths,cardinality(component));
  end loop;
  select array_agg(x order by x) into lengths from unnest(lengths) x;
  return lengths = expected;
exception when others then
  return false;
end;
$$;

create or replace function public.kw_game_action(
  p_room text,
  p_game text,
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
  players jsonb;
  player jsonb;
  side text;
  other_side text;
  mark text;
  idx int;
  cells jsonb;
  shots jsonb;
  hits jsonb;
  shipcells jsonb;
  enemyships jsonb;
  turn_side text;
  win_side text;
  started timestamptz;
  i int;
  hit boolean;
  result jsonb;
  safe_players jsonb;
begin
  if uid is null then raise exception 'Bạn cần đăng nhập.'; end if;
  if p_room is null or p_room !~ '^[A-Z0-9]{4,12}$' then raise exception 'Mã phòng không hợp lệ.'; end if;
  if p_game is null or p_game not in ('caro','bship') then raise exception 'Game không hợp lệ.'; end if;
  if p_action not in ('state','join','move','fire','reset') then raise exception 'Thao tác không hợp lệ.'; end if;

  insert into public.kw_game_sessions(room_code,game,state)
  values(p_room,p_game,
    case when p_game='caro'
      then jsonb_build_object('players','{}'::jsonb,'cells',jsonb_build_array(),'turn','X','winner','','startedAt',null)
      else jsonb_build_object('players','{}'::jsonb,'shots',jsonb_build_object('1','[]'::jsonb,'2','[]'::jsonb),'hits',jsonb_build_object('1','[]'::jsonb,'2','[]'),'turn','1','winner','0','startedAt',null)
    end)
  on conflict do nothing;

  select state into st from public.kw_game_sessions
   where room_code=p_room and game=p_game for update;
  players := coalesce(st->'players','{}'::jsonb);

  if p_action='join' then
    if p_game='caro' then
      mark := upper(coalesce(p_payload->>'mark',''));
      if mark not in ('X','O') then raise exception 'Chọn X hoặc O.'; end if;
      if players ? mark and players->mark->>'id' <> uid::text then raise exception 'Quân này đã có người chọn.'; end if;
      if exists(select 1 from jsonb_each(players) e where e.value->>'id'=uid::text and e.key<>mark) then raise exception 'Mỗi người chỉ được chọn một quân.'; end if;
      players := jsonb_set(players,array[mark],jsonb_build_object('id',uid::text,'name',left(coalesce(p_payload->>'name','Người chơi'),40)),true);
      st := jsonb_set(st,'{players}',players);
    else
      side := coalesce(p_payload->>'side','');
      if side not in ('1','2') then raise exception 'Vị trí không hợp lệ.'; end if;
      if players ? side and players->side->>'id' <> uid::text then raise exception 'Vị trí này đã có người.'; end if;
      if exists(select 1 from jsonb_each(players) e where e.value->>'id'=uid::text and e.key<>side) then raise exception 'Bạn đã giữ vị trí còn lại.'; end if;
      if not (players ? side) then
        shipcells := p_payload->'ships';
        if not public.kw_validate_bship_fleet(shipcells) then raise exception 'Bố trí hạm đội không hợp lệ (cần tàu 5,4,3,3,2 ô thẳng hàng).'; end if;
        players := jsonb_set(players,array[side],jsonb_build_object('id',uid::text,'name',left(coalesce(p_payload->>'name','Người chơi'),40),'ships',shipcells),true);
      end if;
      st := jsonb_set(st,'{players}',players);
      if players ? '1' and players ? '2' and st->>'startedAt' is null then st:=jsonb_set(st,'{startedAt}',to_jsonb(clock_timestamp())); end if;
    end if;

  elsif p_action='move' and p_game='caro' then
    mark := upper(coalesce(p_payload->>'mark',''));
    if mark not in ('X','O') or players->mark->>'id' <> uid::text then raise exception 'Bạn không sở hữu quân này.'; end if;
    if players->'X' is null or players->'O' is null then raise exception 'Cần đủ hai người chơi.'; end if;
    if coalesce(st->>'winner','') <> '' then raise exception 'Ván đã kết thúc.'; end if;
    if coalesce(st->>'turn','X') <> mark then raise exception 'Chưa đến lượt bạn.'; end if;
    if jsonb_array_length(coalesce(st->'cells','[]'::jsonb))=0 then
      cells := (select jsonb_agg(''::text order by n) from generate_series(1,225) n);
      st:=jsonb_set(st,'{cells}',cells);
    end if;
    idx := (p_payload->>'index')::int;
    if idx<0 or idx>=225 then raise exception 'Ô cờ không hợp lệ.'; end if;
    if st->'cells'->>idx <> '' then raise exception 'Ô này đã có quân.'; end if;
    cells := jsonb_set(st->'cells',array[idx::text],to_jsonb(mark),false);
    st:=jsonb_set(st,'{cells}',cells);
    if st->>'startedAt' is null then st:=jsonb_set(st,'{startedAt}',to_jsonb(clock_timestamp())); end if;
    -- Five or more contiguous marks through the last move.
    for i in 1..4 loop
      declare dr int; dc int; cnt int:=1; k int; r int:=idx/15; c int:=idx%15; nr int; nc int;
      begin
        if i=1 then dr:=0;dc:=1; elsif i=2 then dr:=1;dc:=0; elsif i=3 then dr:=1;dc:=1; else dr:=1;dc:=-1; end if;
        for k in -1..1 by 2 loop
          nr:=r+dr*k; nc:=c+dc*k;
          while nr between 0 and 14 and nc between 0 and 14 and cells->>((nr*15)+nc)=mark loop
            cnt:=cnt+1; nr:=nr+dr*k; nc:=nc+dc*k;
          end loop;
        end loop;
        if cnt>=5 then st:=jsonb_set(st,'{winner}',to_jsonb(mark)); exit; end if;
      end;
    end loop;
    if coalesce(st->>'winner','')='' and not exists(select 1 from jsonb_array_elements_text(cells) as e(value) where e.value='') then st:=jsonb_set(st,'{winner}',to_jsonb('draw')); end if;
    if coalesce(st->>'winner','')='' then st:=jsonb_set(st,'{turn}',to_jsonb(case when mark='X' then 'O' else 'X' end)); end if;

  elsif p_action='fire' and p_game='bship' then
    side:=case when players->'1'->>'id'=uid::text then '1' when players->'2'->>'id'=uid::text then '2' else '' end;
    if side='' then raise exception 'Bạn chưa tham gia ván Bắn tàu.'; end if;
    if not (players ? '1' and players ? '2') then raise exception 'Cần đủ hai người chơi.'; end if;
    if coalesce(st->>'winner','0')<>'0' then raise exception 'Ván đã kết thúc.'; end if;
    if st->>'turn'<>side then raise exception 'Chưa đến lượt bắn.'; end if;
    idx:=(p_payload->>'index')::int;
    if idx<0 or idx>=100 then raise exception 'Ô bắn không hợp lệ.'; end if;
    shots:=coalesce(st->'shots','{"1":[],"2":[]}'); hits:=coalesce(st->'hits','{"1":[],"2":[]}');
    if exists(select 1 from jsonb_array_elements_text(shots->side) as e(value) where e.value::int=idx) then raise exception 'Bạn đã bắn ô này rồi.'; end if;
    other_side:=case when side='1' then '2' else '1' end;
    enemyships:=players->other_side->'ships';
    hit:=exists(select 1 from jsonb_array_elements_text(enemyships) as e(value) where e.value::int=idx);
    shots:=jsonb_set(shots,array[side],(shots->side)||jsonb_build_array(idx));
    if hit then hits:=jsonb_set(hits,array[side],(hits->side)||jsonb_build_array(idx)); end if;
    st:=jsonb_set(st,'{shots}',shots); st:=jsonb_set(st,'{hits}',hits);
    if jsonb_array_length(hits->side)=17 then st:=jsonb_set(st,'{winner}',to_jsonb(side));
    else st:=jsonb_set(st,'{turn}',to_jsonb(other_side)); end if;

  elsif p_action='reset' then
    if p_game='caro' then
      if coalesce(st->>'winner','')='' then raise exception 'Chỉ được chơi lại sau khi ván kết thúc.'; end if;
      if not exists(select 1 from jsonb_each(players) e where e.value->>'id'=uid::text) then raise exception 'Chỉ người chơi trong ván mới được đặt lại.'; end if;
      st:=jsonb_build_object('players','{}'::jsonb,'cells','[]'::jsonb,'turn','X','winner','','startedAt',null);
    else
      if coalesce(st->>'winner','0')='0' then raise exception 'Chỉ được chơi lại sau khi có người thắng.'; end if;
      if not exists(select 1 from jsonb_each(players) e where e.value->>'id'=uid::text) then raise exception 'Chỉ người chơi trong ván mới được đặt lại.'; end if;
      st:=jsonb_build_object('players','{}'::jsonb,'shots',jsonb_build_object('1','[]'::jsonb,'2','[]'::jsonb),'hits',jsonb_build_object('1','[]'::jsonb,'2','[]'),'turn','1','winner','0','startedAt',null);
    end if;
  end if;

  update public.kw_game_sessions set state=st,updated_at=now() where room_code=p_room and game=p_game;

  if p_game='caro' then
    return jsonb_build_object('game','caro','state',st);
  end if;
  -- Never return the opposing fleet to this player.
  safe_players:='{}'::jsonb;
  for side in select jsonb_object_keys(players) loop
    player:=players->side;
    if player->>'id'=uid::text then
      safe_players:=jsonb_set(safe_players,array[side],player,true);
    else
      safe_players:=jsonb_set(safe_players,array[side],jsonb_build_object('id',player->>'id','name',player->>'name','ships','[]'::jsonb),true);
    end if;
  end loop;
  result:=jsonb_build_object('players',safe_players,'shots',coalesce(st->'shots','{"1":[],"2":[]}'),
    'hits',coalesce(st->'hits','{"1":[],"2":[]}'),'turn',coalesce(st->>'turn','1'),
    'winner',coalesce(st->>'winner','0'),'startedAt',st->'startedAt');
  return jsonb_build_object('game','bship','state',result);
end;
$$;

revoke all on function public.kw_game_action(text,text,text,jsonb) from public, anon;
grant execute on function public.kw_game_action(text,text,text,jsonb) to authenticated;
revoke all on function public.kw_validate_bship_fleet(jsonb) from public, anon, authenticated;
commit;
