-- KIET WATCH WORLD FEATURES: pets, gifts, quizzes, XP and badges
-- Additive migration. Run once in Supabase SQL Editor.
begin;

create table if not exists public.kw_world_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  xp integer not null default 0 check (xp >= 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.kw_world_pets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  pet_name text not null default 'Bông' check (char_length(pet_name) between 1 and 20),
  species text not null default 'meo' check (species in ('meo','cho','tho','rong')),
  last_fed_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.kw_world_gifts (
  id uuid primary key default gen_random_uuid(),
  room_code text not null,
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  gift_type text not null check (gift_type in ('flower','crown','firework')),
  created_at timestamptz not null default now()
);
create index if not exists kw_world_gifts_room_idx on public.kw_world_gifts(room_code,created_at desc);
create table if not exists public.kw_world_quizzes (
  id uuid primary key default gen_random_uuid(),
  room_code text not null,
  creator_id uuid not null references auth.users(id) on delete cascade,
  question text not null check (char_length(question) between 5 and 240),
  options jsonb not null check (jsonb_typeof(options)='array' and jsonb_array_length(options) between 2 and 4),
  correct_index integer not null check (correct_index between 0 and 3),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists kw_world_one_active_quiz_per_room
  on public.kw_world_quizzes(room_code) where active=true;
create table if not exists public.kw_world_answers (
  quiz_id uuid not null references public.kw_world_quizzes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  answer_index integer not null check (answer_index between 0 and 3),
  correct boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (quiz_id,user_id)
);

alter table public.kw_world_profiles enable row level security;
alter table public.kw_world_pets enable row level security;
alter table public.kw_world_gifts enable row level security;
alter table public.kw_world_quizzes enable row level security;
alter table public.kw_world_answers enable row level security;

drop policy if exists kw_world_profiles_read on public.kw_world_profiles;
create policy kw_world_profiles_read on public.kw_world_profiles for select to authenticated using (true);
drop policy if exists kw_world_profiles_own_insert on public.kw_world_profiles;
create policy kw_world_profiles_own_insert on public.kw_world_profiles for insert to authenticated with check (auth.uid()=user_id);
drop policy if exists kw_world_pets_read on public.kw_world_pets;
create policy kw_world_pets_read on public.kw_world_pets for select to authenticated using (true);
drop policy if exists kw_world_gifts_read on public.kw_world_gifts;
create policy kw_world_gifts_read on public.kw_world_gifts for select to authenticated using (true);
drop policy if exists kw_world_quizzes_read on public.kw_world_quizzes;
create policy kw_world_quizzes_read on public.kw_world_quizzes for select to authenticated using (creator_id=auth.uid());
drop view if exists public.kw_world_quiz_public;
create view public.kw_world_quiz_public as select id,room_code,creator_id,question,options,active,created_at from public.kw_world_quizzes;
grant select on public.kw_world_quiz_public to authenticated;
drop policy if exists kw_world_answers_read on public.kw_world_answers;
create policy kw_world_answers_read on public.kw_world_answers for select to authenticated using (user_id=auth.uid());

create or replace function public.kw_world_action(p_action text, p_payload jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_uid uuid := auth.uid();
  v_room text := left(coalesce(p_payload->>'room_code',''),32);
  v_pet public.kw_world_pets%rowtype;
  v_quiz public.kw_world_quizzes%rowtype;
  v_options jsonb;
  v_answer integer;
  v_correct boolean;
  v_xp integer;
begin
  if v_uid is null then raise exception 'Vui lòng đăng nhập.'; end if;

  insert into public.kw_world_profiles(user_id) values(v_uid) on conflict(user_id) do nothing;

  if p_action='init' then
    insert into public.kw_world_pets(user_id) values(v_uid) on conflict(user_id) do nothing;
    select * into v_pet from public.kw_world_pets where user_id=v_uid;
    select xp into v_xp from public.kw_world_profiles where user_id=v_uid;
    return jsonb_build_object('ok',true,'xp',v_xp,'pet',to_jsonb(v_pet));
  elsif p_action='feed_pet' then
    insert into public.kw_world_pets(user_id) values(v_uid) on conflict(user_id) do nothing;
    select * into v_pet from public.kw_world_pets where user_id=v_uid for update;
    if v_pet.last_fed_at is not null and v_pet.last_fed_at > now()-interval '1 hour' then
      raise exception 'Thú cưng chỉ có thể cho ăn mỗi giờ một lần.';
    end if;
    update public.kw_world_pets set last_fed_at=now() where user_id=v_uid;
    update public.kw_world_profiles set xp=xp+5,updated_at=now() where user_id=v_uid returning xp into v_xp;
    return jsonb_build_object('ok',true,'xp',v_xp,'message','Đã cho thú cưng ăn! +5 XP');
  elsif p_action='rename_pet' then
    if char_length(trim(coalesce(p_payload->>'pet_name',''))) not between 1 and 20 then raise exception 'Tên thú cưng từ 1 đến 20 ký tự.'; end if;
    insert into public.kw_world_pets(user_id) values(v_uid) on conflict(user_id) do nothing;
    update public.kw_world_pets set pet_name=trim(p_payload->>'pet_name'),
      species=case when p_payload->>'species' in ('meo','cho','tho','rong') then p_payload->>'species' else species end
      where user_id=v_uid returning * into v_pet;
    return jsonb_build_object('ok',true,'pet',to_jsonb(v_pet));
  elsif p_action='gift' then
    if v_room='' or p_payload->>'recipient_id' is null or (p_payload->>'recipient_id')::uuid=v_uid then
      raise exception 'Chọn một thành viên khác trong phòng để tặng quà.';
    end if;
    if p_payload->>'gift_type' not in ('flower','crown','firework') then raise exception 'Loại quà không hợp lệ.'; end if;
    insert into public.kw_world_gifts(room_code,sender_id,recipient_id,gift_type)
      values(v_room,v_uid,(p_payload->>'recipient_id')::uuid,p_payload->>'gift_type');
    return jsonb_build_object('ok',true,'message','Đã gửi quà!');
  elsif p_action='create_quiz' then
    if v_room='' then raise exception 'Không xác định được phòng.'; end if;
    v_options:=p_payload->'options';
    if jsonb_typeof(v_options)<>'array' or jsonb_array_length(v_options) not between 2 and 4 then raise exception 'Cần từ 2 đến 4 đáp án.'; end if;
    if (p_payload->>'correct_index')::integer<0 or (p_payload->>'correct_index')::integer>=jsonb_array_length(v_options) then raise exception 'Chọn đáp án đúng trong các đáp án đã nhập.'; end if;
    if char_length(trim(coalesce(p_payload->>'question',''))) not between 5 and 240 then raise exception 'Câu hỏi từ 5 đến 240 ký tự.'; end if;
    insert into public.kw_world_quizzes(room_code,creator_id,question,options,correct_index)
      values(v_room,v_uid,trim(p_payload->>'question'),v_options,(p_payload->>'correct_index')::integer)
      returning * into v_quiz;
    return jsonb_build_object('ok',true,'quiz',to_jsonb(v_quiz));
  elsif p_action='answer_quiz' then
    select * into v_quiz from public.kw_world_quizzes
      where id=(p_payload->>'quiz_id')::uuid and active=true for update;
    if not found then raise exception 'Câu đố đã kết thúc hoặc không tồn tại.'; end if;
    v_answer:=(p_payload->>'answer_index')::integer;
    if v_answer<0 or v_answer>=jsonb_array_length(v_quiz.options) then raise exception 'Đáp án không hợp lệ.'; end if;
    v_correct:=v_answer=v_quiz.correct_index;
    insert into public.kw_world_answers(quiz_id,user_id,answer_index,correct)
      values(v_quiz.id,v_uid,v_answer,v_correct);
    if v_correct then
      update public.kw_world_profiles set xp=xp+10,updated_at=now() where user_id=v_uid returning xp into v_xp;
    else
      select xp into v_xp from public.kw_world_profiles where user_id=v_uid;
    end if;
    return jsonb_build_object('ok',true,'correct',v_correct,'xp',v_xp,'message',case when v_correct then 'Chính xác! +10 XP' else 'Chưa đúng, cố gắng lần sau nhé.' end);
  elsif p_action='close_quiz' then
    update public.kw_world_quizzes set active=false
      where id=(p_payload->>'quiz_id')::uuid and creator_id=v_uid and active=true
      returning * into v_quiz;
    if not found then raise exception 'Chỉ người tạo câu đố mới được kết thúc.'; end if;
    return jsonb_build_object('ok',true);
  else
    raise exception 'Thao tác không hợp lệ.';
  end if;
end;
$$;
revoke all on function public.kw_world_action(text,jsonb) from public;
grant execute on function public.kw_world_action(text,jsonb) to authenticated;
commit;
