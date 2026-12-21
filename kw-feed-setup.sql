-- KIET WATCH COMMUNITY FEED
-- Run once in Supabase SQL Editor. Feed is visible to authenticated members only.
create table if not exists public.kw_feed_posts (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 caption text not null default '' check (char_length(caption) <= 1000),
 created_at timestamptz not null default now()
);
create table if not exists public.kw_feed_photos (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 storage_path text not null,
 public_url text not null,
 position integer not null default 0,
 created_at timestamptz not null default now()
);
create table if not exists public.kw_feed_likes (
 post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(post_id,user_id)
);
create table if not exists public.kw_feed_comments (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 body text not null check (char_length(body) between 1 and 500),
 created_at timestamptz not null default now()
);
create index if not exists kw_feed_posts_created_idx on public.kw_feed_posts(created_at desc);
create index if not exists kw_feed_photos_post_idx on public.kw_feed_photos(post_id,position);
create index if not exists kw_feed_comments_post_idx on public.kw_feed_comments(post_id,created_at);
alter table public.kw_feed_posts enable row level security;
alter table public.kw_feed_photos enable row level security;
alter table public.kw_feed_likes enable row level security;
alter table public.kw_feed_comments enable row level security;
drop policy if exists "feed posts read members" on public.kw_feed_posts;
create policy "feed posts read members" on public.kw_feed_posts for select to authenticated using (true);
drop policy if exists "feed posts create own" on public.kw_feed_posts;
create policy "feed posts create own" on public.kw_feed_posts for insert to authenticated with check (auth.uid()=user_id);
drop policy if exists "feed posts delete own or admin" on public.kw_feed_posts;
create policy "feed posts delete own or admin" on public.kw_feed_posts for delete to authenticated using (auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists "feed photos read members" on public.kw_feed_photos;
create policy "feed photos read members" on public.kw_feed_photos for select to authenticated using (true);
drop policy if exists "feed photos create own" on public.kw_feed_photos;
create policy "feed photos create own" on public.kw_feed_photos for insert to authenticated with check (auth.uid()=user_id and exists(select 1 from public.kw_feed_posts p where p.id=post_id and p.user_id=auth.uid()));
drop policy if exists "feed photos delete own or admin" on public.kw_feed_photos;
create policy "feed photos delete own or admin" on public.kw_feed_photos for delete to authenticated using (auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists "feed likes read members" on public.kw_feed_likes;
create policy "feed likes read members" on public.kw_feed_likes for select to authenticated using (true);
drop policy if exists "feed likes create own" on public.kw_feed_likes;
create policy "feed likes create own" on public.kw_feed_likes for insert to authenticated with check (auth.uid()=user_id);
drop policy if exists "feed likes delete own" on public.kw_feed_likes;
create policy "feed likes delete own" on public.kw_feed_likes for delete to authenticated using (auth.uid()=user_id);
drop policy if exists "feed comments read members" on public.kw_feed_comments;
create policy "feed comments read members" on public.kw_feed_comments for select to authenticated using (true);
drop policy if exists "feed comments create own" on public.kw_feed_comments;
create policy "feed comments create own" on public.kw_feed_comments for insert to authenticated with check (auth.uid()=user_id);
drop policy if exists "feed comments delete own or admin" on public.kw_feed_comments;
create policy "feed comments delete own or admin" on public.kw_feed_comments for delete to authenticated using (auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
-- Reuse the existing public bucket. Authenticated users can upload only to their own feed/<uid>/ folder.
drop policy if exists "feed storage upload own" on storage.objects;
create policy "feed storage upload own" on storage.objects for insert to authenticated with check (bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='feed' and (storage.foldername(name))[2]=auth.uid()::text);
drop policy if exists "feed storage read members" on storage.objects;
create policy "feed storage read members" on storage.objects for select to authenticated using (bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='feed');
drop policy if exists "feed storage delete own" on storage.objects;
create policy "feed storage delete own" on storage.objects for delete to authenticated using (bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='feed' and (storage.foldername(name))[2]=auth.uid()::text);
