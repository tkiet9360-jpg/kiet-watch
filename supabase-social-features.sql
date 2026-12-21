-- KIET WATCH: social, notifications, leaderboard and admin audit
-- Run this once in Supabase Dashboard > SQL Editor > New query.
create table if not exists public.kw_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Người xem' check (char_length(display_name) between 1 and 25),
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.kw_friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint kw_friendships_not_self check (requester_id <> addressee_id),
  constraint kw_friendships_unique_pair unique (requester_id, addressee_id)
);

create table if not exists public.kw_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  kind text not null,
  title text not null,
  body text not null default '',
  metadata jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.kw_game_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default 'Người xem',
  game text not null check (game in ('Caro','Bắn tàu')),
  outcome text not null check (outcome in ('win','loss','draw')),
  room_code text,
  created_at timestamptz not null default now()
);

create table if not exists public.kw_admin_audit (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete cascade,
  action text not null,
  target_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists kw_friendships_addressee_status_idx on public.kw_friendships(addressee_id,status);
create index if not exists kw_friendships_requester_status_idx on public.kw_friendships(requester_id,status);
create index if not exists kw_notifications_recipient_created_idx on public.kw_notifications(recipient_id,created_at desc);
create index if not exists kw_game_results_created_idx on public.kw_game_results(created_at desc);
create index if not exists kw_game_results_user_idx on public.kw_game_results(user_id,game,outcome);

alter table public.kw_profiles enable row level security;
alter table public.kw_friendships enable row level security;
alter table public.kw_notifications enable row level security;
alter table public.kw_game_results enable row level security;
alter table public.kw_admin_audit enable row level security;

drop policy if exists "kw_profiles_read_authenticated" on public.kw_profiles;
create policy "kw_profiles_read_authenticated" on public.kw_profiles for select to authenticated using (true);
drop policy if exists "kw_profiles_insert_own" on public.kw_profiles;
create policy "kw_profiles_insert_own" on public.kw_profiles for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "kw_profiles_update_own" on public.kw_profiles;
create policy "kw_profiles_update_own" on public.kw_profiles for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "kw_friendships_read_participants" on public.kw_friendships;
create policy "kw_friendships_read_participants" on public.kw_friendships for select to authenticated using (auth.uid() = requester_id or auth.uid() = addressee_id);
drop policy if exists "kw_friendships_request_own" on public.kw_friendships;
create policy "kw_friendships_request_own" on public.kw_friendships for insert to authenticated with check (auth.uid() = requester_id and status = 'pending');
drop policy if exists "kw_friendships_update_addressee" on public.kw_friendships;
create policy "kw_friendships_update_addressee" on public.kw_friendships for update to authenticated using (auth.uid() = addressee_id and status = 'pending') with check (auth.uid() = addressee_id and status in ('accepted','declined'));

create or replace function public.kw_guard_friendship_update()
returns trigger language plpgsql as $kw$
begin
  if new.requester_id <> old.requester_id or new.addressee_id <> old.addressee_id then
    raise exception 'Friendship participants cannot be changed';
  end if;
  if auth.uid() <> old.addressee_id or old.status <> 'pending' or new.status not in ('accepted','declined') then
    raise exception 'Only the recipient can accept or decline a pending request';
  end if;
  return new;
end;
$kw$;
drop trigger if exists kw_friendships_guard_update on public.kw_friendships;
create trigger kw_friendships_guard_update before update on public.kw_friendships for each row execute function public.kw_guard_friendship_update();

drop policy if exists "kw_notifications_read_own" on public.kw_notifications;
create policy "kw_notifications_read_own" on public.kw_notifications for select to authenticated using (auth.uid() = recipient_id);
drop policy if exists "kw_notifications_insert_actor" on public.kw_notifications;
create policy "kw_notifications_insert_actor" on public.kw_notifications for insert to authenticated with check (auth.uid() = actor_id);
drop policy if exists "kw_notifications_update_own" on public.kw_notifications;
create policy "kw_notifications_update_own" on public.kw_notifications for update to authenticated using (auth.uid() = recipient_id) with check (auth.uid() = recipient_id);

drop policy if exists "kw_game_results_read_authenticated" on public.kw_game_results;
create policy "kw_game_results_read_authenticated" on public.kw_game_results for select to authenticated using (true);
drop policy if exists "kw_game_results_insert_own" on public.kw_game_results;
create policy "kw_game_results_insert_own" on public.kw_game_results for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "kw_admin_audit_read_admin" on public.kw_admin_audit;
create policy "kw_admin_audit_read_admin" on public.kw_admin_audit for select to authenticated using (
  exists (select 1 from public.kw_user_roles r where r.user_id = auth.uid() and r.role = 'admin')
);
drop policy if exists "kw_admin_audit_insert_admin" on public.kw_admin_audit;
create policy "kw_admin_audit_insert_admin" on public.kw_admin_audit for insert to authenticated with check (
  auth.uid() = actor_id and exists (select 1 from public.kw_user_roles r where r.user_id = auth.uid() and r.role = 'admin')
);

grant select, insert, update on public.kw_profiles to authenticated;
grant select, insert, update on public.kw_friendships to authenticated;
grant select, insert, update on public.kw_notifications to authenticated;
grant select, insert on public.kw_game_results to authenticated;
grant select, insert on public.kw_admin_audit to authenticated;

-- Enable realtime notifications (safe to run repeatedly).
do $kwpub$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'kw_notifications'
     ) then
    execute 'alter publication supabase_realtime add table public.kw_notifications';
  end if;
end
$kwpub$;

