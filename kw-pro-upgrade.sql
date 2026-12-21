-- KIET WATCH PRO UPGRADE MIGRATION
-- Run once in Supabase SQL Editor. No service-role key is used by the website.
create table if not exists public.kw_private_messages (
 id uuid primary key default gen_random_uuid(),
 sender_id uuid not null references auth.users(id) on delete cascade,
 recipient_id uuid not null references auth.users(id) on delete cascade,
 body text not null check (char_length(body) between 1 and 1000),
 created_at timestamptz not null default now(),
 read_at timestamptz,
 constraint kw_private_messages_not_self check(sender_id <> recipient_id)
);
create index if not exists kw_private_messages_sender_idx on public.kw_private_messages(sender_id,created_at desc);
create index if not exists kw_private_messages_recipient_idx on public.kw_private_messages(recipient_id,created_at desc);
alter table public.kw_private_messages enable row level security;
drop policy if exists kw_private_messages_read_participant on public.kw_private_messages;
create policy kw_private_messages_read_participant on public.kw_private_messages for select to authenticated using(auth.uid()=sender_id or auth.uid()=recipient_id);
drop policy if exists kw_private_messages_insert_sender on public.kw_private_messages;
create policy kw_private_messages_insert_sender on public.kw_private_messages for insert to authenticated with check(auth.uid()=sender_id and sender_id<>recipient_id);
drop policy if exists kw_private_messages_read_update on public.kw_private_messages;
create policy kw_private_messages_read_update on public.kw_private_messages for update to authenticated using(auth.uid()=recipient_id) with check(auth.uid()=recipient_id);
grant select,insert,update on public.kw_private_messages to authenticated;

create table if not exists public.kw_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references auth.users(id) on delete cascade,
 target_user_id uuid references auth.users(id) on delete set null,
 room_code text,
 reason text not null,
 details text not null default '',
 status text not null default 'open' check(status in ('open','reviewed','closed')),
 created_at timestamptz not null default now()
);
create index if not exists kw_reports_created_idx on public.kw_reports(created_at desc);
alter table public.kw_reports enable row level security;
drop policy if exists kw_reports_insert_own on public.kw_reports;
create policy kw_reports_insert_own on public.kw_reports for insert to authenticated with check(auth.uid()=reporter_id);
drop policy if exists kw_reports_read_admin on public.kw_reports;
create policy kw_reports_read_admin on public.kw_reports for select to authenticated using(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists kw_reports_update_admin on public.kw_reports;
create policy kw_reports_update_admin on public.kw_reports for update to authenticated using(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin')) with check(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
grant insert,select,update on public.kw_reports to authenticated;

-- In-app restriction flag only. A true platform-wide Auth ban must be performed
-- by a trusted Edge Function using Supabase Admin API; never expose service_role in index.html.
create table if not exists public.kw_user_controls (
 user_id uuid primary key references auth.users(id) on delete cascade,
 locked boolean not null default false,
 lock_reason text not null default '',
 updated_by uuid references auth.users(id) on delete set null,
 updated_at timestamptz not null default now()
);
alter table public.kw_user_controls enable row level security;
drop policy if exists kw_user_controls_read_self_or_admin on public.kw_user_controls;
create policy kw_user_controls_read_self_or_admin on public.kw_user_controls for select to authenticated using(auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists kw_user_controls_admin_manage on public.kw_user_controls;
create policy kw_user_controls_admin_manage on public.kw_user_controls for all to authenticated using(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin')) with check(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
grant select,insert,update,delete on public.kw_user_controls to authenticated;

-- Enable realtime private-message inbox updates when publication exists.
do $kwpub$
begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime')
 and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='kw_private_messages') then
  execute 'alter publication supabase_realtime add table public.kw_private_messages';
 end if;
end
$kwpub$;
