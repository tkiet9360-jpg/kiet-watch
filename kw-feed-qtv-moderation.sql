-- KIỆT WATCH: cho Admin và QTV được cấp quyền quản lý thành viên xóa mọi bài đăng.
-- Chạy một lần trong Supabase SQL Editor.

-- Cho phép QTV có quyền quản lý thành viên ghim/ẩn bài viết như giao diện.
drop policy if exists "feed v2 posts update own or admin" on public.kw_feed_posts;
create policy "feed v2 posts update owner or qtv"
on public.kw_feed_posts
for update
to authenticated
using (
  auth.uid() = user_id
  or exists (
    select 1
    from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (
        r.role = 'admin'
        or (r.role = 'moderator' and coalesce(r.can_manage_members, false) = true)
      )
  )
)
with check (
  auth.uid() = user_id
  or exists (
    select 1
    from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (
        r.role = 'admin'
        or (r.role = 'moderator' and coalesce(r.can_manage_members, false) = true)
      )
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
    select 1
    from public.kw_user_roles r
    where r.user_id = auth.uid()
      and (
        r.role = 'admin'
        or (r.role = 'moderator' and coalesce(r.can_manage_members, false) = true)
      )
  )
);

-- Cho cùng nhóm QTV xóa tệp ảnh/video gắn với bài đăng.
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
      select 1
      from public.kw_user_roles r
      where r.user_id = auth.uid()
        and (
          r.role = 'admin'
          or (r.role = 'moderator' and coalesce(r.can_manage_members, false) = true)
        )
    )
  )
);
