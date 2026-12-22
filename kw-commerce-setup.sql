-- KIET WATCH COMMERCE: VIP + STORE + SERVER BOOST, bank transfer
create extension if not exists pgcrypto;

create table if not exists public.kw_commerce_products (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  description text not null default '',
  category text not null check (category in ('vip','cosmetic','server_boost')),
  price_vnd integer not null check (price_vnd > 0),
  active boolean not null default true,
  duration_days integer,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.kw_commerce_settings (
  id integer primary key default 1 check (id = 1),
  bank_code text not null default '',
  bank_name text not null default '',
  account_number text not null default '',
  account_name text not null default '',
  transfer_prefix text not null default 'KIETWATCH',
  updated_at timestamptz not null default now()
);
insert into public.kw_commerce_settings(id) values (1) on conflict (id) do nothing;

create table if not exists public.kw_commerce_orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','paid','cancelled')),
  total_vnd integer not null check (total_vnd > 0),
  transfer_content text not null,
  bank_code_snapshot text not null default '',
  bank_name_snapshot text not null default '',
  account_number_snapshot text not null default '',
  account_name_snapshot text not null default '',
  buyer_note text not null default '',
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  confirmed_by uuid references auth.users(id)
);

create table if not exists public.kw_commerce_order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kw_commerce_orders(id) on delete cascade,
  product_id uuid not null references public.kw_commerce_products(id),
  product_slug text not null,
  title_snapshot text not null,
  category_snapshot text not null,
  quantity integer not null check (quantity between 1 and 10),
  unit_price_vnd integer not null check (unit_price_vnd > 0),
  duration_days integer
);

create table if not exists public.kw_commerce_entitlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  order_id uuid not null references public.kw_commerce_orders(id) on delete cascade,
  product_id uuid not null references public.kw_commerce_products(id),
  product_slug text not null,
  title text not null,
  category text not null,
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  unique(order_id, product_id)
);

create index if not exists kw_commerce_orders_user_created_idx on public.kw_commerce_orders(user_id, created_at desc);
create index if not exists kw_commerce_orders_status_idx on public.kw_commerce_orders(status, created_at desc);
create index if not exists kw_commerce_entitlements_user_idx on public.kw_commerce_entitlements(user_id, expires_at);

insert into public.kw_commerce_products(slug,title,description,category,price_vnd,duration_days) values
('vip-monthly','KIỆT WATCH VIP • 30 ngày','Huy hiệu VIP và quyền lợi thành viên cao cấp.','vip',30000,30),
('vip-gold-monthly','KIỆT WATCH VIP GOLD • 30 ngày','Gói VIP Gold với bộ nhận diện cao cấp.','vip',59000,30),
('avatar-frame-gold','Khung hồ sơ Hoàng Gia','Vật phẩm trang trí hồ sơ vĩnh viễn.','cosmetic',15000,null),
('profile-badge-vip','Huy hiệu VIP','Huy hiệu trang trí hồ sơ vĩnh viễn.','cosmetic',10000,null),
('server-boost-monthly','Nâng cấp máy chủ • 30 ngày','Gói tăng cường máy chủ cộng đồng; quyền lợi sẽ được áp dụng khi module máy chủ được kích hoạt.','server_boost',49000,30)
on conflict (slug) do nothing;

create or replace function public.kw_commerce_is_admin()
returns boolean language sql stable security definer set search_path=public
as $$
  select exists(
    select 1 from public.kw_user_roles r
    where r.user_id = auth.uid() and r.role = 'admin'
  );
$$;

alter table public.kw_commerce_products enable row level security;
alter table public.kw_commerce_settings enable row level security;
alter table public.kw_commerce_orders enable row level security;
alter table public.kw_commerce_order_items enable row level security;
alter table public.kw_commerce_entitlements enable row level security;

drop policy if exists kw_commerce_products_read on public.kw_commerce_products;
create policy kw_commerce_products_read on public.kw_commerce_products for select to authenticated using (active or public.kw_commerce_is_admin());
drop policy if exists kw_commerce_settings_read on public.kw_commerce_settings;
create policy kw_commerce_settings_read on public.kw_commerce_settings for select to authenticated using (true);
drop policy if exists kw_commerce_orders_read on public.kw_commerce_orders;
create policy kw_commerce_orders_read on public.kw_commerce_orders for select to authenticated using (user_id = auth.uid() or public.kw_commerce_is_admin());
drop policy if exists kw_commerce_items_read on public.kw_commerce_order_items;
create policy kw_commerce_items_read on public.kw_commerce_order_items for select to authenticated using (
  exists(select 1 from public.kw_commerce_orders o where o.id = order_id and (o.user_id = auth.uid() or public.kw_commerce_is_admin()))
);
drop policy if exists kw_commerce_entitlements_read on public.kw_commerce_entitlements;
create policy kw_commerce_entitlements_read on public.kw_commerce_entitlements for select to authenticated using (user_id = auth.uid() or public.kw_commerce_is_admin());

revoke all on public.kw_commerce_products, public.kw_commerce_settings, public.kw_commerce_orders, public.kw_commerce_order_items, public.kw_commerce_entitlements from anon;
grant select on public.kw_commerce_products, public.kw_commerce_settings, public.kw_commerce_orders, public.kw_commerce_order_items, public.kw_commerce_entitlements to authenticated;

create or replace function public.kw_commerce_create_order(p_items jsonb, p_buyer_note text default '')
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
  v_user uuid := auth.uid();
  v_order_id uuid;
  v_code text;
  v_transfer text;
  v_total integer := 0;
  v_settings public.kw_commerce_settings%rowtype;
  v_item jsonb;
  v_product public.kw_commerce_products%rowtype;
  v_qty integer;
begin
  if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 10 then
    raise exception 'Danh sách sản phẩm không hợp lệ.';
  end if;
  select * into v_settings from public.kw_commerce_settings where id=1;
  if coalesce(v_settings.account_number,'') = '' or coalesce(v_settings.bank_code,'') = '' or coalesce(v_settings.account_name,'') = '' then
    raise exception 'QTV chưa cấu hình thông tin ngân hàng.';
  end if;
  v_code := 'KW-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
  v_transfer := coalesce(v_settings.transfer_prefix,'KIETWATCH') || ' ' || v_code;
  insert into public.kw_commerce_orders(order_code,user_id,total_vnd,transfer_content,bank_code_snapshot,bank_name_snapshot,account_number_snapshot,account_name_snapshot,buyer_note)
  values(v_code,v_user,1,v_transfer,v_settings.bank_code,v_settings.bank_name,v_settings.account_number,v_settings.account_name,left(coalesce(p_buyer_note,''),300))
  returning id into v_order_id;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    select * into v_product from public.kw_commerce_products
    where slug = v_item->>'slug' and active = true for share;
    if not found then raise exception 'Sản phẩm không còn khả dụng: %', v_item->>'slug'; end if;
    v_qty := greatest(1,least(10,coalesce((v_item->>'quantity')::integer,1)));
    v_total := v_total + v_product.price_vnd * v_qty;
    insert into public.kw_commerce_order_items(order_id,product_id,product_slug,title_snapshot,category_snapshot,quantity,unit_price_vnd,duration_days)
    values(v_order_id,v_product.id,v_product.slug,v_product.title,v_product.category,v_qty,v_product.price_vnd,v_product.duration_days);
  end loop;
  if v_total < 1 then raise exception 'Tổng thanh toán không hợp lệ.'; end if;
  update public.kw_commerce_orders set total_vnd=v_total where id=v_order_id;
  return jsonb_build_object(
    'id',v_order_id,'order_code',v_code,'total_vnd',v_total,'transfer_content',v_transfer,
    'bank_code',v_settings.bank_code,'bank_name',v_settings.bank_name,
    'account_number',v_settings.account_number,'account_name',v_settings.account_name,'status','pending'
  );
end;
$$;

create or replace function public.kw_commerce_admin_update_bank(
  p_bank_code text,p_bank_name text,p_account_number text,p_account_name text
) returns boolean language plpgsql security definer set search_path=public
as $$
begin
  if not public.kw_commerce_is_admin() then raise exception 'Không có quyền QTV.'; end if;
  if length(trim(coalesce(p_bank_code,''))) < 2 or length(trim(coalesce(p_account_number,''))) < 5 or length(trim(coalesce(p_account_name,''))) < 2 then
    raise exception 'Vui lòng nhập đủ ngân hàng, số tài khoản và tên chủ tài khoản.';
  end if;
  update public.kw_commerce_settings set bank_code=upper(trim(p_bank_code)),bank_name=trim(p_bank_name),
    account_number=regexp_replace(trim(p_account_number),'\s','','g'),account_name=upper(trim(p_account_name)),updated_at=now()
  where id=1;
  return true;
end;
$$;

create or replace function public.kw_commerce_admin_confirm_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path=public
as $$
declare v_order public.kw_commerce_orders%rowtype; v_item record;
begin
  if not public.kw_commerce_is_admin() then raise exception 'Không có quyền QTV.'; end if;
  select * into v_order from public.kw_commerce_orders where id=p_order_id for update;
  if not found then raise exception 'Không tìm thấy đơn hàng.'; end if;
  if v_order.status='paid' then return true; end if;
  if v_order.status <> 'pending' then raise exception 'Đơn hàng không ở trạng thái chờ thanh toán.'; end if;
  update public.kw_commerce_orders set status='paid',paid_at=now(),confirmed_by=auth.uid() where id=p_order_id;
  for v_item in select * from public.kw_commerce_order_items where order_id=p_order_id
  loop
    insert into public.kw_commerce_entitlements(user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at)
    values(v_order.user_id,p_order_id,v_item.product_id,v_item.product_slug,v_item.title_snapshot,v_item.category_snapshot,now(),
      case when v_item.duration_days is null then null else now() + make_interval(days => v_item.duration_days) end)
    on conflict(order_id,product_id) do nothing;
  end loop;
  return true;
end;
$$;

create or replace function public.kw_commerce_admin_cancel_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path=public
as $$
begin
  if not public.kw_commerce_is_admin() then raise exception 'Không có quyền QTV.'; end if;
  update public.kw_commerce_orders set status='cancelled' where id=p_order_id and status='pending';
  return found;
end;
$$;

grant execute on function public.kw_commerce_is_admin() to authenticated;
grant execute on function public.kw_commerce_create_order(jsonb,text) to authenticated;
grant execute on function public.kw_commerce_admin_update_bank(text,text,text,text) to authenticated;
grant execute on function public.kw_commerce_admin_confirm_order(uuid) to authenticated;
grant execute on function public.kw_commerce_admin_cancel_order(uuid) to authenticated;
