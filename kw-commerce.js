/* KIET WATCH COMMERCE MODULE - additive only */
(()=> {
"use strict";
const waitForDb=()=>new Promise((resolve)=>{
 let tries=0;
 const timer=setInterval(()=>{tries++;if(window.kwDb){clearInterval(timer);resolve(window.kwDb);}else if(tries>100)clearInterval(timer);},100);
});
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const money=n=>new Intl.NumberFormat("vi-VN").format(Number(n)||0)+"đ";
const statusLabel=s=>s==="paid"?"Đã thanh toán":s==="cancelled"?"Đã hủy":"Chờ chuyển khoản";
async function start(){
 const db=await waitForDb(); if(!db)return;
 const style=document.createElement("style");
 style.textContent=`
 #kwStoreSettings{margin:10px 0;border:1px solid #b99238;border-radius:16px;background:linear-gradient(145deg,#11100d,#201a0d);color:#f9edc5;overflow:hidden}
 #kwStoreSettings>summary{display:flex;align-items:center;justify-content:space-between;gap:8px;cursor:pointer;list-style:none;padding:13px;color:#ffe39a;font-weight:900}
 #kwStoreSettings>summary::-webkit-details-marker{display:none}
 #kwStoreSettings>summary:after{content:"＋";font-size:16px}
 #kwStoreSettings[open]>summary:after{content:"－"}
 #kwStoreSettings>summary span{font-size:10px;font-weight:500;color:#d8c18a;text-align:right}
 #kwStoreSettings .kw-store-body{padding:0 8px 8px}
 #kwCommerce{margin:0}
 #kwCommerce{margin:10px 0;background:linear-gradient(145deg,#11100d,#201a0d);border:1px solid #b99238;border-radius:16px;padding:14px;color:#f9edc5;box-shadow:0 8px 24px #0005}
 #kwCommerce h2,#kwCommerce h3{color:#f5d77b;margin:4px 0 10px}
 #kwCommerce .kwc-muted{color:#c9bd9b;font-size:12px;line-height:1.5}
 #kwCommerce .kwc-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:9px;margin:12px 0}
 #kwCommerce .kwc-product{border:1px solid #80652a;background:#ffffff08;border-radius:12px;padding:10px;display:flex;flex-direction:column;gap:7px}
 #kwCommerce .kwc-product strong{font-size:13px;color:#ffe39a}
 #kwCommerce .kwc-product p{font-size:11px;color:#cfc5a9;flex:1;margin:0;line-height:1.4}
 #kwCommerce button{background:linear-gradient(120deg,#f5d77b,#a87820);color:#211707;font-weight:900}
 #kwCommerce .kwc-secondary{background:#ffffff18;color:#f9edc5;border:1px solid #8b713c}
 #kwCommerce input{background:#ffffff10;border:1px solid #80652a;color:#fff}
 #kwCommerce .kwc-row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
 #kwCommerce .kwc-row>*{flex:1;min-width:120px}
 #kwCommerce .kwc-order{border:1px solid #6e592c;border-radius:10px;padding:10px;margin:8px 0;background:#ffffff08;font-size:12px}
 #kwCommerce .kwc-admin-settings{border-top:1px solid #80652a;margin-top:14px;padding-top:10px}
 #kwCommerce .kwc-admin-settings>summary{display:flex;align-items:center;justify-content:space-between;gap:8px;cursor:pointer;list-style:none;padding:10px;border:1px solid #a98538;border-radius:10px;background:linear-gradient(120deg,#3a2b10,#1b170d);color:#ffe39a;font-size:12px;font-weight:900}
 #kwCommerce .kwc-admin-settings>summary::-webkit-details-marker{display:none}
 #kwCommerce .kwc-admin-settings>summary:after{content:"＋";font-size:16px;color:#ffd875}
 #kwCommerce .kwc-admin-settings[open]>summary:after{content:"－"}
 #kwCommerce .kwc-admin-settings>summary span{font-size:10px;font-weight:500;color:#d8c18a;text-align:right}
 #kwCommerce .kwc-admin-settings-body{padding:10px 2px 2px}
 #kwCommerce .kwc-hidden{display:none!important}
 #kwCommerce .kwc-payment{border:1px dashed #d7b65d;border-radius:12px;padding:12px;margin:10px 0;background:#0004}
 #kwCommerce img{max-width:210px;width:100%;border-radius:8px;background:white}
  #kwCommerce .kwc-active{border:1px solid #cda64b;background:linear-gradient(120deg,#4a3512,#17120a);border-radius:10px;padding:10px;margin:8px 0;color:#ffe9ad;font-size:12px}
 #kwCommerce .kwc-loyalty{border:1px solid #8f7438;background:linear-gradient(135deg,#182d40,#16120b);border-radius:12px;padding:11px;margin:10px 0}
 #kwCommerce .kwc-points{display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin:8px 0}
 #kwCommerce .kwc-points strong{font-size:27px;color:#ffe28a}
 #kwCommerce .kwc-points span{font-size:11px;color:#d8c99e}
 #kwCommerce .kwc-points b{margin-left:auto;padding:5px 9px;border:1px solid #c9a34d;border-radius:20px;color:#ffe28a;font-size:10px}
 #kwCommerce select{min-width:130px;flex:1;background:#17283a;color:#fff;border:1px solid #80652a;border-radius:9px;padding:9px}
  #kwCommerce .kwc-perk{padding:5px 0;border-bottom:1px solid #ffffff18}
  #profileAvatar.kwPerkFrame,#myAvatar.kwPerkFrame{border:3px solid #e8bd55!important;box-shadow:0 0 0 3px #e8bd5544,0 0 16px #ffd45c99!important}
  #kwCommerce .kwc-admin-tools{border:1px solid #a98538;border-radius:10px;padding:10px;margin:10px 0;background:#0003}
  #kwCommerce .kwc-admin-tools h3{margin-top:4px}
  #kwCommerce .kwc-admin-tools input,#kwCommerce .kwc-admin-tools select{width:100%;box-sizing:border-box;margin:3px 0}
  #kwCommerce .kwc-admin-product{display:flex;align-items:center;justify-content:space-between;gap:8px;border-bottom:1px solid #ffffff18;padding:7px 0;font-size:11px}
  body.kwPerkNameGold #selfLabel,body.kwPerkNameGold #profileNameInput{color:#ffe18a!important;text-shadow:0 0 8px #ffd45c,0 0 14px #e8a51a}
  body.kwPerkNameGold #cameraGrid .cameraTile>span{color:#ffe18a;text-shadow:0 0 7px #d69b20}
  body.kwPerkOcean #socialPanel,body.kwPerkOcean #chatPanel{border-color:#38c7ef!important;box-shadow:0 0 14px #38c7ef44}
  body.kwPerkRoyalTheme #socialPanel,body.kwPerkRoyalTheme #chatPanel{border-color:#d6ad50!important;box-shadow:0 0 14px #d6ad5044}
  body.kwPerkRoyalBg #socialPanel{background:linear-gradient(135deg,#35250c,#111827)!important}
  body.kwPerkHostTools #roomTools{outline:1px solid #e8bd55;box-shadow:0 0 12px #e8bd5544}
  body.kwPerkVip #profileMeta:after{content:"  •  VIP";display:inline-block;color:#ffe18a;font-weight:900}
  body.kwPerkGold #profileMeta:after{content:"  •  VIP GOLD";display:inline-block;color:#ffe18a;font-weight:900;text-shadow:0 0 8px #ffd45c}
  body.kwPerkBadge #profileMeta:before{content:"🏅 ";display:inline}
  body.kwPerkGold #profileAvatar,body.kwPerkGold #myAvatar{border-color:#ffe18a!important;box-shadow:0 0 0 3px #dba83b66,0 0 18px #ffd45c!important}
  body.kwPerkTheme #socialPanel,body.kwPerkTheme #chatPanel{border-color:#b995ff!important;box-shadow:0 0 14px #a78bfa55,inset 0 0 18px #a78bfa18}
  body.kwPerkRoyal #profileMeta:before{content:"👑 HOÀNG GIA · ";color:#ffe18a;font-weight:1000}
  body.kwPerkFrame #profileAvatar{border-radius:16px!important;outline:2px solid #ffe08a;outline-offset:2px}
  #kwcPerkBadge{display:inline-block;margin:3px 0;padding:3px 8px;border:1px solid #e8bd55;border-radius:20px;background:#4b3512;color:#ffe7a6;font-size:10px;font-weight:900}
  #selfTile.kwPerkVip{box-shadow:0 0 12px #e8bd5577}

 @media(max-width:480px){#kwCommerce{padding:10px}#kwCommerce .kwc-grid{grid-template-columns:1fr 1fr}}
 `;
 document.head.appendChild(style);
 const storeWrap=document.createElement("details");storeWrap.id="kwStoreSettings";storeWrap.className="panel kw-store-wrap";storeWrap.innerHTML=`<summary>🛍️ CỬA HÀNG <span>Mua vật phẩm, VIP và quản lý quyền lợi</span></summary><div class="kw-store-body"></div>`;
const root=document.createElement("section");root.id="kwCommerce";root.className="panel";
 root.innerHTML=`
 <div class="kwc-row"><div><h2>👑 KIỆT WATCH • CỬA HÀNG</h2><div class="kwc-muted">VIP thành viên • Vật phẩm hồ sơ • Nâng cấp máy chủ</div></div><button id="kwcRefresh" class="kwc-secondary" type="button">↻ Làm mới</button></div>
 <div id="kwcStatus" class="kwc-muted" style="margin:8px 0">Đang tải cửa hàng…</div>
 <div id="kwcProducts" class="kwc-grid"></div>
 <div id="kwcPayment" class="kwc-payment kwc-hidden"></div>
 <div id="kwcActivePerks" class="kwc-active kwc-hidden"></div>
 <section class="kwc-loyalty">
  <h3>💎 KIỆT POINTS • THÀNH VIÊN THÂN THIẾT</h3>
  <div class="kwc-points"><strong id="kwcPointsBalance">0</strong><span>điểm tích lũy</span><b id="kwcLoyaltyTier">MEMBER</b></div>
  <p class="kwc-muted">Nhận điểm khi đơn hàng được QTV xác nhận thanh toán. Điểm có thể đổi vật phẩm trong cửa hàng.</p>
  <button id="kwcDailyClaim" type="button">🎁 Nhận quà đăng nhập hôm nay</button>
  <span id="kwcDailyStatus" class="kwc-muted"></span>
  <h3>🎟️ Đổi điểm lấy vật phẩm</h3>
  <div class="kwc-row"><select id="kwcRedeemProduct"><option value="profile-badge-vip">Huy hiệu VIP • 300 điểm</option><option value="royal-title">Danh hiệu Hoàng Gia • 500 điểm</option><option value="avatar-frame-gold">Khung Hoàng Gia • 700 điểm</option><option value="chat-sticker-pack">Bộ sticker • 250 điểm</option><option value="name-effect-gold">Hiệu ứng tên Vàng • 800 điểm</option></select><button id="kwcRedeem" type="button">Đổi điểm</button></div>
  <div id="kwcRedeemStatus" class="kwc-muted"></div>
 </section>
 <h3>🎁 Tặng vật phẩm cho thành viên</h3><p class="kwc-muted">VIP/VIP Gold còn hạn có thể tặng khung Hoàng Gia, huy hiệu VIP hoặc danh hiệu Hoàng Gia bằng UID tài khoản nhận.</p><div class="kwc-row"><input id="kwcGiftUid" placeholder="UID Supabase người nhận"><select id="kwcGiftProduct" aria-label="Vật phẩm muốn tặng"><option value="avatar-frame-gold">Khung hồ sơ Hoàng Gia</option><option value="profile-badge-vip">Huy hiệu VIP</option><option value="royal-title">Danh hiệu Hoàng Gia</option></select><button id="kwcSendGift" type="button">Gửi quà</button></div><div id="kwcGiftStatus" class="kwc-muted"></div><h3>🎖️ Quyền lợi đã mua</h3><div id="kwcEntitlements" class="kwc-muted">Đang tải…</div><h3>🧾 Đơn hàng của tao</h3><div id="kwcMyOrders" class="kwc-muted">Đang tải…</div>
 <details id="kwcAdmin" class="kwc-hidden kwc-admin-settings"><summary>⚙️ CÀI ĐẶT CỬA HÀNG <span>Quản trị thanh toán và đơn hàng</span></summary><div class="kwc-admin-settings-body">
  <h3>🛡️ Quản lý thương mại QTV</h3>
  <p class="kwc-muted">Chế độ thử nghiệm: QTV có thể tự cấp toàn bộ sản phẩm/quyền lợi cửa hàng cho tài khoản ADMIN, không cần thanh toán.</p>
  <button id="kwcGrantTest" type="button">🧪 Kích hoạt toàn bộ quyền lợi thử nghiệm cho QTV</button>
  <p class="kwc-muted">Gói thử nghiệm chỉ cấp một lần, không tạo giao dịch ngân hàng và không thu tiền.</p>
  <p class="kwc-muted">Cấu hình QR/ngân hàng có thể thực hiện sau.</p>
  <div class="kwc-row"><input id="kwcBankCode" placeholder="Mã ngân hàng VietQR, ví dụ MB"><input id="kwcBankName" placeholder="Tên ngân hàng"></div>
  <div class="kwc-row"><input id="kwcAccountNo" placeholder="Số tài khoản nhận tiền"><input id="kwcAccountName" placeholder="Tên chủ tài khoản"></div>
  <button id="kwcSaveBank" type="button">Lưu thông tin ngân hàng</button>
  <h3 style="margin-top:14px">📥 Đơn chờ xác nhận</h3><div id="kwcPending" class="kwc-muted">Đang tải…</div>
  <section class="kwc-admin-tools">
   <h3>🧰 QUẢN LÝ SẢN PHẨM & QUYỀN</h3>
   <p class="kwc-muted">Chỉ ADMIN được thêm/sửa sản phẩm, bật tắt bán, cấp hoặc thu hồi quyền cho tài khoản.</p>
   <label>Mã sản phẩm (slug)</label><input id="kwcAdminSlug" placeholder="vd: vip-monthly">
   <label>Tên sản phẩm</label><input id="kwcAdminTitle" placeholder="Tên hiển thị">
   <label>Mô tả</label><input id="kwcAdminDesc" placeholder="Mô tả quyền lợi">
   <div class="kwc-row"><select id="kwcAdminCategory"><option value="vip">VIP</option><option value="cosmetic">Vật phẩm</option><option value="server_boost">Máy chủ</option></select><input id="kwcAdminPrice" type="number" min="1000" placeholder="Giá VND"></div>
   <label>Thời hạn (ngày; để trống = vĩnh viễn)</label><input id="kwcAdminDuration" type="number" min="1" max="3650" placeholder="30">
   <button id="kwcAdminSaveProduct" type="button">💾 Lưu / cập nhật sản phẩm</button>
   <div id="kwcAdminProductList" class="kwc-muted">Đang tải sản phẩm…</div>
   <h3>🧾 Danh sách quyền đã cấp</h3><div id="kwcAdminEntitlements" class="kwc-muted">Đang tải quyền…</div>
   <h3>🎟️ Cấp quyền thủ công</h3>
   <input id="kwcAdminTargetUid" placeholder="UID Supabase người nhận">
   <select id="kwcAdminGrantSlug"></select>
   <input id="kwcAdminGrantDays" type="number" min="1" max="3650" placeholder="Số ngày (để trống dùng mặc định sản phẩm)">
   <button id="kwcAdminGrant" type="button">Cấp quyền cho tài khoản</button>
   <div id="kwcAdminGrantStatus" class="kwc-muted"></div>
  </section>
 </div></details>`;
 const lobby=document.getElementById("lobby");
 const storeBody=storeWrap.querySelector(".kw-store-body");
 storeBody.appendChild(root);
 if(lobby){const lobbySettings=document.getElementById("kwLobbySettings");if(lobbySettings)lobbySettings.insertAdjacentElement("afterend",storeWrap);else lobby.appendChild(storeWrap);}else document.body.appendChild(storeWrap);
 const $=id=>root.querySelector("#"+id);
 let currentUser=null,products=[],selected=null;
 function msg(t){$("kwcStatus").textContent=t;}
 function applyPerks(rows){
  const active=(rows||[]).filter(x=>!x.revoked_at&&(!x.expires_at||new Date(x.expires_at).getTime()>Date.now()));
  const slugs=new Set(active.map(x=>x.product_slug));
  const vip=slugs.has("vip-monthly")||slugs.has("vip-gold-monthly");
  const gold=slugs.has("vip-gold-monthly");
  const frame=slugs.has("avatar-frame-gold");
  const badge=slugs.has("profile-badge-vip");
  const boost=slugs.has("server-boost-monthly")||slugs.has("server-priority-monthly");
  const theme=slugs.has("vip-theme-monthly");
  const roomAccess=slugs.has("vip-room-access-monthly");
  const royal=slugs.has("royal-title");
  const nameGold=slugs.has("name-effect-gold");
  const royalBg=slugs.has("profile-background-royal");
  const ocean=slugs.has("vip-theme-ocean");
  const royalTheme=slugs.has("vip-theme-royal");
  const hostTools=slugs.has("room-host-tools");
  document.body.classList.toggle("kwPerkVip",vip);
  document.body.classList.toggle("kwPerkGold",gold);
  document.body.classList.toggle("kwPerkFrame",frame);
  document.body.classList.toggle("kwPerkBadge",badge);
  document.body.classList.toggle("kwPerkBoost",boost);
  document.body.classList.toggle("kwPerkTheme",theme);
  document.body.classList.toggle("kwPerkRoyal",royal);
  document.body.classList.toggle("kwPerkNameGold",nameGold);
  document.body.classList.toggle("kwPerkRoyalBg",royalBg);
  document.body.classList.toggle("kwPerkOcean",ocean);
  document.body.classList.toggle("kwPerkRoyalTheme",royalTheme);
  document.body.classList.toggle("kwPerkHostTools",hostTools);
  ["profileAvatar","myAvatar"].forEach(id=>{const el=document.getElementById(id);if(el)el.classList.toggle("kwPerkFrame",frame||gold);});
  const tile=document.getElementById("selfTile");if(tile)tile.classList.toggle("kwPerkVip",vip||gold);
  const meta=document.getElementById("profileMeta");
  if(meta){
   let tag=document.getElementById("kwcPerkBadge");
   if(!tag){tag=document.createElement("span");tag.id="kwcPerkBadge";meta.insertAdjacentElement("afterend",tag);}
   tag.textContent=gold?"👑 VIP GOLD":vip?"⭐ VIP":badge?"🏅 HUY HIỆU VIP":frame?"✨ KHUNG HOÀNG GIA":"";
   tag.classList.toggle("kwc-hidden",!(vip||badge||frame));
  }
  const status=$("kwcActivePerks"),labels=[];
  if(vip)labels.push(gold?"VIP Gold: nhận diện và viền hồ sơ cao cấp đang hoạt động":"VIP: nhận diện thành viên VIP đang hoạt động");
  if(frame)labels.push("Khung hồ sơ Hoàng Gia đang áp dụng");
  if(badge)labels.push("Huy hiệu VIP đang hiển thị trên hồ sơ");
  if(theme)labels.push("Giao diện VIP đang áp dụng cho hồ sơ và khung chat");
  if(roomAccess)labels.push("Đã có quyền VIP Room; hệ thống phòng hiện tại vẫn dùng kênh Realtime chung nên chưa thể khóa phòng an toàn chỉ bằng quyền này");
  if(royal)labels.push("Danh hiệu Hoàng Gia đã được cấp");
  if(nameGold)labels.push("Hiệu ứng tên Vàng đang hoạt động");
  if(royalBg)labels.push("Nền hồ sơ Hoàng Gia đang hoạt động");
  if(ocean)labels.push("Giao diện Đại Dương đang hoạt động");
  if(royalTheme)labels.push("Giao diện Hoàng Gia đang hoạt động");
  if(hostTools)labels.push("Bộ công cụ chủ phòng đã được cấp; thao tác nâng cao phụ thuộc quyền máy chủ phòng");
  if(boost)labels.push("Ưu tiên máy chủ đã ghi nhận; chưa thể thay đổi thứ tự xử lý vì hệ thống phòng hiện chưa có bộ điều phối máy chủ");
  status.innerHTML=labels.length?("<b>✅ QUYỀN LỢI ĐANG HOẠT ĐỘNG</b>"+labels.map(x=>'<div class="kwc-perk">• '+esc(x)+'</div>').join("")):"";
  status.classList.toggle("kwc-hidden",!labels.length);
 }

 async function refresh(){
  const {data:{user},error}=await db.auth.getUser();
  currentUser=user||null;
  root.classList.toggle("kwc-hidden",!currentUser);
  if(!currentUser){msg("Đăng nhập để xem cửa hàng và đơn hàng.");return;}
  const [p,o,r,settings,role]=await Promise.all([
   db.from("kw_commerce_products").select("id,slug,title,description,category,price_vnd,duration_days,active").order("price_vnd"),
   db.from("kw_commerce_orders").select("id,order_code,status,total_vnd,transfer_content,created_at").order("created_at",{ascending:false}).limit(20),
   db.from("kw_commerce_entitlements").select("id,user_id,title,category,product_slug,starts_at,expires_at,created_at,revoked_at").order("created_at",{ascending:false}).limit(100),
   db.from("kw_commerce_settings").select("bank_code,bank_name,account_number,account_name").eq("id",1).maybeSingle(),
   db.from("kw_user_roles").select("role").eq("user_id",currentUser.id).maybeSingle()
  ]);
  if(p.error){msg("Chưa cài dữ liệu cửa hàng. QTV cần chạy file SQL thương mại trong Supabase.");$("kwcProducts").innerHTML="";return;}
  products=p.data||[];
  const [points,tier]=await Promise.all([
   db.rpc("kw_commerce_points_balance"),
   db.rpc("kw_commerce_loyalty_tier")
  ]);
  $("kwcPointsBalance").textContent=new Intl.NumberFormat("vi-VN").format(points.data||0);
  const tierNames={member:"MEMBER",silver:"SILVER",gold:"GOLD",diamond:"DIAMOND"};
  $("kwcLoyaltyTier").textContent=tierNames[tier.data]||"MEMBER";
  $("kwcProducts").innerHTML=products.filter(x=>x.active).map(x=>`<article class="kwc-product"><strong>${esc(x.title)}</strong><p>${esc(x.description)}</p><b>${money(x.price_vnd)}</b><button type="button" data-buy="${esc(x.slug)}">Mua ngay</button></article>`).join("")||"Chưa có sản phẩm.";
  const ownEntitlements=(r.data||[]).filter(x=>x.user_id===currentUser.id);
  applyPerks(ownEntitlements);
  const activeEntitlements=ownEntitlements.filter(x=>!x.revoked_at&&(!x.expires_at||new Date(x.expires_at).getTime()>Date.now()));
  $("kwcEntitlements").innerHTML=activeEntitlements.map(x=>`<div class="kwc-order"><b>${esc(x.title)}</b> • ${esc(x.category)}<br>${x.expires_at?"Hết hạn: "+new Date(x.expires_at).toLocaleString("vi-VN"):"Vĩnh viễn"}</div>`).join("")||"Chưa có quyền lợi đã kích hoạt.";
  $("kwcMyOrders").innerHTML=(o.data||[]).map(x=>`<div class="kwc-order"><b>${esc(x.order_code)}</b> • ${money(x.total_vnd)}<br>${esc(statusLabel(x.status))} • ${new Date(x.created_at).toLocaleString("vi-VN")}<br><span class="kwc-muted">${esc(x.transfer_content)}</span>${x.status==="pending"?`<br><button class="kwc-secondary" data-pay="${esc(x.id)}">Xem hướng dẫn chuyển khoản</button>`:""}</div>`).join("")||"Chưa có đơn hàng.";
  const isAdmin=role.data?.role==="admin";
  $("kwcAdmin").classList.toggle("kwc-hidden",!isAdmin);
  if(isAdmin){
   if(settings.data){$("kwcBankCode").value=settings.data.bank_code||"";$("kwcBankName").value=settings.data.bank_name||"";$("kwcAccountNo").value=settings.data.account_number||"";$("kwcAccountName").value=settings.data.account_name||"";}
   const pending=await db.from("kw_commerce_orders").select("id,order_code,user_id,total_vnd,transfer_content,created_at").eq("status","pending").order("created_at",{ascending:true}).limit(50);
   $("kwcPending").innerHTML=(pending.data||[]).map(x=>`<div class="kwc-order"><b>${esc(x.order_code)}</b><br>${money(x.total_vnd)} • UID: <small>${esc(x.user_id)}</small><br><span class="kwc-muted">${esc(x.transfer_content)}</span><br><button data-confirm="${esc(x.id)}">Xác nhận đã nhận tiền</button> <button class="kwc-secondary" data-cancel="${esc(x.id)}">Hủy đơn</button></div>`).join("")||"Không có đơn chờ.";
  }
  if(isAdmin){
   $("kwcAdminProductList").innerHTML=products.map(x=>`<div class="kwc-admin-product"><span><b>${esc(x.title)}</b><br><small>${esc(x.slug)} • ${money(x.price_vnd)} • ${x.active?"Đang bán":"Đã tắt"}</small></span><button class="kwc-secondary" type="button" data-product-toggle="${esc(x.slug)}" data-active="${x.active?"1":"0"}">${x.active?"Tắt bán":"Bật bán"}</button></div>`).join("")||"Chưa có sản phẩm.";
   $("kwcAdminGrantSlug").innerHTML=products.map(x=>`<option value="${esc(x.slug)}">${esc(x.title)} (${esc(x.slug)})</option>`).join("");
   $("kwcAdminEntitlements").innerHTML=(r.data||[]).filter(x=>!x.revoked_at).map(x=>`<div class="kwc-admin-product"><span><b>${esc(x.title)}</b><br><small>UID: ${esc(x.user_id)} • ${x.expires_at?"Hết hạn "+new Date(x.expires_at).toLocaleDateString("vi-VN"):"Vĩnh viễn"}</small></span><button class="kwc-secondary" type="button" data-revoke-entitlement="${esc(x.id)}">Thu hồi</button></div>`).join("")||"Không có quyền đang hoạt động.";
  }
  msg("Cửa hàng đã tải. Chọn sản phẩm để tạo đơn chuyển khoản ngân hàng.");
 }
 function showPayment(order){
  const qr=order.bank_code&&order.account_number?"https://img.vietqr.io/image/"+encodeURIComponent(order.bank_code)+"-"+encodeURIComponent(order.account_number)+"-compact2.png?amount="+order.total_vnd+"&addInfo="+encodeURIComponent(order.transfer_content)+"&accountName="+encodeURIComponent(order.account_name):"";
  $("kwcPayment").classList.remove("kwc-hidden");
  $("kwcPayment").innerHTML=`<h3>🏦 Hướng dẫn chuyển khoản</h3><b>Mã đơn: ${esc(order.order_code)}</b><p>Số tiền: <b>${money(order.total_vnd)}</b></p><p>Ngân hàng: ${esc(order.bank_name)}<br>Chủ tài khoản: ${esc(order.account_name)}<br>Số tài khoản: <b>${esc(order.account_number)}</b></p><p>Nội dung chuyển khoản (bắt buộc): <b>${esc(order.transfer_content)}</b></p>${qr?`<img alt="Mã QR chuyển khoản" src="${qr}">`:""}<p class="kwc-muted">Sau khi chuyển khoản, QTV kiểm tra sao kê và xác nhận. Không gửi mật khẩu hoặc mã OTP cho bất kỳ ai.</p><button id="kwcCopyTransfer" type="button">Sao chép nội dung chuyển khoản</button></div>`;
  $("kwcCopyTransfer").onclick=()=>navigator.clipboard?.writeText(order.transfer_content).then(()=>msg("Đã sao chép nội dung chuyển khoản.")).catch(()=>msg("Không sao chép được; hãy chọn và sao chép thủ công."));
 }
 root.addEventListener("click",async e=>{
  const revokeEntitlement=e.target.closest("[data-revoke-entitlement]");
  if(revokeEntitlement){
   if(!confirm("Thu hồi quyền lợi này ngay lập tức?"))return;
   revokeEntitlement.disabled=true;
   const {error}=await db.rpc("kw_commerce_admin_revoke_entitlement",{p_entitlement_id:revokeEntitlement.dataset.revokeEntitlement});
   msg(error?error.message:"Đã thu hồi quyền lợi.");await refresh();return;
  }
  const productToggle=e.target.closest("[data-product-toggle]");
  if(productToggle){productToggle.disabled=true;const {error}=await db.rpc("kw_commerce_admin_set_product_active",{p_slug:productToggle.dataset.productToggle,p_active:productToggle.dataset.active!=="1"});msg(error?error.message:"Đã cập nhật trạng thái sản phẩm.");await refresh();return;}
  const buy=e.target.closest("[data-buy]");
  if(buy){
   const slug=buy.dataset.buy;
   if(!currentUser){msg("Vui lòng đăng nhập.");return;}
   const {data,error}=await db.rpc("kw_commerce_create_order",{p_items:[{slug,quantity:1}],p_buyer_note:""});
   if(error){msg(error.message);return;}
   selected=data;showPayment(data);await refresh();showPayment(data);return;
  }
  const pay=e.target.closest("[data-pay]");
  if(pay){
   const {data,error}=await db.from("kw_commerce_orders").select("order_code,total_vnd,transfer_content,bank_code_snapshot,bank_name_snapshot,account_number_snapshot,account_name_snapshot").eq("id",pay.dataset.pay).single();
   if(error){msg(error.message);return;}
   showPayment({order_code:data.order_code,total_vnd:data.total_vnd,transfer_content:data.transfer_content,bank_code:data.bank_code_snapshot,bank_name:data.bank_name_snapshot,account_number:data.account_number_snapshot,account_name:data.account_name_snapshot});return;
  }
  const confirm=e.target.closest("[data-confirm]");
  if(confirm){confirm.disabled=true;const {error}=await db.rpc("kw_commerce_admin_confirm_order",{p_order_id:confirm.dataset.confirm});msg(error?error.message:"Đã xác nhận đơn và cấp quyền lợi.");await refresh();return;}
  const cancel=e.target.closest("[data-cancel]");
  if(cancel){cancel.disabled=true;const {error}=await db.rpc("kw_commerce_admin_cancel_order",{p_order_id:cancel.dataset.cancel});msg(error?error.message:"Đã hủy đơn.");await refresh();return;}
 });
 $("kwcDailyClaim").onclick=async()=>{
  const button=$("kwcDailyClaim"),status=$("kwcDailyStatus");
  button.disabled=true;status.textContent="Đang nhận quà đăng nhập…";
  const {data,error}=await db.rpc("kw_commerce_claim_daily_reward");
  button.disabled=false;
  status.textContent=error?error.message:("🎉 Ngày liên tiếp "+data.streak+": +"+data.points+" điểm!");
  if(!error)await refresh();
 };
 $("kwcRedeem").onclick=async()=>{
  const button=$("kwcRedeem"),status=$("kwcRedeemStatus"),slug=$("kwcRedeemProduct").value;
  button.disabled=true;status.textContent="Đang đổi điểm…";
  const {data,error}=await db.rpc("kw_commerce_redeem_points",{p_product_slug:slug});
  button.disabled=false;
  status.textContent=error?error.message:("Đã đổi "+data.title+" • trừ "+data.spent+" điểm. Còn "+data.balance+" điểm.");
  if(!error)await refresh();
 };
 window.kwLoadMemberBadges=async(ids)=>{
  if(!Array.isArray(ids)||!ids.length)return;
  const {data,error}=await db.rpc("kw_commerce_public_badges",{p_user_ids:ids});
  if(error)return;
  const map=new Map((data||[]).map(x=>[x.user_id,x]));
  document.querySelectorAll("#memberList .memberRow[data-user-id]").forEach(row=>{
   const badge=map.get(row.dataset.userId);if(!badge)return;
   let tag=row.querySelector(".kw-member-tier");if(!tag){tag=document.createElement("span");tag.className="kw-member-tier";tag.style.cssText="margin-left:6px;font-size:9px;font-weight:900;color:#ffe08a";row.querySelector("span")?.appendChild(tag);}
   tag.textContent=badge.vip_tier==="gold"?"👑 GOLD":badge.vip_tier==="vip"?"⭐ VIP":badge.has_royal_title?"👑 HOÀNG GIA":badge.has_vip_badge?"🏅 VIP":"";
  });
 };
 $("kwcSendGift").onclick=async()=>{
  const button=$("kwcSendGift"),recipient=$("kwcGiftUid").value.trim(),slug=$("kwcGiftProduct").value;
  if(!recipient){$("kwcGiftStatus").textContent="Nhập UID Supabase của người nhận.";return;}
  button.disabled=true;$("kwcGiftStatus").textContent="Đang kiểm tra quyền VIP và gửi quà an toàn…";
  const {data,error}=await db.rpc("kw_commerce_gift_item",{p_recipient_id:recipient,p_product_slug:slug});
  button.disabled=false;
  $("kwcGiftStatus").textContent=error?("Chưa gửi được quà: "+error.message):("Đã gửi "+(data?.product_title||"vật phẩm")+" thành công.");
  if(!error){$("kwcGiftUid").value="";await refresh();}
 };
 $("kwcAdminSaveProduct").onclick=async()=>{
  const slug=$("kwcAdminSlug").value.trim(),title=$("kwcAdminTitle").value.trim(),price=Number($("kwcAdminPrice").value),rawDays=$("kwcAdminDuration").value.trim(),days=rawDays?Number(rawDays):null,button=$("kwcAdminSaveProduct");
  button.disabled=true;
  const {error}=await db.rpc("kw_commerce_admin_upsert_product",{p_slug:slug,p_title:title,p_description:$("kwcAdminDesc").value,p_category:$("kwcAdminCategory").value,p_price_vnd:price,p_duration_days:days,p_active:true});
  button.disabled=false;msg(error?("Không lưu được: "+error.message):"Đã lưu sản phẩm.");if(!error)await refresh();
 };
 $("kwcAdminGrant").onclick=async()=>{
  const button=$("kwcAdminGrant"),uid=$("kwcAdminTargetUid").value.trim(),slug=$("kwcAdminGrantSlug").value,rawDays=$("kwcAdminGrantDays").value.trim();
  if(!uid){$("kwcAdminGrantStatus").textContent="Nhập UID tài khoản cần cấp quyền.";return;}
  button.disabled=true;$("kwcAdminGrantStatus").textContent="Đang cấp quyền…";
  const {data,error}=await db.rpc("kw_commerce_admin_grant_entitlement",{p_user_id:uid,p_product_slug:slug,p_duration_days:rawDays?Number(rawDays):null});
  button.disabled=false;$("kwcAdminGrantStatus").textContent=error?("Lỗi: "+error.message):("Đã cấp "+data.title+" cho tài khoản.");
  if(!error){$("kwcAdminTargetUid").value="";await refresh();}
 };
 $("kwcRefresh").onclick=refresh;
 $("kwcGrantTest").onclick=async()=>{
  const button=$("kwcGrantTest");button.disabled=true;msg("Đang cấp quyền lợi thử nghiệm cho QTV…");
  const {data,error}=await db.rpc("kw_commerce_admin_grant_test_entitlements");
  button.disabled=false;
  if(error){msg("Chưa cấp được quyền lợi thử nghiệm: "+error.message);return;}
  msg(data?.already_granted?"QTV đã có bộ quyền lợi thử nghiệm.":"Đã kích hoạt toàn bộ quyền lợi thử nghiệm cho QTV.");
  await refresh();
 };
 $("kwcSaveBank").onclick=async()=>{
  const {error}=await db.rpc("kw_commerce_admin_update_bank",{p_bank_code:$("kwcBankCode").value,p_bank_name:$("kwcBankName").value,p_account_number:$("kwcAccountNo").value,p_account_name:$("kwcAccountName").value});
  msg(error?error.message:"Đã lưu cấu hình ngân hàng.");if(!error)await refresh();
 };
 db.auth.onAuthStateChange(()=>setTimeout(refresh,250));
 await refresh();
}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",start,{once:true});else start();
})();