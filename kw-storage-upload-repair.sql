-- KIET WATCH: restore uploads for feed posts and 24-hour stories
-- Run once in Supabase SQL Editor after the authenticated upload policy was installed.
-- Keeps uploads authenticated and limits feed/story folders to the signed-in user's own UID.

begin;

drop policy if exists "KIET WATCH authenticated upload" on storage.objects;

create policy "KIET WATCH authenticated upload"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'kiet-watch-videos'
  and (
    (storage.foldername(name))[1] = 'avatars'
    or (
      (storage.foldername(name))[1] = 'chat'
      and (storage.foldername(name))[2] = auth.uid()::text
    )
    or (
      (storage.foldername(name))[1] in ('feed', 'stories')
      and (storage.foldername(name))[2] = auth.uid()::text
    )
    or (
      (storage.foldername(name))[1] ~ '^[A-Z0-9]{6}$'
      and exists (
        select 1
        from public.kw_user_roles r
        where r.user_id = auth.uid()
          and (
            r.role = 'admin'
            or r.can_manage_video = true
          )
      )
    )
    or (
      (storage.foldername(name))[1] = 'library'
      and exists (
        select 1
        from public.kw_user_roles r
        where r.user_id = auth.uid()
          and (
            r.role = 'admin'
            or r.can_manage_video = true
          )
      )
    )
  )
);

commit;

-- Verify the active insert policy.
select policyname, roles, cmd
from pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and cmd = 'INSERT'
order by policyname;
