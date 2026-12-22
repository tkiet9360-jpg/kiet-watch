-- KIET WATCH REAL VIP PERKS PHASE 1
-- Additive migration: preserves existing commerce tables and orders.
begin;

insert into public.kw_commerce_products(slug,title,description,category,price_vnd,duration_days) values
('vip-theme-monthly','Giao diện VIP • 30 ngày','Mở khóa giao diện màu sắc cao cấp trong thời hạn VIP.','vip',19000,30),
('vip-room-access-monthly','Quyền vào phòng VIP • 30 ngày','Đánh dấu quyền truy cập phòng VIP; cần áp dụng kiểm tra quyền tại tầng phòng trước khi mở phòng VIP công khai.','vip',25000,30),
('royal-title','Danh hiệu Hoàng Gia','Danh hiệu Hoàng Gia hiển thị trên hồ sơ.','cosmetic',12000,null),
('server-priority-monthly','Ưu tiên máy chủ • 30 ngày','Ghi nhận quyền ưu tiên; hiệu lực xếp hàng chỉ bật sau khi dịch vụ phòng chuyển sang bộ điều phối máy chủ.','server_boost',39000,30)
on conflict (slug) do nothing;

create table if not exists public.kw_commerce_gifts (
 id uuid primary key default gen_random_uuid(),
 sender_id uuid not null references auth.users(id) on delete cascade,
 recipient_id uuid not null references auth.users(id) on delete cascade,
 product_slug text not null,
 entitlement_id uuid not null references public.kw_commerce_entitlements(id) on delete cascade,
 created_at timestamptz not null default now(),
 constraint kw_commerce_gifts_no_self check(sender_id <> recipient_id)
);
create index if not exists kw_commerce_gifts_sender_idx on public.kw_commerce_gifts(sender_id,created_at desc);
create index if not exists kw_commerce_gifts_recipient_idx on public.kw_commerce_gifts(recipient_id,created_at desc);
alter table public.kw_commerce_gifts enable row level security;
drop policy if exists kw_commerce_gifts_read on public.kw_commerce_gifts;
create policy kw_commerce_gifts_read on public.kw_commerce_gifts for select to authenticated
using(sender_id=auth.uid() or recipient_id=auth.uid() or public.kw_commerce_is_admin());
revoke all on public.kw_commerce_gifts from anon,authenticated;
grant select on public.kw_commerce_gifts to authenticated;

create or replace function public.kw_commerce_has_perk(p_slug text)
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(
  select 1 from public.kw_commerce_entitlements e
  where e.user_id=auth.uid() and e.product_slug=p_slug
    and e.starts_at<=now() and (e.expires_at is null or e.expires_at>now())
 );
$$;

create or replace function public.kw_commerce_public_badges(p_user_ids uuid[])
returns table(user_id uuid, vip_tier text, has_royal_title boolean, has_vip_badge boolean)
language sql stable security definer set search_path=public
as $$
 select u.id,
  case
   when bool_or(e.product_slug='vip-gold-monthly') then 'gold'
   when bool_or(e.product_slug='vip-monthly') then 'vip'
   else ''
  end,
  bool_or(e.product_slug='royal-title'),
  bool_or(e.product_slug='profile-badge-vip')
 from unnest(coalesce(p_user_ids,'{}'::uuid[])) u(id)
 left join public.kw_commerce_entitlements e on e.user_id=u.id
  and e.starts_at<=now() and (e.expires_at is null or e.expires_at>now())
 group by u.id;
$$;

create or replace function public.kw_commerce_gift_item(p_recipient_id uuid,p_product_slug text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_sender uuid:=auth.uid();
 v_product public.kw_commerce_products%rowtype;
 v_order uuid;
 v_entitlement uuid;
 v_code text;
begin
 if v_sender is null then raise exception 'Vui lòng đăng nhập.'; end if;
 if p_recipient_id is null or p_recipient_id=v_sender then raise exception 'Không thể gửi quà cho chính mình.'; end if;
 if not exists(select 1 from auth.users where id=p_recipient_id) then raise exception 'Không tìm thấy tài khoản nhận quà.'; end if;
 if not (
  public.kw_commerce_has_perk('vip-monthly') or
  public.kw_commerce_has_perk('vip-gold-monthly')
 ) then raise exception 'Chỉ thành viên VIP/VIP Gold còn hạn mới được gửi quà.'; end if;
 if p_product_slug not in ('avatar-frame-gold','profile-badge-vip','royal-title') then
  raise exception 'Vật phẩm này chưa hỗ trợ tặng.'; end if;
 select * into v_product from public.kw_commerce_products
  where slug=p_product_slug and active=true and category='cosmetic';
 if not found then raise exception 'Vật phẩm không khả dụng.'; end if;
 v_code:='KW-GIFT-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
 insert into public.kw_commerce_orders(order_code,user_id,status,total_vnd,transfer_content,buyer_note,paid_at,confirmed_by)
 values(v_code,p_recipient_id,'paid',v_product.price_vnd,'GIFT - NO PAYMENT','GIFT_FROM:'||v_sender::text,now(),v_sender)
 returning id into v_order;
 insert into public.kw_commerce_order_items(order_id,product_id,product_slug,title_snapshot,category_snapshot,quantity,unit_price_vnd,duration_days)
 values(v_order,v_product.id,v_product.slug,v_product.title,v_product.category,1,v_product.price_vnd,v_product.duration_days);
 insert into public.kw_commerce_entitlements(user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at)
 values(p_recipient_id,v_order,v_product.id,v_product.slug,v_product.title,v_product.category,now(),
  case when v_product.duration_days is null then null else now()+make_interval(days=>v_product.duration_days) end)
 returning id into v_entitlement;
 insert into public.kw_commerce_gifts(sender_id,recipient_id,product_slug,entitlement_id)
 values(v_sender,p_recipient_id,v_product.slug,v_entitlement);
 return jsonb_build_object('ok',true,'gift_id',v_entitlement,'product_title',v_product.title);
end;
$$;

grant execute on function public.kw_commerce_has_perk(text) to authenticated;
grant execute on function public.kw_commerce_public_badges(uuid[]) to authenticated;
grant execute on function public.kw_commerce_gift_item(uuid,text) to authenticated;

commit;


-- Extend an already-issued QTV test bundle with newly added catalog perks.
-- Safe to run repeatedly; it only inserts products missing from the original test order.
create or replace function public.kw_commerce_admin_grant_test_entitlements()
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_order uuid;
 v_product record;
 v_added integer:=0;
begin
 if v_user is null or not public.kw_commerce_is_admin() then
  raise exception 'Chỉ tài khoản ADMIN/QTV mới được cấp quyền lợi thử nghiệm.';
 end if;
 select id into v_order from public.kw_commerce_orders
  where user_id=v_user and buyer_note='QTV_TEST_ALL_BENEFITS' and status='paid'
  order by created_at desc limit 1;
 if v_order is null then
  raise exception 'Chưa tìm thấy bộ thử nghiệm QTV cũ. Hãy dùng nút cấp quyền thử nghiệm trong cửa hàng sau khi chạy lại file SQL thử nghiệm.';
 end if;
 for v_product in
  select p.* from public.kw_commerce_products p
  where p.active=true and not exists(
   select 1 from public.kw_commerce_entitlements e
   where e.order_id=v_order and e.product_id=p.id
  )
 loop
  insert into public.kw_commerce_order_items(order_id,product_id,product_slug,title_snapshot,category_snapshot,quantity,unit_price_vnd,duration_days)
  values(v_order,v_product.id,v_product.slug,v_product.title,v_product.category,1,v_product.price_vnd,v_product.duration_days);
  insert into public.kw_commerce_entitlements(user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at)
  values(v_user,v_order,v_product.id,v_product.slug,v_product.title,v_product.category,now(),
   case when v_product.duration_days is null then null else now()+make_interval(days=>v_product.duration_days) end);
  v_added:=v_added+1;
 end loop;
 return jsonb_build_object('ok',true,'already_granted',v_added=0,'added',v_added);
end;
$$;
grant execute on function public.kw_commerce_admin_grant_test_entitlements() to authenticated;
