-- KIET WATCH: SERVER-ENFORCED ROOM ACCESS, VIP ROOM GATING AND CAPACITY
-- Additive migration. Run once in Supabase SQL Editor after the existing commerce migrations.
begin;

create table if not exists public.kw_rooms (
  id uuid primary key default gen_random_uuid(),
  room_code text not null unique,
  channel_topic text not null unique,
  owner_id uuid not null references auth.users(id) on delete cascade,
  room_type text not null default 'normal' check (room_type in ('normal','vip')),
  max_members integer not null default 8 check (max_members between 2 and 30),
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists kw_rooms_status_created_idx on public.kw_rooms(status,created_at desc);

create table if not exists public.kw_room_members (
  room_id uuid not null references public.kw_rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  primary key(room_id,user_id)
);
create index if not exists kw_room_members_user_idx on public.kw_room_members(user_id);

alter table public.kw_rooms enable row level security;
alter table public.kw_room_members enable row level security;
drop policy if exists kw_rooms_member_read on public.kw_rooms;
create policy kw_rooms_member_read on public.kw_rooms for select to authenticated
using (exists(select 1 from public.kw_room_members m where m.room_id=id and m.user_id=auth.uid()) or public.kw_commerce_is_admin());
drop policy if exists kw_room_members_self_read on public.kw_room_members;
create policy kw_room_members_self_read on public.kw_room_members for select to authenticated
using (user_id=auth.uid() or public.kw_commerce_is_admin());
revoke all on public.kw_rooms,public.kw_room_members from anon,authenticated;
grant select on public.kw_rooms,public.kw_room_members to authenticated;

create or replace function public.kw_room_is_admin()
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(select 1 from public.kw_user_roles r where r.user_id=auth.uid() and r.role='admin');
$$;

create or replace function public.kw_room_create(p_code text,p_room_type text default 'normal')
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_admin boolean:=public.kw_room_is_admin();
 v_vip boolean:=public.kw_commerce_has_perk('vip-room-access-monthly')
   or public.kw_commerce_has_perk('vip-monthly')
   or public.kw_commerce_has_perk('vip-gold-monthly');
 v_room public.kw_rooms%rowtype;
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 if p_code !~ '^[A-Z0-9]{4,12}$' then raise exception 'Mã phòng không hợp lệ.'; end if;
 if p_room_type not in ('normal','vip') then raise exception 'Loại phòng không hợp lệ.'; end if;
 if p_room_type='vip' and not (v_admin or v_vip) then raise exception 'Phòng VIP yêu cầu quyền VIP Room hoặc VIP Gold.'; end if;
 insert into public.kw_rooms(room_code,channel_topic,owner_id,room_type,max_members)
 values(p_code,'kiet-watch-'||p_code,v_user,p_room_type,
   case when p_room_type='vip' then 20 when v_admin then 20 else 8 end)
 returning * into v_room;
 insert into public.kw_room_members(room_id,user_id) values(v_room.id,v_user);
 return jsonb_build_object('ok',true,'room_code',v_room.room_code,'room_type',v_room.room_type,'max_members',v_room.max_members);
end;
$$;

create or replace function public.kw_room_join(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_room public.kw_rooms%rowtype;
 v_count integer;
 v_admin boolean:=public.kw_room_is_admin();
 v_vip boolean:=public.kw_commerce_has_perk('vip-room-access-monthly')
   or public.kw_commerce_has_perk('vip-monthly')
   or public.kw_commerce_has_perk('vip-gold-monthly');
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select * into v_room from public.kw_rooms where room_code=upper(trim(p_code)) for update;
 if not found or v_room.status<>'open' then raise exception 'Phòng không tồn tại hoặc đã đóng.'; end if;
 if v_room.room_type='vip' and not (v_admin or v_vip) then raise exception 'Phòng này chỉ dành cho thành viên VIP.'; end if;
 delete from public.kw_room_members where room_id=v_room.id and last_seen_at<now()-interval '3 minutes';
 select count(*) into v_count from public.kw_room_members where room_id=v_room.id;
 if not exists(select 1 from public.kw_room_members where room_id=v_room.id and user_id=v_user)
    and v_count>=v_room.max_members then raise exception 'Phòng đã đủ người ('||v_room.max_members||'/'||v_room.max_members||').'; end if;
 insert into public.kw_room_members(room_id,user_id,last_seen_at)
 values(v_room.id,v_user,now())
 on conflict(room_id,user_id) do update set last_seen_at=now();
 return jsonb_build_object('ok',true,'room_code',v_room.room_code,'room_type',v_room.room_type,'max_members',v_room.max_members,'member_count',v_count+1);
end;
$$;

create or replace function public.kw_room_touch(p_code text)
returns boolean language plpgsql security definer set search_path=public
as $$
begin
 update public.kw_room_members m set last_seen_at=now()
 from public.kw_rooms r
 where r.id=m.room_id and r.room_code=upper(trim(p_code)) and m.user_id=auth.uid() and r.status='open';
 return found;
end;
$$;

create or replace function public.kw_room_leave(p_code text)
returns boolean language plpgsql security definer set search_path=public
as $$
declare v_room_id uuid;
begin
 select id into v_room_id from public.kw_rooms where room_code=upper(trim(p_code));
 if v_room_id is null then return true; end if;
 delete from public.kw_room_members where room_id=v_room_id and user_id=auth.uid();
 if not exists(select 1 from public.kw_room_members where room_id=v_room_id) then
   update public.kw_rooms set status='closed',updated_at=now() where id=v_room_id;
 end if;
 return true;
end;
$$;

create or replace function public.kw_room_close(p_code text)
returns boolean language plpgsql security definer set search_path=public
as $$
begin
 if not public.kw_room_is_admin() then raise exception 'Chỉ ADMIN mới được đóng phòng từ máy chủ.'; end if;
 update public.kw_rooms set status='closed',updated_at=now() where room_code=upper(trim(p_code));
 return found;
end;
$$;

grant execute on function public.kw_room_is_admin() to authenticated;
grant execute on function public.kw_room_create(text,text) to authenticated;
grant execute on function public.kw_room_join(text) to authenticated;
grant execute on function public.kw_room_touch(text) to authenticated;
grant execute on function public.kw_room_leave(text) to authenticated;
grant execute on function public.kw_room_close(text) to authenticated;

-- Private Realtime topics: only authenticated members of the matching room can
-- publish or receive broadcasts/presence on its topic.
drop policy if exists kw_room_realtime_member_select on realtime.messages;
create policy kw_room_realtime_member_select on realtime.messages
for select to authenticated
using (
 exists(
  select 1 from public.kw_rooms r
  join public.kw_room_members m on m.room_id=r.id
  where r.channel_topic=realtime.topic()
    and r.status='open' and m.user_id=auth.uid()
 )
);
drop policy if exists kw_room_realtime_member_insert on realtime.messages;
create policy kw_room_realtime_member_insert on realtime.messages
for insert to authenticated
with check (
 exists(
  select 1 from public.kw_rooms r
  join public.kw_room_members m on m.room_id=r.id
  where r.channel_topic=realtime.topic()
    and r.status='open' and m.user_id=auth.uid()
 )
);

commit;
