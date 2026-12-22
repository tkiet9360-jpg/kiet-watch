-- KIET WATCH FEED SOCIAL UPGRADE
-- Additive migration: preserves existing posts, stories, reactions and comments.
-- Run once in Supabase SQL Editor before enabling the matching client features.

begin;

-- Separate profile extension table so existing kw_profiles columns are untouched.
create table if not exists public.kw_feed_profile_details (
  user_id uuid primary key references auth.users(id) on delete cascade,
  bio text not null default '' check (char_length(bio) <= 300),
  cover_url text,
  updated_at timestamptz not null default now()
);
alter table public.kw_feed_profile_details enable row level security;
drop policy if exists "feed profile details read members" on public.kw_feed_profile_details;
create policy "feed profile details read members"
  on public.kw_feed_profile_details for select to authenticated using (true);
drop policy if exists "feed profile details insert own" on public.kw_feed_profile_details;
create policy "feed profile details insert own"
  on public.kw_feed_profile_details for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "feed profile details update own" on public.kw_feed_profile_details;
create policy "feed profile details update own"
  on public.kw_feed_profile_details for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Extend comments without changing existing comment records.
alter table public.kw_feed_comments add column if not exists parent_id uuid
  references public.kw_feed_comments(id) on delete cascade;
alter table public.kw_feed_comments add column if not exists image_path text;
alter table public.kw_feed_comments add column if not exists image_url text;
alter table public.kw_feed_comments add column if not exists is_pinned boolean not null default false;
create index if not exists kw_feed_comments_parent_idx
  on public.kw_feed_comments(parent_id, created_at);

-- Comment reactions are separate from post reactions.
create table if not exists public.kw_feed_comment_reactions (
  comment_id uuid not null references public.kw_feed_comments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  reaction text not null check (reaction in ('like','love','haha','wow')),
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);
alter table public.kw_feed_comment_reactions enable row level security;
drop policy if exists "feed comment reactions read members" on public.kw_feed_comment_reactions;
create policy "feed comment reactions read members"
  on public.kw_feed_comment_reactions for select to authenticated using (true);
drop policy if exists "feed comment reactions insert own" on public.kw_feed_comment_reactions;
create policy "feed comment reactions insert own"
  on public.kw_feed_comment_reactions for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "feed comment reactions update own" on public.kw_feed_comment_reactions;
create policy "feed comment reactions update own"
  on public.kw_feed_comment_reactions for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "feed comment reactions delete own" on public.kw_feed_comment_reactions;
create policy "feed comment reactions delete own"
  on public.kw_feed_comment_reactions for delete to authenticated using (auth.uid() = user_id);

-- Members can save posts privately; other members cannot read their saved list.
create table if not exists public.kw_feed_saved_posts (
  user_id uuid not null references auth.users(id) on delete cascade,
  post_id uuid not null references public.kw_feed_posts(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);
alter table public.kw_feed_saved_posts enable row level security;
drop policy if exists "feed saved posts read own" on public.kw_feed_saved_posts;
create policy "feed saved posts read own"
  on public.kw_feed_saved_posts for select to authenticated using (auth.uid() = user_id);
drop policy if exists "feed saved posts insert own" on public.kw_feed_saved_posts;
create policy "feed saved posts insert own"
  on public.kw_feed_saved_posts for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "feed saved posts delete own" on public.kw_feed_saved_posts;
create policy "feed saved posts delete own"
  on public.kw_feed_saved_posts for delete to authenticated using (auth.uid() = user_id);

-- Story viewers are visible only to the story owner.
create table if not exists public.kw_feed_story_views (
  story_id uuid not null references public.kw_feed_stories(id) on delete cascade,
  viewer_id uuid not null references auth.users(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);
alter table public.kw_feed_story_views enable row level security;
drop policy if exists "feed story views insert own viewer" on public.kw_feed_story_views;
create policy "feed story views insert own viewer"
  on public.kw_feed_story_views for insert to authenticated
  with check (auth.uid() = viewer_id);
drop policy if exists "feed story views read owner or viewer" on public.kw_feed_story_views;
create policy "feed story views read owner or viewer"
  on public.kw_feed_story_views for select to authenticated
  using (
    auth.uid() = viewer_id
    or exists (
      select 1 from public.kw_feed_stories s
      where s.id = story_id and s.user_id = auth.uid()
    )
  );

-- Allow the author or authorized QTV/Admin to pin a comment.
drop policy if exists "feed comments update owner or qtv" on public.kw_feed_comments;
create policy "feed comments update owner or qtv"
  on public.kw_feed_comments for update to authenticated
  using (
    auth.uid() = user_id
    or exists (
      select 1 from public.kw_user_roles r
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
      select 1 from public.kw_user_roles r
      where r.user_id = auth.uid()
        and (
          r.role = 'admin'
          or (r.role = 'moderator' and coalesce(r.can_manage_members, false) = true)
        )
    )
  );

commit;
