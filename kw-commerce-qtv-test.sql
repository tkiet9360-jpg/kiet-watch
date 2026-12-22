-- KIET WATCH: grant all store entitlements to the signed-in QTV for testing.
-- No bank details, payment, or real customer order are required.
create or replace function public.kw_commerce_admin_grant_test_entitlements()
returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_user uuid := auth.uid();
  v_existing uuid;
  v_order uuid;
  v_code text;
  v_total integer := 0;
  v_count integer := 0;
  v_product record;
begin
  if v_user is null or not public.kw_commerce_is_admin() then
    raise exception 'Chỉ tài khoản ADMIN/QTV mới được cấp quyền lợi thử nghiệm.';
  end if;

  select id into v_existing
  from public.kw_commerce_orders
  where user_id=v_user
    and buyer_note='QTV_TEST_ALL_BENEFITS'
    and status='paid'
  order by created_at desc
  limit 1;

  if v_existing is not null then
    select count(*) into v_count
    from public.kw_commerce_entitlements
    where order_id=v_existing;
    return jsonb_build_object('ok',true,'already_granted',true,'entitlements',v_count);
  end if;

  select coalesce(sum(price_vnd),0) into v_total
  from public.kw_commerce_products
  where active=true;

  if v_total < 1 then
    raise exception 'Cửa hàng chưa có sản phẩm đang hoạt động.';
  end if;

  v_code := 'KW-TEST-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));

  insert into public.kw_commerce_orders(
    order_code,user_id,status,total_vnd,transfer_content,buyer_note,paid_at,confirmed_by
  ) values (
    v_code,v_user,'paid',v_total,'QTV TEST - NO PAYMENT',
    'QTV_TEST_ALL_BENEFITS',now(),v_user
  ) returning id into v_order;

  for v_product in
    select * from public.kw_commerce_products where active=true order by price_vnd
  loop
    insert into public.kw_commerce_order_items(
      order_id,product_id,product_slug,title_snapshot,category_snapshot,
      quantity,unit_price_vnd,duration_days
    ) values (
      v_order,v_product.id,v_product.slug,v_product.title,v_product.category,
      1,v_product.price_vnd,v_product.duration_days
    );

    insert into public.kw_commerce_entitlements(
      user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at
    ) values (
      v_user,v_order,v_product.id,v_product.slug,v_product.title,v_product.category,
      now(),
      case when v_product.duration_days is null then null
           else now()+make_interval(days=>v_product.duration_days) end
    );
    v_count := v_count+1;
  end loop;

  return jsonb_build_object('ok',true,'already_granted',false,'entitlements',v_count,'order_code',v_code);
end;
$$;

grant execute on function public.kw_commerce_admin_grant_test_entitlements() to authenticated;
