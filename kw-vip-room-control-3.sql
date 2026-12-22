-- KIET WATCH VIP ROOM CONTROL 3.0
-- Server-enforced owner lock. Existing room features and membership rules remain intact.
begin;

alter table public.kw_rooms
  add column if not exists is_locked boolean not null default false;

create or replace function public.kw_room_join(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_room public.kw_rooms%rowtype;
 v_count integer;
 v_admin boolean:=public.kw_room_is_admin();
 v_existing boolean:=false;
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select * into v_room from public.kw_rooms
 where room_code=upper(trim(p_code)) for update;
 if not found or v_room.status<>'open' then
   raise exception 'Phòng không tồn tại hoặc đã đóng.';
 end if;
 select exists(select 1 from public.kw_room_members
   where room_id=v_room.id and user_id=v_user) into v_existing;
 if v_room.is_locked and not v_existing and v_user<>v_room.owner_id and not v_admin then
   raise exception 'Phòng VIP đang khóa. Hãy liên hệ chủ phòng để được mở cửa.';
 end if;
 delete from public.kw_room_members
 where room_id=v_room.id and last_seen_at<now()-interval '3 minutes';
 select count(*) into v_count from public.kw_room_members where room_id=v_room.id;
 if not exists(select 1 from public.kw_room_members where room_id=v_room.id and user_id=v_user)
    and v_count>=v_room.max_members then
   raise exception 'Phòng đã đủ người (%/%).',v_count,v_room.max_members;
 end if;
 insert into public.kw_room_members(room_id,user_id,last_seen_at)
 values(v_room.id,v_user,now())
 on conflict(room_id,user_id) do update set last_seen_at=now();
 return jsonb_build_object('ok',true,'room_code',v_room.room_code,
  'room_type',v_room.room_type,'max_members',v_room.max_members,'member_count',v_count+1,
  'is_locked',v_room.is_locked);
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
  'ok',true,'room_code',v_room.room_code,'room_type',v_room.room_type,
  'is_vip',(v_room.room_type='vip'),'is_owner',(v_room.owner_id=auth.uid()),
  'is_locked',v_room.is_locked,'max_members',v_room.max_members,'member_count',v_count,
  'perks',case when v_room.room_type='vip'
    then jsonb_build_array('gold_room_theme','vip_member_badges','vip_stickers','pinned_messages','owner_room_lock')
    else '[]'::jsonb end
 );
end;
$$;

create or replace function public.kw_room_set_lock(p_code text,p_locked boolean)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_room public.kw_rooms%rowtype;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập.'; end if;
 select * into v_room from public.kw_rooms
 where room_code=upper(trim(p_code)) and status='open' for update;
 if not found then raise exception 'Phòng không tồn tại hoặc đã đóng.'; end if;
 if v_room.room_type<>'vip' then raise exception 'Chỉ phòng VIP mới có thể khóa.'; end if;
 if v_room.owner_id<>auth.uid() and not public.kw_room_is_admin() then
   raise exception 'Chỉ chủ phòng VIP hoặc ADMIN mới được khóa phòng.';
 end if;
 update public.kw_rooms set is_locked=coalesce(p_locked,false),updated_at=now()
 where id=v_room.id;
 return jsonb_build_object('ok',true,'is_locked',coalesce(p_locked,false));
end;
$$;

revoke all on function public.kw_room_set_lock(text,boolean) from public,anon;
grant execute on function public.kw_room_set_lock(text,boolean) to authenticated;
grant execute on function public.kw_room_join(text) to authenticated;
grant execute on function public.kw_room_get_perks(text) to authenticated;

commit;
