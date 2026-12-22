-- KIET WATCH: PUBLIC OPEN ROOM DIRECTORY
-- Lists active rooms for signed-in users without exposing owner emails or private account data.
begin;

create or replace function public.kw_room_list_public()
returns jsonb
language plpgsql
stable
security definer
set search_path=public
as $$
declare
 v_rooms jsonb;
begin
 if auth.uid() is null then
   raise exception 'Vui lòng đăng nhập.';
 end if;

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
   and coalesce(m.member_count,0)<r.max_members;

 return v_rooms;
end;
$$;

revoke all on function public.kw_room_list_public() from public,anon;
grant execute on function public.kw_room_list_public() to authenticated;

commit;
