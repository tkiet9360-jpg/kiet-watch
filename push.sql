-- KIỆT WATCH: Push subscriptions
create table if not exists public.kw_push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.kw_push_subscriptions enable row level security;
drop policy if exists "Users read own push subscriptions" on public.kw_push_subscriptions;
create policy "Users read own push subscriptions"
  on public.kw_push_subscriptions for select to authenticated
  using (auth.uid() = user_id);
drop policy if exists "Users add own push subscriptions" on public.kw_push_subscriptions;
create policy "Users add own push subscriptions"
  on public.kw_push_subscriptions for insert to authenticated
  with check (auth.uid() = user_id);
drop policy if exists "Users update own push subscriptions" on public.kw_push_subscriptions;
create policy "Users update own push subscriptions"
  on public.kw_push_subscriptions for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "Users delete own push subscriptions" on public.kw_push_subscriptions;
create policy "Users delete own push subscriptions"
  on public.kw_push_subscriptions for delete to authenticated
  using (auth.uid() = user_id);

grant select, insert, update, delete on public.kw_push_subscriptions to authenticated;
