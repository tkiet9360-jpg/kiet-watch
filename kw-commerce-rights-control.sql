-- KIET WATCH COMMERCE RIGHTS CONTROL
-- Additive migration: admin product controls, manual grants/revokes, active entitlement enforcement.
begin;

alter table public.kw_commerce_entitlements
  add column if not exists revoked_at timestamptz,
  add column if not exists revoked_by uuid references auth.users(id);

create index if not exists kw_commerce_entitlements_active_idx
  on public.kw_commerce_entitlements(user_id,product_slug,expires_at)
  where revoked_at is null;

create or replace function public.kw_commerce_has_perk(p_slug text)
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(
  select 1 from public.kw_commerce_entitlements e
  where e.user_id=auth.uid() and e.product_slug=p_slug
    and e.starts_at<=now() and e.revoked_at is null
    and (e.expires_at is null or e.expires_at>now())
 );
$$;

create or replace function public.kw_commerce_public_badges(p_user_ids uuid[])
returns table(user_id uuid, vip_tier text, has_royal_title boolean, has_vip_badge boolean)
language sql stable security definer set search_path=public
as $$
 select u.id,
  case
   when coalesce(bool_or(e.product_slug='vip-gold-monthly'),false) then 'gold'
   when coalesce(bool_or(e.product_slug='vip-monthly'),false) then 'vip'
   else ''
  end,
  coalesce(bool_or(e.product_slug='royal-title'),false),
  coalesce(bool_or(e.product_slug='profile-badge-vip'),false)
 from unnest(coalesce(p_user_ids,'{}'::uuid[])) u(id)
 left join public.kw_commerce_entitlements e on e.user_id=u.id
  and e.starts_at<=now() and e.revoked_at is null
  and (e.expires_at is null or e.expires_at>now())
 group by u.id;
$$;

create or replace function public.kw_commerce_admin_upsert_product(
 p_slug text,p_title text,p_description text,p_category text,
 p_price_vnd integer,p_duration_days integer,p_active boolean default true
) returns uuid language plpgsql security definer set search_path=public
as $$
declare v_id uuid;
begin
 if not public.kw_commerce_is_admin() then raise exception 'Chỉ ADMIN mới được quản lý sản phẩm.'; end if;
 if trim(coalesce(p_slug,'')) !~ '^[a-z0-9][a-z0-9-]{2,79}$' then raise exception 'Mã sản phẩm chỉ gồm chữ thường, số và dấu gạch ngang (3-80 ký tự).'; end if;
 if length(trim(coalesce(p_title,''))) not between 2 and 100 then raise exception 'Tên sản phẩm phải từ 2 đến 100 ký tự.'; end if;
 if p_category not in ('vip','cosmetic','server_boost') then raise exception 'Nhóm sản phẩm không hợp lệ.'; end if;
 if p_price_vnd<1000 or p_price_vnd>100000000 then raise exception 'Giá phải từ 1.000đ đến 100.000.000đ.'; end if;
 if p_duration_days is not null and p_duration_days not between 1 and 3650 then raise exception 'Thời hạn phải từ 1 đến 3650 ngày hoặc để trống cho vĩnh viễn.'; end if;
 insert into public.kw_commerce_products(slug,title,description,category,price_vnd,duration_days,active,updated_at)
 values(trim(p_slug),trim(p_title),left(coalesce(p_description,''),500),p_category,p_price_vnd,p_duration_days,coalesce(p_active,true),now())
 on conflict(slug) do update set title=excluded.title,description=excluded.description,
 category=excluded.category,price_vnd=excluded.price_vnd,duration_days=excluded.duration_days,
 active=excluded.active,updated_at=now()
 returning id into v_id;
 return v_id;
end;
$$;

create or replace function public.kw_commerce_admin_set_product_active(p_slug text,p_active boolean)
returns boolean language plpgsql security definer set search_path=public
as $$
begin
 if not public.kw_commerce_is_admin() then raise exception 'Chỉ ADMIN mới được quản lý sản phẩm.'; end if;
 update public.kw_commerce_products set active=p_active,updated_at=now() where slug=p_slug;
 if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
 return true;
end;
$$;

create or replace function public.kw_commerce_award_order_points()
returns trigger language plpgsql security definer set search_path=public
as $$
declare v_points integer;
begin
 if new.status='paid'
    and coalesce(new.buyer_note,'')<>'POINTS_REDEMPTION'
    and coalesce(new.buyer_note,'') not like 'GIFT_FROM:%'
    and coalesce(new.buyer_note,'') not like 'ADMIN_GRANT:%'
    and (tg_op='INSERT' or old.status is distinct from 'paid') then
  v_points:=greatest(1,floor(new.total_vnd/1000.0)::integer);
  insert into public.kw_commerce_points_ledger(user_id,points,reason,source_ref)
  values(new.user_id,v_points,'Điểm từ đơn hàng '||new.order_code,'order:'||new.id::text)
  on conflict(user_id,source_ref) do nothing;
 end if;
 return new;
end;
$$;

create or replace function public.kw_commerce_admin_grant_entitlement(
 p_user_id uuid,p_product_slug text,p_duration_days integer default null
) returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_product public.kw_commerce_products%rowtype;
 v_order uuid; v_entitlement uuid; v_days integer; v_code text;
begin
 if not public.kw_commerce_is_admin() then raise exception 'Chỉ ADMIN mới được cấp quyền.'; end if;
 if p_user_id is null or not exists(select 1 from auth.users where id=p_user_id) then raise exception 'Không tìm thấy tài khoản.'; end if;
 select * into v_product from public.kw_commerce_products where slug=p_product_slug;
 if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
 v_days:=coalesce(p_duration_days,v_product.duration_days);
 if v_days is not null and v_days not between 1 and 3650 then raise exception 'Thời hạn không hợp lệ.'; end if;
 v_code:='KW-ADMIN-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
 insert into public.kw_commerce_orders(order_code,user_id,status,total_vnd,transfer_content,buyer_note,paid_at,confirmed_by)
 values(v_code,p_user_id,'paid',1,'ADMIN GRANT','ADMIN_GRANT:'||auth.uid()::text,now(),auth.uid())
 returning id into v_order;
 insert into public.kw_commerce_order_items(order_id,product_id,product_slug,title_snapshot,category_snapshot,quantity,unit_price_vnd,duration_days)
 values(v_order,v_product.id,v_product.slug,v_product.title,v_product.category,1,1,v_days);
 insert into public.kw_commerce_entitlements(user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at)
 values(p_user_id,v_order,v_product.id,v_product.slug,v_product.title,v_product.category,now(),
  case when v_days is null then null else now()+make_interval(days=>v_days) end)
 returning id into v_entitlement;
 return jsonb_build_object('ok',true,'entitlement_id',v_entitlement,'title',v_product.title);
end;
$$;

create or replace function public.kw_commerce_admin_revoke_entitlement(p_entitlement_id uuid)
returns boolean language plpgsql security definer set search_path=public
as $$
begin
 if not public.kw_commerce_is_admin() then raise exception 'Chỉ ADMIN mới được thu hồi quyền.'; end if;
 update public.kw_commerce_entitlements
 set revoked_at=coalesce(revoked_at,now()),revoked_by=auth.uid()
 where id=p_entitlement_id;
 if not found then raise exception 'Không tìm thấy quyền lợi.'; end if;
 return true;
end;
$$;

revoke all on function public.kw_commerce_admin_upsert_product(text,text,text,text,integer,integer,boolean) from public,anon;
revoke all on function public.kw_commerce_admin_set_product_active(text,boolean) from public,anon;
revoke all on function public.kw_commerce_admin_grant_entitlement(uuid,text,integer) from public,anon;
revoke all on function public.kw_commerce_admin_revoke_entitlement(uuid) from public,anon;
grant execute on function public.kw_commerce_admin_upsert_product(text,text,text,text,integer,integer,boolean) to authenticated;
grant execute on function public.kw_commerce_admin_set_product_active(text,boolean) to authenticated;
grant execute on function public.kw_commerce_admin_grant_entitlement(uuid,text,integer) to authenticated;
grant execute on function public.kw_commerce_admin_revoke_entitlement(uuid) to authenticated;
grant execute on function public.kw_commerce_has_perk(text) to authenticated;
grant execute on function public.kw_commerce_public_badges(uuid[]) to authenticated;

commit;
