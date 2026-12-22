-- KIET WATCH: PUBLIC ROOM DIRECTORY + AUTO CLEANUP
-- Rooms with no active heartbeat for 3 minutes are closed automatically.
-- Active members are kept alive by kw_room_touch() every 60 seconds.
begin;

create or replace function public.kw_room_list_public()
returns jsonb
language plpgsql
volatile
security definer
set search_path=public
as $$
declare
 v_rooms jsonb;
begin
 if auth.uid() is null then
   raise exception 'Vui lòng đăng nhập.';
 end if;

 -- Remove stale member sessions. A real member refreshes last_seen_at every 60 seconds.
 delete from public.kw_room_members
 where last_seen_at < now() - interval '3 minutes';

 -- Close every open room that no longer has any active members.
 update public.kw_rooms r
 set status='closed', updated_at=now()
 where r.status='open'
   and not exists (
     select 1
     from public.kw_room_members m
     where m.room_id=r.id
       and m.last_seen_at >= now() - interval '3 minutes'
   );

 select coalesce(
   jsonb_agg(
     jsonb_build_object(
       'room_code',r.room_code,
       'room_type',r.room_type,
       'max_members',r.max_members,
       'member_count',coalesce(m.member_count,0),
       'is_locked',coalesce(r.is_locked,false),
       'created_at',r.created_at
     )
     order by r.created_at desc
   ),
   '[]'::jsonb
 )
 into v_rooms
 from public.kw_rooms r
 left join lateral (
   select count(*)::integer as member_count
   from public.kw_room_members rm
   where rm.room_id=r.id
     and rm.last_seen_at >= now()-interval '3 minutes'
 ) m on true
 where r.status='open'
   and coalesce(m.member_count,0)>0
   and coalesce(m.member_count,0)<r.max_members;

 return v_rooms;
end;
$$;

revoke all on function public.kw_room_list_public() from public,anon;
grant execute on function public.kw_room_list_public() to authenticated;

commit;
