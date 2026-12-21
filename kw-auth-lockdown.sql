-- KIET WATCH: BLOCK ANONYMOUS DATABASE ACCESS
-- Run in Supabase SQL Editor. This removes direct table/sequence privileges
-- from the anon role while preserving authenticated-member grants and policies.
-- It does not change Auth login, existing rows, or Storage bucket visibility.

begin;

do $kw_lock_anon$
declare
  t record;
begin
  for t in
    select schemaname, tablename
    from pg_tables
    where schemaname = 'public'
  loop
    execute format('revoke all privileges on table %I.%I from anon', t.schemaname, t.tablename);
  end loop;

  for t in
    select sequence_schema, sequence_name
    from information_schema.sequences
    where sequence_schema = 'public'
  loop
    execute format('revoke all privileges on sequence %I.%I from anon', t.sequence_schema, t.sequence_name);
  end loop;
end
$kw_lock_anon$;

-- Prevent newly created public tables/sequences from automatically granting
-- direct access to anonymous visitors (for objects created by postgres).
alter default privileges for role postgres in schema public
  revoke all on tables from anon;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon;

commit;

-- Verification: these queries should show no direct anon table/sequence grants.
select table_name, privilege_type
from information_schema.role_table_grants
where grantee = 'anon' and table_schema = 'public'
order by table_name, privilege_type;

select object_name as sequence_name, privilege_type
from information_schema.role_usage_grants
where grantee = 'anon' and object_schema = 'public' and object_type = 'SEQUENCE'
order by object_name, privilege_type;
