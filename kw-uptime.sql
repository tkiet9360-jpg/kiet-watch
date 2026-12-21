-- KIET WATCH uptime probe v1
-- Safe, read-only endpoint used by GitHub Actions to verify Supabase availability.
-- Run this file once in Supabase SQL Editor.

begin;

create or replace function public.kw_public_healthcheck()
returns jsonb
language sql
volatile
security definer
set search_path = pg_catalog
as $$
  select jsonb_build_object(
    'ok', true,
    'server_time', clock_timestamp()
  );
$$;

revoke all on function public.kw_public_healthcheck() from public;
revoke all on function public.kw_public_healthcheck() from anon, authenticated;
grant execute on function public.kw_public_healthcheck() to anon, authenticated;

comment on function public.kw_public_healthcheck() is
  'Read-only availability probe for KIET WATCH monitoring. Does not expose user data or modify tables.';

commit;
