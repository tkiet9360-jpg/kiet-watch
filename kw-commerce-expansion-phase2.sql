-- KIET WATCH COMMERCE EXPANSION PHASE 2
-- Loyalty points, daily check-in, redemption rewards and extra cosmetics.
begin;

insert into public.kw_commerce_products(slug,title,description,category,price_vnd,duration_days) values
('name-effect-gold','Hiệu ứng tên Vàng','Tên hiển thị ánh vàng trong khu vực hồ sơ và phòng.','cosmetic',18000,null),
('profile-background-royal','Nền hồ sơ Hoàng Gia','Nền hồ sơ phong cách Hoàng Gia.','cosmetic',22000,null),
('chat-sticker-pack','Bộ sticker độc quyền','Bộ sticker thành viên cao cấp.','cosmetic',12000,null),
('vip-theme-ocean','Giao diện VIP Đại Dương','Tông màu đại dương dành cho thành viên.','cosmetic',15000,null),
('vip-theme-royal','Giao diện VIP Hoàng Gia','Tông màu vàng đen Hoàng Gia.','cosmetic',19000,null),
('room-host-tools','Bộ công cụ chủ phòng','Ghi nhận quyền lợi công cụ chủ phòng; một số thao tác cần máy chủ phòng mới để thực thi an toàn.','vip',29000,30)
on conflict(slug) do nothing;

create table if not exists public.kw_commerce_points_ledger(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 points integer not null check(points<>0),
 reason text not null,
 source_ref text not null,
 created_at timestamptz not null default now(),
 unique(user_id,source_ref)
);
create index if not exists kw_commerce_points_user_created_idx on public.kw_commerce_points_ledger(user_id,created_at desc);

create table if not exists public.kw_commerce_daily_claims(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 claim_date date not null default (now() at time zone 'utc')::date,
 streak integer not null check(streak between 1 and 7),
 points integer not null check(points>0),
 created_at timestamptz not null default now(),
 unique(user_id,claim_date)
);
create index if not exists kw_commerce_daily_user_date_idx on public.kw_commerce_daily_claims(user_id,claim_date desc);

alter table public.kw_commerce_points_ledger enable row level security;
alter table public.kw_commerce_daily_claims enable row level security;
drop policy if exists kw_commerce_points_read on public.kw_commerce_points_ledger;
create policy kw_commerce_points_read on public.kw_commerce_points_ledger for select to authenticated using(user_id=auth.uid() or public.kw_commerce_is_admin());
drop policy if exists kw_commerce_daily_read on public.kw_commerce_daily_claims;
create policy kw_commerce_daily_read on public.kw_commerce_daily_claims for select to authenticated using(user_id=auth.uid() or public.kw_commerce_is_admin());
revoke all on public.kw_commerce_points_ledger,public.kw_commerce_daily_claims from anon,authenticated;
grant select on public.kw_commerce_points_ledger,public.kw_commerce_daily_claims to authenticated;

create or replace function public.kw_commerce_points_balance(p_user_id uuid default auth.uid())
returns integer language sql stable security definer set search_path=public
as $$
 select coalesce(sum(points),0)::integer from public.kw_commerce_points_ledger
 where user_id=coalesce(p_user_id,auth.uid())
 and (coalesce(p_user_id,auth.uid())=auth.uid() or public.kw_commerce_is_admin());
$$;

create or replace function public.kw_commerce_loyalty_tier(p_user_id uuid default auth.uid())
returns text language sql stable security definer set search_path=public
as $$
 select case
  when coalesce(sum(points),0)>=5000 then 'diamond'
  when coalesce(sum(points),0)>=2000 then 'gold'
  when coalesce(sum(points),0)>=500 then 'silver'
  else 'member' end
 from public.kw_commerce_points_ledger
 where user_id=coalesce(p_user_id,auth.uid())
 and (coalesce(p_user_id,auth.uid())=auth.uid() or public.kw_commerce_is_admin());
$$;

create or replace function public.kw_commerce_award_order_points()
returns trigger language plpgsql security definer set search_path=public
as $$
declare v_points integer;
begin
 if new.status='paid'
    and coalesce(new.buyer_note,'')<>'POINTS_REDEMPTION'
    and coalesce(new.buyer_note,'') not like 'GIFT_FROM:%'
    and (tg_op='INSERT' or old.status is distinct from 'paid') then
  v_points:=greatest(1,floor(new.total_vnd/1000.0)::integer);
  insert into public.kw_commerce_points_ledger(user_id,points,reason,source_ref)
  values(new.user_id,v_points,'Điểm từ đơn hàng '||new.order_code,'order:'||new.id::text)
  on conflict(user_id,source_ref) do nothing;
 end if;
 return new;
end;
$$;
drop trigger if exists kw_commerce_award_order_points_trg on public.kw_commerce_orders;
create trigger kw_commerce_award_order_points_trg
after insert or update of status on public.kw_commerce_orders
for each row execute function public.kw_commerce_award_order_points();

create or replace function public.kw_commerce_claim_daily_reward()
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_today date:=(now() at time zone 'utc')::date;
 v_last public.kw_commerce_daily_claims%rowtype;
 v_streak integer:=1;
 v_points integer;
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 perform pg_advisory_xact_lock(hashtext(v_user::text));
 select * into v_last from public.kw_commerce_daily_claims
 where user_id=v_user order by claim_date desc limit 1;
 if v_last.claim_date=v_today then raise exception 'Bạn đã nhận quà hôm nay. Hãy quay lại ngày mai.'; end if;
 if v_last.claim_date=v_today-1 then v_streak:=least(7,v_last.streak+1); end if;
 v_points:=case v_streak when 1 then 10 when 2 then 15 when 3 then 20 when 4 then 25 when 5 then 30 when 6 then 40 else 60 end;
 insert into public.kw_commerce_daily_claims(user_id,claim_date,streak,points)
 values(v_user,v_today,v_streak,v_points);
 insert into public.kw_commerce_points_ledger(user_id,points,reason,source_ref)
 values(v_user,v_points,'Điểm đăng nhập ngày '||v_today::text,'daily:'||v_today::text)
 on conflict(user_id,source_ref) do nothing;
 return jsonb_build_object('ok',true,'streak',v_streak,'points',v_points);
end;
$$;

create or replace function public.kw_commerce_redeem_points(p_product_slug text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 v_user uuid:=auth.uid();
 v_cost integer;
 v_product public.kw_commerce_products%rowtype;
 v_balance integer;
 v_order uuid;
 v_code text;
begin
 if v_user is null then raise exception 'Vui lòng đăng nhập.'; end if;
 v_cost:=case p_product_slug when 'profile-badge-vip' then 300 when 'royal-title' then 500 when 'avatar-frame-gold' then 700 when 'chat-sticker-pack' then 250 when 'name-effect-gold' then 800 else null end;
 if v_cost is null then raise exception 'Vật phẩm này không thể đổi bằng điểm.'; end if;
 select * into v_product from public.kw_commerce_products where slug=p_product_slug and active=true;
 if not found then raise exception 'Vật phẩm không khả dụng.'; end if;
 perform pg_advisory_xact_lock(hashtext(v_user::text));
 select coalesce(sum(points),0)::integer into v_balance from public.kw_commerce_points_ledger where user_id=v_user;
 if v_balance<v_cost then raise exception 'Không đủ điểm. Bạn có % điểm, cần % điểm.',v_balance,v_cost; end if;
 v_code:='KW-POINT-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
 insert into public.kw_commerce_orders(order_code,user_id,status,total_vnd,transfer_content,buyer_note,paid_at,confirmed_by)
 values(v_code,v_user,'paid',1,'ĐỔI ĐIỂM KIỆT WATCH','POINTS_REDEMPTION',now(),v_user)
 returning id into v_order;
 insert into public.kw_commerce_order_items(order_id,product_id,product_slug,title_snapshot,category_snapshot,quantity,unit_price_vnd,duration_days)
 values(v_order,v_product.id,v_product.slug,v_product.title,v_product.category,1,1,v_product.duration_days);
 insert into public.kw_commerce_entitlements(user_id,order_id,product_id,product_slug,title,category,starts_at,expires_at)
 values(v_user,v_order,v_product.id,v_product.slug,v_product.title,v_product.category,now(),
  case when v_product.duration_days is null then null else now()+make_interval(days=>v_product.duration_days) end);
 insert into public.kw_commerce_points_ledger(user_id,points,reason,source_ref)
 values(v_user,-v_cost,'Đổi vật phẩm: '||v_product.title,'redeem:'||v_order::text);
 return jsonb_build_object('ok',true,'title',v_product.title,'spent',v_cost,'balance',v_balance-v_cost);
end;
$$;

grant execute on function public.kw_commerce_points_balance(uuid) to authenticated;
grant execute on function public.kw_commerce_loyalty_tier(uuid) to authenticated;
grant execute on function public.kw_commerce_claim_daily_reward() to authenticated;
grant execute on function public.kw_commerce_redeem_points(text) to authenticated;

commit;
