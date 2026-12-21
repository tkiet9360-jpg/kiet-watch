-- KIET WATCH FEATURE REPAIR
-- Run once in Supabase SQL Editor after the feed/social setup migrations.
-- Repairs: hidden-post visibility, authorized QTV moderation, and secure uploads
-- for feed/story media while preserving room video, chat and avatar uploads.

begin;

-- 1) Hidden posts and their media must not be readable by ordinary members.
drop policy if exists "feed posts read members" on public.kw_feed_posts;
drop policy if exists "feed v2 posts read visible" on public.kw_feed_posts;
drop policy if exists "feed posts read visible" on public.kw_feed_posts;
create policy "feed posts read visible"
on public.kw_feed_posts
for select
to authenticated
using (
  is_hidden = false
  or user_id = auth.uid()
  or exists (
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
  )
);

drop policy if exists "feed photos read members" on public.kw_feed_photos;
drop policy if exists "feed photos read visible post" on public.kw_feed_photos;
create policy "feed photos read visible post"
on public.kw_feed_photos
for select
to authenticated
using (
  exists (
    select 1
    from public.kw_feed_posts p
    where p.id = post_id
      and (
        p.is_hidden = false
        or p.user_id = auth.uid()
        or exists (
          select 1 from public.kw_user_roles r
          where r.user_id = auth.uid()
            and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
        )
      )
  )
);

-- 2) Allow Admin and QTV with member-management permission to pin/hide/delete posts.
drop policy if exists "feed v2 posts update own or admin" on public.kw_feed_posts;
drop policy if exists "feed v2 posts update owner or qtv" on public.kw_feed_posts;
create policy "feed v2 posts update owner or qtv"
on public.kw_feed_posts
for update
to authenticated
using (
  auth.uid() = user_id
  or exists (
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
  )
)
with check (
  auth.uid() = user_id
  or exists (
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
  )
);

drop policy if exists "feed posts delete own or admin" on public.kw_feed_posts;
drop policy if exists "feed v2 posts delete owner or qtv" on public.kw_feed_posts;
create policy "feed v2 posts delete owner or qtv"
on public.kw_feed_posts
for delete
to authenticated
using (
  auth.uid() = user_id
  or exists (
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
  )
);

drop policy if exists "feed v2 storage delete owner or qtv" on storage.objects;
create policy "feed v2 storage delete owner or qtv"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'kiet-watch-videos'
  and (storage.foldername(name))[1] = 'feed'
  and (
    (storage.foldername(name))[2] = auth.uid()::text
    or exists (
      select 1 from public.kw_user_roles r
      where r.user_id = auth.uid()
        and (r.role = 'admin' or (r.role = 'moderator' and coalesce(r.can_manage_members,false)))
    )
  )
);

-- 3) Keep uploads authenticated; allow each member to upload only to their own
-- chat/feed/story folder. Room video and shared library stay QTV/video-manager only.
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
      (storage.foldername(name))[1] in ('feed','stories')
      and (storage.foldername(name))[2] = auth.uid()::text
    )
    or (
      (storage.foldername(name))[1] ~ '^[A-Z0-9]{6}$'
      and exists (
        select 1 from public.kw_user_roles r
        where r.user_id = auth.uid()
          and (r.role = 'admin' or r.can_manage_video = true)
      )
    )
    or (
      (storage.foldername(name))[1] = 'library'
      and exists (
        select 1 from public.kw_user_roles r
        where r.user_id = auth.uid()
          and (r.role = 'admin' or r.can_manage_video = true)
      )
    )
  )
);

commit;

-- 4) Remove duplicate legacy feed storage policies; retain one canonical upload/delete policy.
drop policy if exists "feed storage upload own" on storage.objects;
drop policy if exists "feed v2 storage upload own" on storage.objects;
drop policy if exists "feed v2 story storage upload own" on storage.objects;
drop policy if exists "feed storage delete own" on storage.objects;
drop policy if exists "feed storage read members" on storage.objects;
drop policy if exists "feed v2 storage read members" on storage.objects;
drop policy if exists "feed v2 story storage read members" on storage.objects;

-- Stories can only be deleted together with their own media by the owner.
drop policy if exists "feed v2 story storage delete own" on storage.objects;
create policy "feed v2 story storage delete own"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'kiet-watch-videos'
  and (storage.foldername(name))[1] = 'stories'
  and (storage.foldername(name))[2] = auth.uid()::text
);

-- Verify the active upload policy.
select policyname, roles, cmd
from pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and cmd = 'INSERT'
order by policyname;
