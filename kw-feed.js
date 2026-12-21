(()=>{"use strict";
const URL="https://mdbnbgxxxglzbfpgttrv.supabase.co";
const KEY="sb_publishable_yxUfYEmeMb3sZAvXLvRLXQ_eqK-XDCP";
const BUCKET="kiet-watch-videos";
const db=window.supabase.createClient(URL,KEY);
const $=id=>document.getElementById(id);
let me=null,profile={};
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const say=s=>{if($("kwFeedStatus"))$("kwFeedStatus").textContent=s;};
const when=s=>{try{return new Date(s).toLocaleString("vi-VN",{dateStyle:"short",timeStyle:"short"});}catch{return "";}};
async function loadProfile(){if(!me)return;const {data}=await db.from("kw_profiles").select("display_name,avatar_url").eq("user_id",me.id).maybeSingle();profile=data||{};}
async function loadFeed(){
 if(!me)return;
 const box=$("kwFeedList");if(!box)return;box.innerHTML='<div class="socialHint">Đang tải bài đăng...</div>';
 const {data:posts,error}=await db.from("kw_feed_posts").select("id,user_id,caption,created_at").order("created_at",{ascending:false}).limit(60);
 if(error){box.innerHTML='<div class="socialHint">Chưa tải được bảng tin. Hãy kiểm tra đã chạy SQL thiết lập Bảng tin trong Supabase.</div>';return;}
 if(!posts?.length){box.innerHTML='<div class="socialHint">Chưa có bài đăng. Hãy là người đầu tiên chia sẻ ảnh nhé!</div>';return;}
 const ids=[...new Set(posts.map(p=>p.user_id))],pids=posts.map(p=>p.id);
 const [{data:profiles},{data:photos},{data:likes},{data:comments}]=await Promise.all([
 db.from("kw_profiles").select("user_id,display_name,avatar_url").in("user_id",ids),
 db.from("kw_feed_photos").select("post_id,public_url,position").in("post_id",pids).order("position"),
 db.from("kw_feed_likes").select("post_id,user_id").in("post_id",pids),
 db.from("kw_feed_comments").select("id,post_id,user_id,body,created_at").in("post_id",pids).order("created_at",{ascending:true})
 ]);
 const pm=new Map((profiles||[]).map(x=>[x.user_id,x])),ph=new Map(),lm=new Map(),cm=new Map();
 for(const x of photos||[]){if(!ph.has(x.post_id))ph.set(x.post_id,[]);ph.get(x.post_id).push(x);}
 for(const x of likes||[]){if(!lm.has(x.post_id))lm.set(x.post_id,[]);lm.get(x.post_id).push(x);}
 for(const x of comments||[]){if(!cm.has(x.post_id))cm.set(x.post_id,[]);cm.get(x.post_id).push(x);}
 box.innerHTML=posts.map(p=>{
 const u=pm.get(p.user_id)||{},nm=u.display_name||"Thành viên",av=u.avatar_url||"";
 const imgs=(ph.get(p.id)||[]).map(x=>'<img loading="lazy" src="'+esc(x.public_url)+'" alt="Ảnh bài đăng">').join("");
 const ls=lm.get(p.id)||[],cs=cm.get(p.id)||[];
 const commentsHtml=cs.map(c=>{const cu=pm.get(c.user_id)||{};return '<div class="kwFeedComment"><strong>'+esc(cu.display_name||"Thành viên")+':</strong> '+esc(c.body)+(c.user_id===me.id?' <button data-del-comment="'+c.id+'" type="button">Xóa</button>':'')+'</div>';}).join("");
 const own=p.user_id===me.id;
 return '<article class="kwFeedPost" data-post="'+p.id+'"><div class="kwFeedHead">'+(av?'<img src="'+esc(av)+'" alt="">':'<div class="avatar avatarDefault">👤</div>')+'<div><strong>'+esc(nm)+'</strong><small>'+when(p.created_at)+'</small></div></div>'+(p.caption?'<div class="kwFeedCaption">'+esc(p.caption)+'</div>':'')+(imgs?'<div class="kwFeedPhotos">'+imgs+'</div>':'')+'<div class="kwFeedActions"><button type="button" data-like="'+p.id+'">'+(ls.some(x=>x.user_id===me.id)?"❤️ Đã thích":"🤍 Thích")+' · '+ls.length+'</button>'+(own?'<button type="button" data-delete-post="'+p.id+'" style="background:#7d3038;color:white">Xóa bài</button>':'')+'</div><div>'+commentsHtml+'</div><form class="kwFeedCommentForm" data-comment="'+p.id+'"><input maxlength="500" placeholder="Viết bình luận..." required><button type="submit">Gửi</button></form></article>';
 }).join("");
}
$("kwFeedPublish")?.addEventListener("click",async()=>{
 if(!me)return say("Đăng nhập để đăng ảnh.");
 const files=[...($("kwFeedPhotos").files||[])],caption=$("kwFeedCaption").value.trim(),btn=$("kwFeedPublish");
 if(!caption&&!files.length)return say("Viết chú thích hoặc chọn ít nhất một ảnh.");
 if(files.length>5)return say("Chọn tối đa 5 ảnh.");
 if(files.some(f=>!f.type.startsWith("image/")||f.size>5*1024*1024))return say("Mỗi tệp phải là ảnh và không vượt quá 5 MB.");
 btn.disabled=true;say("Đang tải ảnh và đăng bài...");
 try{
 const {data:post,error}=await db.from("kw_feed_posts").insert({user_id:me.id,caption}).select("id").single();if(error)throw error;
 for(let i=0;i<files.length;i++){const f=files[i],ext=(f.name.split(".").pop()||"jpg").toLowerCase().replace(/[^a-z0-9]/g,"")||"jpg",path="feed/"+me.id+"/"+post.id+"/"+i+"-"+Date.now()+"."+ext;const {data,error:e}=await db.storage.from(BUCKET).upload(path,f,{upsert:false,contentType:f.type,cacheControl:"3600"});if(e)throw e;const pub=db.storage.from(BUCKET).getPublicUrl(data.path).data.publicUrl;const ins=await db.from("kw_feed_photos").insert({post_id:post.id,user_id:me.id,storage_path:data.path,public_url:pub,position:i});if(ins.error)throw ins.error;}
 $("kwFeedCaption").value="";$("kwFeedPhotos").value="";say("Đăng bài thành công!");await loadFeed();
 }catch(e){console.error(e);say("Chưa đăng được: "+e.message+" Nếu lỗi Storage, hãy chạy SQL/policy Bảng tin.");}
 finally{btn.disabled=false;}
});
$("kwFeedList")?.addEventListener("click",async ev=>{
 const like=ev.target.closest("[data-like]"),del=ev.target.closest("[data-delete-post]"),dc=ev.target.closest("[data-del-comment]");
 try{
 if(like){const post=like.dataset.like;const {data}=await db.from("kw_feed_likes").select("post_id").eq("post_id",post).eq("user_id",me.id).maybeSingle();if(data){const r=await db.from("kw_feed_likes").delete().eq("post_id",post).eq("user_id",me.id);if(r.error)throw r.error;}else{const r=await db.from("kw_feed_likes").insert({post_id:post,user_id:me.id});if(r.error)throw r.error;}await loadFeed();}
 if(del&&confirm("Xóa bài đăng này?")){const r=await db.from("kw_feed_posts").delete().eq("id",del.dataset.deletePost);if(r.error)throw r.error;await loadFeed();}
 if(dc&&confirm("Xóa bình luận này?")){const r=await db.from("kw_feed_comments").delete().eq("id",dc.dataset.delComment);if(r.error)throw r.error;await loadFeed();}
 }catch(e){say("Thao tác chưa thành công: "+e.message);}
});
$("kwFeedList")?.addEventListener("submit",async ev=>{
 const form=ev.target.closest("[data-comment]");if(!form)return;ev.preventDefault();const input=form.querySelector("input"),body=input.value.trim();if(!body)return;
 const {error}=await db.from("kw_feed_comments").insert({post_id:form.dataset.comment,user_id:me.id,body});if(error){say("Không gửi được bình luận: "+error.message);return;}input.value="";await loadFeed();
});
async function boot(){const {data:{session}}=await db.auth.getSession();me=session?.user||null;if(me){await loadProfile();await loadFeed();}else say("Đăng nhập KIỆT WATCH để xem và đăng bài.");db.auth.onAuthStateChange((_e,s)=>{me=s?.user||null;if(me){loadProfile().then(loadFeed);}else{$("kwFeedList").innerHTML='<div class="socialHint">Đăng nhập để xem Bảng tin.</div>';}});}
boot();
})();