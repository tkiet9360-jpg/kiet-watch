-- KIET WATCH: FIX HIDDEN FEED POST VISIBILITY
-- Run once in Supabase SQL Editor after kw-feed-setup.sql and kw-feed-upgrade-v2.sql.
-- This removes older permissive SELECT policies that would otherwise combine
-- with the newer policy and make hidden posts/photos visible to all members.
begin;

drop policy if exists "feed posts read members" on public.kw_feed_posts;
drop policy if exists "feed v2 posts read visible" on public.kw_feed_posts;
create policy "feed posts read visible" on public.kw_feed_posts
for select to authenticated
using (
  is_hidden = false
  or user_id = auth.uid()
  or exists (
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid() and r.role = 'admin'
  )
);

drop policy if exists "feed photos read members" on public.kw_feed_photos;
create policy "feed photos read visible post" on public.kw_feed_photos
for select to authenticated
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
          where r.user_id = auth.uid() and r.role = 'admin'
        )
      )
  )
);

commit;
