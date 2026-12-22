(()=>{"use strict";
const URL="https://mdbnbgxxxglzbfpgttrv.supabase.co",KEY="sb_publishable_yxUfYEmeMb3sZAvXLvRLXQ_eqK-XDCP";
const db=window.supabase.createClient(URL,KEY),$=id=>document.getElementById(id);
let user=null,active=null,started=false;
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
function mount(){const host=$("kwFeedPanel");if(!host||$("kwDmPanel"))return;const box=document.createElement("section");box.id="kwDmPanel";box.className="v2card";box.innerHTML=`
<style>
#kwDmPanel{margin-top:12px;border:1px solid #7edcff;background:linear-gradient(145deg,#102f4c,#071b30);color:#f5fbff}
#kwDmPanel input{width:100%;min-width:0;padding:9px;border-radius:8px;border:1px solid #ffffff40;background:#ffffff12;color:white;margin:4px 0}
#kwDmPanel button{margin:3px;padding:7px 9px;font-size:10px}
#kwDmList{display:grid;gap:5px;margin:7px 0}
.kwDmThread{padding:8px;border-radius:8px;background:#ffffff12;text-align:left;color:white;width:100%}
#kwDmMessages{height:220px;overflow:auto;display:flex;flex-direction:column;gap:6px;padding:7px;border:1px solid #ffffff25;border-radius:9px;background:#061525;margin:8px 0}
.kwDmBubble{max-width:85%;padding:7px 9px;border-radius:10px;background:#ffffff1b;overflow-wrap:anywhere;font-size:12px}
.kwDmBubble.mine{align-self:flex-end;background:#146e9e}
.kwDmBubble small{display:block;font-size:9px;color:#c5e8ff;margin-bottom:3px}
.kwDmHint{font-size:10px;color:#bdeaff}
</style>
<div style="display:flex;justify-content:space-between;align-items:center;gap:6px"><b>💬 TIN NHẮN RIÊNG</b><button id="kwDmRefresh">↻ LÀM MỚI</button></div>
<div class="kwDmHint">Trò chuyện riêng giữa hai thành viên KIỆT WATCH.</div>
<div style="margin-top:8px"><input id="kwDmTarget" placeholder="UID thành viên muốn nhắn tin"><button id="kwDmNew">＋ TẠO CUỘC TRÒ CHUYỆN</button></div>
<div id="kwDmStatus" class="kwDmHint">Đang kết nối...</div>
<div id="kwDmList"></div>
<div id="kwDmRoom" style="display:none"><b id="kwDmTitle">Cuộc trò chuyện</b><div id="kwDmMessages"></div><form id="kwDmSend" style="display:flex;gap:5px"><input id="kwDmText" maxlength="4000" required placeholder="Viết tin nhắn..." style="flex:1"><button>GỬI</button></form></div>`;
host.appendChild(box);
$("kwDmNew").onclick=newChat;$("kwDmRefresh").onclick=loadThreads;$("kwDmSend").onsubmit=send;
}
function status(t){if($("kwDmStatus"))$("kwDmStatus").textContent=t}
async function loadThreads(){if(!user)return;status("Đang tải cuộc trò chuyện...");const {data:mine,error}=await db.from("kw_dm_participants").select("conversation_id").eq("user_id",user.id);if(error){status("Chưa thể tải tin nhắn: "+error.message);return}
const ids=(mine||[]).map(x=>x.conversation_id);if(!ids.length){$("kwDmList").innerHTML='<div class="kwDmHint">Chưa có cuộc trò chuyện nào.</div>';status("Sẵn sàng.");return}
const {data:rows,error:e}=await db.from("kw_dm_participants").select("conversation_id,user_id").in("conversation_id",ids);if(e){status("Lỗi tải thành viên: "+e.message);return}
const others=[...new Set((rows||[]).map(x=>x.user_id).filter(x=>x!==user.id))];let names={};if(others.length){const {data:p}=await db.from("kw_profiles").select("user_id,display_name,avatar_url").in("user_id",others);(p||[]).forEach(x=>names[x.user_id]=x.display_name||"Thành viên")}
$("kwDmList").innerHTML=ids.map(id=>{const namesIn=(rows||[]).filter(x=>x.conversation_id===id).map(x=>x.user_id===user.id?"Bạn":(names[x.user_id]||"Thành viên"));return '<button class="kwDmThread" data-dm-open="'+esc(id)+'">👤 '+esc(namesIn.join(" · "))+'</button>'}).join("");status("Đã tải "+ids.length+" cuộc trò chuyện.");
}
async function newChat(){const target=$("kwDmTarget").value.trim();if(!/^[0-9a-f]{8}-[0-9a-f-]{27,}$/i.test(target)){status("UID không hợp lệ. Hãy nhập UID Supabase của thành viên.");return}if(target===user.id){status("Không thể nhắn tin với chính mình.");return}
status("Đang tạo cuộc trò chuyện...");try{const {data:c,error}=await db.from("kw_dm_conversations").insert({created_by:user.id}).select("id").single();if(error)throw error;const {error:e}=await db.from("kw_dm_participants").insert([{conversation_id:c.id,user_id:user.id},{conversation_id:c.id,user_id:target}]);if(e)throw e;$("kwDmTarget").value="";await loadThreads();await openChat(c.id)}catch(e){status("Không tạo được: "+e.message)}}
async function openChat(id){active=id;$("kwDmRoom").style.display="block";$("kwDmTitle").textContent="💬 Cuộc trò chuyện riêng";await loadMessages()}
async function loadMessages(){if(!active)return;const {data,error}=await db.from("kw_dm_messages").select("id,sender_id,body,created_at").eq("conversation_id",active).order("created_at",{ascending:true}).limit(100);if(error){status("Không tải được tin nhắn: "+error.message);return}
$("kwDmMessages").innerHTML=(data||[]).map(m=>'<div class="kwDmBubble '+(m.sender_id===user.id?"mine":"")+'"><small>'+(m.sender_id===user.id?"Bạn":"Thành viên")+' · '+new Date(m.created_at).toLocaleString("vi-VN")+'</small>'+esc(m.body)+'</div>').join("")||'<div class="kwDmHint">Hãy gửi lời chào đầu tiên.</div>';$("kwDmMessages").scrollTop=$("kwDmMessages").scrollHeight}
async function send(ev){ev.preventDefault();if(!active)return;const body=$("kwDmText").value.trim();if(!body)return;const {error}=await db.from("kw_dm_messages").insert({conversation_id:active,sender_id:user.id,body});if(error){status("Gửi tin nhắn lỗi: "+error.message);return}$("kwDmText").value="";await loadMessages()}
$("kwDmPanel")?.addEventListener("click",e=>{const b=e.target.closest("[data-dm-open]");if(b)openChat(b.dataset.dmOpen)});
function boot(){db.auth.getSession().then(({data})=>{if(data.session?.user){user=data.session.user;mount();loadThreads();started=true}});db.auth.onAuthStateChange((_e,s)=>{user=s?.user||null;if(user){mount();loadThreads()}else{active=null;started=false;$("kwDmPanel")?.remove()}});document.addEventListener("click",e=>{const b=e.target.closest("[data-dm-open]");if(b)openChat(b.dataset.dmOpen)})}
boot();
})();