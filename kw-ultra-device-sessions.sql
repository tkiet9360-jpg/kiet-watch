-- KIET WATCH ULTRA DEVICE ACTIVITY
-- Run once in Supabase SQL Editor. This records app activity; it does not enumerate/revoke every Supabase Auth token.
create table if not exists public.kw_device_sessions (
 user_id uuid not null references auth.users(id) on delete cascade,
 device_id text not null check (char_length(device_id) between 8 and 120),
 device_label text not null default 'Thiết bị web',
 user_agent text not null default '',
 created_at timestamptz not null default now(),
 last_seen_at timestamptz not null default now(),
 primary key(user_id,device_id)
);
create index if not exists kw_device_sessions_user_seen_idx on public.kw_device_sessions(user_id,last_seen_at desc);
alter table public.kw_device_sessions enable row level security;
drop policy if exists kw_device_sessions_select_self on public.kw_device_sessions;
create policy kw_device_sessions_select_self on public.kw_device_sessions for select to authenticated using(auth.uid()=user_id);
drop policy if exists kw_device_sessions_insert_self on public.kw_device_sessions;
create policy kw_device_sessions_insert_self on public.kw_device_sessions for insert to authenticated with check(auth.uid()=user_id);
drop policy if exists kw_device_sessions_update_self on public.kw_device_sessions;
create policy kw_device_sessions_update_self on public.kw_device_sessions for update to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);
drop policy if exists kw_device_sessions_delete_self on public.kw_device_sessions;
create policy kw_device_sessions_delete_self on public.kw_device_sessions for delete to authenticated using(auth.uid()=user_id);
grant select,insert,update,delete on public.kw_device_sessions to authenticated;
