-- KIET WATCH VIP ROOM 2.0
-- All authenticated members with the room code may enter a VIP room.
-- Every member of a VIP room receives shared room perks:
-- gold room theme, VIP member badges, expanded sticker pack, and up to 3 pinned messages.
begin;

create table if not exists public.kw_room_pins (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.kw_rooms(id) on delete cascade,
  message_id text not null,
  sender_name text not null,
  message_text text not null check (char_length(message_text) between 1 and 500),
  pinned_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(room_id,message_id)
);
create index if not exists kw_room_pins_room_created_idx
  on public.kw_room_pins(room_id,created_at desc);
alter table public.kw_room_pins enable row level security;
revoke all on public.kw_room_pins from anon,authenticated;

-- A VIP room owner must have VIP Room access to create the room (kw_room_create).
-- Guests only need a valid room code and authenticated account.
create or replace function public.kw_room_join(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_room public.kw_rooms%rowtype;
 v_count integer;
 v_admin boolean:=public.kw_room_is_admin();
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select * into v_room from public.kw_rooms where room_code=upper(trim(p_code)) for update;
 if not found or v_room.status<>'open' then raise exception 'Phòng không tồn tại hoặc đã đóng.'; end if;
 delete from public.kw_room_members where room_id=v_room.id and last_seen_at<now()-interval '3 minutes';
 select count(*) into v_count from public.kw_room_members where room_id=v_room.id;
 if not exists(select 1 from public.kw_room_members where room_id=v_room.id and user_id=v_user)
    and v_count>=v_room.max_members then
   raise exception 'Phòng đã đủ người (%/%).', v_count, v_room.max_members;
 end if;
 insert into public.kw_room_members(room_id,user_id,last_seen_at)
 values(v_room.id,v_user,now())
 on conflict(room_id,user_id) do update set last_seen_at=now();
 return jsonb_build_object('ok',true,'room_code',v_room.room_code,'room_type',v_room.room_type,'max_members',v_room.max_members,'member_count',v_count+1);
end;
$$;

create or replace function public.kw_room_get_perks(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_room public.kw_rooms%rowtype;
 v_count integer;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select r.* into v_room
 from public.kw_rooms r
 join public.kw_room_members m on m.room_id=r.id and m.user_id=auth.uid()
 where r.room_code=upper(trim(p_code)) and r.status='open';
 if not found then raise exception 'Bạn chưa ở trong phòng này hoặc phòng đã đóng.'; end if;
 select count(*) into v_count from public.kw_room_members where room_id=v_room.id;
 return jsonb_build_object(
  'ok',true,
  'room_code',v_room.room_code,
  'room_type',v_room.room_type,
  'is_vip',(v_room.room_type='vip'),
  'max_members',v_room.max_members,
  'member_count',v_count,
  'perks',case when v_room.room_type='vip'
    then jsonb_build_array('gold_room_theme','vip_member_badges','vip_stickers','pinned_messages')
    else '[]'::jsonb end
 );
end;
$$;

create or replace function public.kw_room_get_pins(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_room_id uuid; v_type text; v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select r.id,r.room_type into v_room_id,v_type
 from public.kw_rooms r join public.kw_room_members m on m.room_id=r.id and m.user_id=auth.uid()
 where r.room_code=upper(trim(p_code)) and r.status='open';
 if v_room_id is null then raise exception 'Bạn chưa ở trong phòng này.'; end if;
 if v_type<>'vip' then return '[]'::jsonb; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'id',p.id,'message_id',p.message_id,'sender_name',p.sender_name,
   'message_text',p.message_text,'created_at',p.created_at
 ) order by p.created_at desc),'[]'::jsonb)
 into v_result from public.kw_room_pins p where p.room_id=v_room_id;
 return v_result;
end;
$$;

create or replace function public.kw_room_pin_message(
 p_code text,p_message_id text,p_sender_name text,p_message_text text
)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_room public.kw_rooms%rowtype; v_count integer; v_pin public.kw_room_pins%rowtype;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select r.* into v_room
 from public.kw_rooms r join public.kw_room_members m on m.room_id=r.id and m.user_id=auth.uid()
 where r.room_code=upper(trim(p_code)) and r.status='open'
 for update of r;
 if not found then raise exception 'Bạn chưa ở trong phòng này.'; end if;
 if v_room.room_type<>'vip' then raise exception 'Ghim tin nhắn chỉ dành cho phòng VIP.'; end if;
 if coalesce(trim(p_message_id),'')='' then raise exception 'Thiếu mã tin nhắn.'; end if;
 if char_length(trim(coalesce(p_message_text,''))) not between 1 and 500 then
   raise exception 'Tin nhắn ghim phải có từ 1 đến 500 ký tự.';
 end if;
 select count(*) into v_count from public.kw_room_pins where room_id=v_room.id;
 if v_count>=3 then raise exception 'Phòng VIP chỉ được ghim tối đa 3 tin nhắn.'; end if;
 insert into public.kw_room_pins(room_id,message_id,sender_name,message_text,pinned_by)
 values(v_room.id,p_message_id,left(coalesce(p_sender_name,'Thành viên'),40),left(trim(p_message_text),500),auth.uid())
 returning * into v_pin;
 return jsonb_build_object('ok',true,'id',v_pin.id);
end;
$$;

create or replace function public.kw_room_unpin_message(p_code text,p_pin_id uuid)
returns boolean language plpgsql security definer set search_path=public
as $$
declare v_room_id uuid; v_type text;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select r.id,r.room_type into v_room_id,v_type
 from public.kw_rooms r join public.kw_room_members m on m.room_id=r.id and m.user_id=auth.uid()
 where r.room_code=upper(trim(p_code)) and r.status='open';
 if v_room_id is null then raise exception 'Bạn chưa ở trong phòng này.'; end if;
 if v_type<>'vip' then raise exception 'Chỉ phòng VIP mới có ghim tin nhắn.'; end if;
 delete from public.kw_room_pins where id=p_pin_id and room_id=v_room_id;
 return found;
end;
$$;

revoke all on function public.kw_room_join(text) from public,anon;
revoke all on function public.kw_room_get_perks(text) from public,anon;
revoke all on function public.kw_room_get_pins(text) from public,anon;
revoke all on function public.kw_room_pin_message(text,text,text,text) from public,anon;
revoke all on function public.kw_room_unpin_message(text,uuid) from public,anon;
grant execute on function public.kw_room_join(text) to authenticated;
grant execute on function public.kw_room_get_perks(text) to authenticated;
grant execute on function public.kw_room_get_pins(text) to authenticated;
grant execute on function public.kw_room_pin_message(text,text,text,text) to authenticated;
grant execute on function public.kw_room_unpin_message(text,uuid) to authenticated;

commit;
