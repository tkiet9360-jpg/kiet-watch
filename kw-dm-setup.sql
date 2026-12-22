-- KIET WATCH BIG UPDATE: tin nhan rieng
create table if not exists public.kw_dm_conversations (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.kw_dm_participants (
  conversation_id uuid not null references public.kw_dm_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id,user_id)
);
create table if not exists public.kw_dm_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.kw_dm_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists kw_dm_participants_user_idx on public.kw_dm_participants(user_id,conversation_id);
create index if not exists kw_dm_messages_conversation_idx on public.kw_dm_messages(conversation_id,created_at desc);
alter table public.kw_dm_conversations enable row level security;
alter table public.kw_dm_participants enable row level security;
alter table public.kw_dm_messages enable row level security;
create or replace function public.kw_is_dm_participant(p_conversation_id uuid,p_user_id uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.kw_dm_participants where conversation_id=p_conversation_id and user_id=p_user_id) $$;
grant execute on function public.kw_is_dm_participant(uuid,uuid) to authenticated;
drop policy if exists kw_dm_conversations_read on public.kw_dm_conversations;
create policy kw_dm_conversations_read on public.kw_dm_conversations for select to authenticated
using (public.kw_is_dm_participant(id,auth.uid()));
drop policy if exists kw_dm_conversations_create on public.kw_dm_conversations;
create policy kw_dm_conversations_create on public.kw_dm_conversations for insert to authenticated
with check (created_by=auth.uid());
drop policy if exists kw_dm_participants_read on public.kw_dm_participants;
create policy kw_dm_participants_read on public.kw_dm_participants for select to authenticated
using (public.kw_is_dm_participant(conversation_id,auth.uid()));
drop policy if exists kw_dm_participants_add on public.kw_dm_participants;
create policy kw_dm_participants_add on public.kw_dm_participants for insert to authenticated
with check (
  user_id=auth.uid()
  or exists(select 1 from public.kw_dm_conversations c where c.id=conversation_id and c.created_by=auth.uid())
);
drop policy if exists kw_dm_messages_read on public.kw_dm_messages;
create policy kw_dm_messages_read on public.kw_dm_messages for select to authenticated
using (public.kw_is_dm_participant(conversation_id,auth.uid()));
drop policy if exists kw_dm_messages_send on public.kw_dm_messages;
create policy kw_dm_messages_send on public.kw_dm_messages for insert to authenticated
with check (sender_id=auth.uid() and exists(select 1 from public.kw_dm_participants p where p.conversation_id=kw_dm_messages.conversation_id and p.user_id=auth.uid()));
drop policy if exists kw_dm_messages_read_receipt on public.kw_dm_messages;
create policy kw_dm_messages_read_receipt on public.kw_dm_messages for update to authenticated
using (exists(select 1 from public.kw_dm_participants p where p.conversation_id=kw_dm_messages.conversation_id and p.user_id=auth.uid()))
with check (exists(select 1 from public.kw_dm_participants p where p.conversation_id=kw_dm_messages.conversation_id and p.user_id=auth.uid()));
