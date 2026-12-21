-- KIET WATCH FEED UPGRADE V2
-- Run once after kw-feed-setup.sql. Existing posts, likes, comments and photos are preserved.
alter table public.kw_feed_posts add column if not exists edited_at timestamptz;
alter table public.kw_feed_posts add column if not exists is_pinned boolean not null default false;
alter table public.kw_feed_posts add column if not exists is_hidden boolean not null default false;
alter table public.kw_feed_photos add column if not exists media_type text not null default 'image';
alter table public.kw_feed_photos add column if not exists file_name text;
alter table public.kw_feed_photos drop constraint if exists kw_feed_photos_media_type_check;
alter table public.kw_feed_photos add constraint kw_feed_photos_media_type_check check (media_type in ('image','video'));

create table if not exists public.kw_feed_stories (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 storage_path text not null,
 public_url text not null,
 media_type text not null default 'image' check(media_type in ('image','video')),
 caption text not null default '' check(char_length(caption)<=300),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default (now()+interval '24 hours')
);
create index if not exists kw_feed_stories_expiry_idx on public.kw_feed_stories(expires_at desc);
create table if not exists public.kw_feed_reactions (
 post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 reaction text not null check(reaction in ('like','love','haha','wow','sad','angry')),
 created_at timestamptz not null default now(),
 primary key(post_id,user_id)
);
create table if not exists public.kw_feed_reports (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
 reporter_id uuid not null references auth.users(id) on delete cascade,
 reason text not null check(char_length(reason) between 3 and 500),
 status text not null default 'open' check(status in ('open','reviewed','dismissed')),
 created_at timestamptz not null default now(),
 unique(post_id,reporter_id)
);
create table if not exists public.kw_feed_notifications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 actor_id uuid not null references auth.users(id) on delete cascade,
 post_id uuid references public.kw_feed_posts(id) on delete cascade,
 kind text not null check(kind in ('reaction','comment','mention','report')),
 body text not null default '',
 is_read boolean not null default false,
 created_at timestamptz not null default now()
);
create index if not exists kw_feed_notifications_user_idx on public.kw_feed_notifications(user_id,created_at desc);

alter table public.kw_feed_stories enable row level security;
alter table public.kw_feed_reactions enable row level security;
alter table public.kw_feed_reports enable row level security;
alter table public.kw_feed_notifications enable row level security;

drop policy if exists "feed v2 stories read" on public.kw_feed_stories;
create policy "feed v2 stories read" on public.kw_feed_stories for select to authenticated using (expires_at>now());
drop policy if exists "feed v2 stories create own" on public.kw_feed_stories;
create policy "feed v2 stories create own" on public.kw_feed_stories for insert to authenticated with check(auth.uid()=user_id);
drop policy if exists "feed v2 stories delete own" on public.kw_feed_stories;
create policy "feed v2 stories delete own" on public.kw_feed_stories for delete to authenticated using(auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));

drop policy if exists "feed v2 reactions read" on public.kw_feed_reactions;
create policy "feed v2 reactions read" on public.kw_feed_reactions for select to authenticated using(true);
drop policy if exists "feed v2 reactions insert own" on public.kw_feed_reactions;
create policy "feed v2 reactions insert own" on public.kw_feed_reactions for insert to authenticated with check(auth.uid()=user_id);
drop policy if exists "feed v2 reactions update own" on public.kw_feed_reactions;
create policy "feed v2 reactions update own" on public.kw_feed_reactions for update to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);
drop policy if exists "feed v2 reactions delete own" on public.kw_feed_reactions;
create policy "feed v2 reactions delete own" on public.kw_feed_reactions for delete to authenticated using(auth.uid()=user_id);

drop policy if exists "feed v2 reports create own" on public.kw_feed_reports;
create policy "feed v2 reports create own" on public.kw_feed_reports for insert to authenticated with check(auth.uid()=reporter_id);
drop policy if exists "feed v2 reports read admin" on public.kw_feed_reports;
create policy "feed v2 reports read admin" on public.kw_feed_reports for select to authenticated using(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists "feed v2 reports update admin" on public.kw_feed_reports;
create policy "feed v2 reports update admin" on public.kw_feed_reports for update to authenticated using(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin')) with check(exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));

drop policy if exists "feed v2 notifications read own" on public.kw_feed_notifications;
create policy "feed v2 notifications read own" on public.kw_feed_notifications for select to authenticated using(auth.uid()=user_id);
drop policy if exists "feed v2 notifications insert actor" on public.kw_feed_notifications;
create policy "feed v2 notifications insert actor" on public.kw_feed_notifications for insert to authenticated with check(auth.uid()=actor_id);
drop policy if exists "feed v2 notifications update own" on public.kw_feed_notifications;
create policy "feed v2 notifications update own" on public.kw_feed_notifications for update to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);

drop policy if exists "feed v2 posts update own or admin" on public.kw_feed_posts;
create policy "feed v2 posts update own or admin" on public.kw_feed_posts for update to authenticated using(auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin')) with check(auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));
drop policy if exists "feed posts read members" on public.kw_feed_posts;
drop policy if exists "feed v2 posts read visible" on public.kw_feed_posts;
create policy "feed v2 posts read visible" on public.kw_feed_posts for select to authenticated using(is_hidden=false or auth.uid()=user_id or exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin'));

-- Upload policies are scoped to the signed-in user's own feed folder.
drop policy if exists "feed v2 storage upload own" on storage.objects;
create policy "feed v2 storage upload own" on storage.objects for insert to authenticated with check(bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='feed' and (storage.foldername(name))[2]=auth.uid()::text);
drop policy if exists "feed v2 storage read members" on storage.objects;
create policy "feed v2 storage read members" on storage.objects for select to authenticated using(bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='feed');
drop policy if exists "feed v2 story storage upload own" on storage.objects;
create policy "feed v2 story storage upload own" on storage.objects for insert to authenticated with check(bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='stories' and (storage.foldername(name))[2]=auth.uid()::text);
drop policy if exists "feed v2 story storage read members" on storage.objects;
create policy "feed v2 story storage read members" on storage.objects for select to authenticated using(bucket_id='kiet-watch-videos' and (storage.foldername(name))[1]='stories');
