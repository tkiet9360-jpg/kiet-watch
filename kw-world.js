(()=>{"use strict";
const URL="https://mdbnbgxxxglzbfpgttrv.supabase.co",KEY="sb_publishable_yxUfYEmeMb3sZAvXLvRLXQ_eqK-XDCP";
const db=window.supabase.createClient(URL,KEY),$=id=>document.getElementById(id);
let user=null,pet=null,xp=0;
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const level=x=>Math.floor(Math.sqrt(Math.max(0,x)/100))+1;
const badge=x=>x>=1000?"👑 Huyền thoại":x>=500?"💎 Kim cương":x>=200?"🏆 Cao thủ":x>=50?"⭐ Năng động":"🌱 Tân binh";
const roomCode=()=>($("roomCode")?.textContent||"").trim().slice(0,32);
function style(){if($("kwWorldStyle"))return;const s=document.createElement("style");s.id="kwWorldStyle";s.textContent=`
#kwWorldPanel{color:#fff4d2;background:linear-gradient(145deg,#17130d,#38270e);border:1px solid #d9aa4d;border-radius:13px;padding:11px;margin:10px 0}
#kwWorldPanel input,#kwWorldPanel select{box-sizing:border-box;max-width:100%;min-width:0;padding:8px;border:1px solid #b88b39;border-radius:8px;background:#17130d;color:#fff4d2}
#kwWorldPanel button{background:linear-gradient(120deg,#f5d98b,#a87524);color:#211606;border:0;border-radius:8px;padding:8px 10px;margin:3px;font-weight:700}
.kwWorldRow{display:flex;gap:6px;flex-wrap:wrap;align-items:center;margin:7px 0}.kwWorldCard{padding:9px;margin:7px 0;border:1px solid #d6aa554d;border-radius:10px;background:#ffffff09}.kwWorldHint{font-size:11px;color:#e9d5a5}.kwWorldOpts{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:5px}.kwWorldOpts button{width:100%;min-height:38px}
`;document.head.appendChild(s)}
function mount(){style();const feed=$("kwFeedPanel");if(feed&&!$("kwWorldPanel")){const p=document.createElement("section");p.id="kwWorldPanel";p.innerHTML=`
<b>🐾 THẾ GIỚI KIỆT WATCH</b><div id="kwWorldStatus" class="kwWorldHint">Đang tải hồ sơ...</div>
<div class="kwWorldCard"><b id="kwWorldPetTitle">🐾 Thú cưng của bạn</b><div class="kwWorldRow"><select id="kwWorldSpecies"><option value="meo">🐱 Mèo</option><option value="cho">🐶 Chó</option><option value="tho">🐰 Thỏ</option><option value="rong">🐉 Rồng</option></select><input id="kwWorldPetName" maxlength="20" placeholder="Tên thú cưng" style="flex:1"><button id="kwWorldPetSave">LƯU</button></div><button id="kwWorldFeedPet">🍖 CHO ĂN (+5 XP)</button><div class="kwWorldHint" id="kwWorldPetHint">Cho ăn tối đa 1 lần mỗi giờ.</div></div>
<div class="kwWorldCard"><b>🏅 CẤP ĐỘ & HUY HIỆU</b><div id="kwWorldLevel"></div><div class="kwWorldHint">XP nhận từ chăm thú cưng và trả lời đúng câu đố.</div></div>`;
feed.appendChild(p);$("kwWorldPetSave").onclick=savePet;$("kwWorldFeedPet").onclick=feedPet;}

}
async function action(name,payload={}){const {data,error}=await db.rpc("kw_world_action",{p_action:name,p_payload:payload});if(error)throw error;return data||{}}
async function loadWorld(){if(!user)return;try{const d=await action("init");xp=d.xp||0;pet=d.pet;renderWorld();}catch(e){$("kwWorldStatus")&&($("kwWorldStatus").textContent="Chưa bật tính năng. QTV cần chạy file kw-world-setup.sql trong Supabase.");}}
function renderWorld(){if($("kwWorldStatus"))$("kwWorldStatus").textContent="Đã kết nối tài khoản KIỆT WATCH.";if(pet){$("kwWorldPetTitle").textContent=({meo:"🐱",cho:"🐶",tho:"🐰",rong:"🐉"}[pet.species]||"🐾")+" "+pet.pet_name;$("kwWorldPetName").value=pet.pet_name;$("kwWorldSpecies").value=pet.species;$("kwWorldPetHint").textContent=pet.last_fed_at?"Lần cho ăn gần nhất: "+new Date(pet.last_fed_at).toLocaleString("vi-VN"):"Thú cưng đang đói bụng!";}if($("kwWorldLevel"))$("kwWorldLevel").textContent="Cấp "+level(xp)+" • "+xp+" XP • "+badge(xp);}
async function savePet(){try{const d=await action("rename_pet",{pet_name:$("kwWorldPetName").value,species:$("kwWorldSpecies").value});pet=d.pet;renderWorld();$("kwWorldStatus").textContent="Đã lưu thú cưng!";}catch(e){$("kwWorldStatus").textContent=e.message}}
async function feedPet(){try{const d=await action("feed_pet");xp=d.xp;await loadWorld();$("kwWorldPetHint").textContent=d.message;}catch(e){$("kwWorldPetHint").textContent=e.message}}





function start(userObj){if(user?.id===userObj.id&&$("kwWorldPanel"))return;user=userObj;mount();loadWorld();}
function boot(){db.auth.onAuthStateChange((_e,s)=>{if(s?.user)start(s.user);else{user=null;$("kwWorldPanel")?.remove();}});window.addEventListener("kw-auth-ready",e=>{if(e.detail?.id)start(e.detail)});db.auth.getSession().then(({data})=>{if(data.session?.user)start(data.session.user)});document.addEventListener("visibilitychange",()=>{if(!document.hidden&&user){loadWorld()}});}
boot();
})();