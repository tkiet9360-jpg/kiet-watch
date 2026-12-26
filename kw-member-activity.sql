-- KIET WATCH: MEMBER WEBSITE VISIT TIME
-- Run once in Supabase SQL Editor. Stores authenticated website visits and active time.
begin;

create table if not exists public.kw_member_visits (
  visit_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  ended_at timestamptz,
  active_seconds bigint not null default 0 check (active_seconds >= 0)
);
create index if not exists kw_member_visits_user_started_idx
  on public.kw_member_visits(user_id, started_at desc);
create index if not exists kw_member_visits_last_seen_idx
  on public.kw_member_visits(last_seen_at desc);
alter table public.kw_member_visits enable row level security;
revoke all on public.kw_member_visits from anon, authenticated;

create or replace function public.kw_visit_start(p_visit_id uuid)
returns void language plpgsql security definer set search_path = public, auth
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into public.kw_member_visits(visit_id,user_id)
  values(p_visit_id,auth.uid())
  on conflict (visit_id) do nothing;
end $$;

create or replace function public.kw_visit_ping(p_visit_id uuid)
returns void language plpgsql security definer set search_path = public, auth
as $$
begin
  update public.kw_member_visits
  set active_seconds = active_seconds + least(90, greatest(0, floor(extract(epoch from (clock_timestamp()-last_seen_at)))::bigint)),
      last_seen_at = clock_timestamp()
  where visit_id=p_visit_id and user_id=auth.uid() and ended_at is null;
end $$;

create or replace function public.kw_visit_end(p_visit_id uuid)
returns void language plpgsql security definer set search_path = public, auth
as $$
begin
  update public.kw_member_visits
  set active_seconds = active_seconds + least(90, greatest(0, floor(extract(epoch from (clock_timestamp()-last_seen_at)))::bigint)),
      last_seen_at = clock_timestamp(), ended_at = clock_timestamp()
  where visit_id=p_visit_id and user_id=auth.uid() and ended_at is null;
end $$;

create or replace function public.kw_member_activity_report()
returns table(
  user_id uuid, display_name text, email text,
  first_visit timestamptz, last_visit timestamptz,
  total_seconds bigint, is_online boolean
)
language plpgsql stable security definer set search_path = public, auth
as $$
begin
  if not exists (
    select 1 from public.kw_user_roles r
    where r.user_id=auth.uid() and r.role='admin'
  ) then raise exception 'Admin only'; end if;

  return query
  select u.id,
    coalesce(nullif(p.display_name,''), split_part(u.email,'@',1), 'Thành viên')::text,
    coalesce(u.email,'')::text,
    min(v.started_at), max(v.started_at),
    coalesce(sum(v.active_seconds),0)::bigint,
    coalesce(bool_or(v.ended_at is null and v.last_seen_at > now()-interval '90 seconds'),false)
  from auth.users u
  left join public.kw_profiles p on p.user_id=u.id
  left join public.kw_member_visits v on v.user_id=u.id
  group by u.id,p.display_name,u.email
  order by max(v.started_at) desc nulls last;
end $$;

revoke all on function public.kw_visit_start(uuid) from public, anon;
revoke all on function public.kw_visit_ping(uuid) from public, anon;
revoke all on function public.kw_visit_end(uuid) from public, anon;
revoke all on function public.kw_member_activity_report() from public, anon;
grant execute on function public.kw_visit_start(uuid) to authenticated;
grant execute on function public.kw_visit_ping(uuid) to authenticated;
grant execute on function public.kw_visit_end(uuid) to authenticated;
grant execute on function public.kw_member_activity_report() to authenticated;

commit;
