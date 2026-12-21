(()=>{"use strict";
const $=id=>document.getElementById(id);
const status=$("kwBackupStatus");
const safeKey=k=>/^kw-(?:prefs|privacy|theme|settings|feature|scene|touch|volume|quality)(?:-|$)/i.test(k);
function setStatus(s){if(status)status.textContent=s;}
function getBackup(){
 const data={format:"KIET-WATCH-LOCAL-PREFS",version:1,createdAt:new Date().toISOString(),origin:location.origin,items:{}};
 for(let i=0;i<localStorage.length;i++){const k=localStorage.key(i);if(k&&safeKey(k)){try{data.items[k]=JSON.parse(localStorage.getItem(k));}catch{data.items[k]=localStorage.getItem(k);}}}
 return data;
}
$("kwBackupExport")?.addEventListener("click",()=>{
 try{const data=getBackup();const blob=new Blob([JSON.stringify(data,null,2)],{type:"application/json"});const url=URL.createObjectURL(blob);const a=document.createElement("a");a.href=url;a.download="kiet-watch-settings-backup-"+new Date().toISOString().slice(0,10)+".json";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);setStatus("Đã xuất "+Object.keys(data.items).length+" mục cài đặt trên thiết bị. Bản này KHÔNG chứa tài khoản, mật khẩu, token, tin nhắn hay video.");
 }catch(e){setStatus("Không tạo được bản sao lưu: "+e.message);}
});
$("kwBackupImport")?.addEventListener("change",async ev=>{
 const f=ev.target.files?.[0];if(!f)return;
 try{if(f.size>1024*1024)throw new Error("Tệp sao lưu vượt quá 1 MB.");const data=JSON.parse(await f.text());if(data?.format!=="KIET-WATCH-LOCAL-PREFS"||!data.items||typeof data.items!=="object"||Array.isArray(data.items))throw new Error("Đây không phải tệp sao lưu cài đặt KIỆT WATCH hợp lệ.");const entries=Object.entries(data.items).filter(([k])=>safeKey(k));if(!entries.length)throw new Error("Không tìm thấy cài đặt tương thích.");if(!confirm("Khôi phục "+entries.length+" mục cài đặt trên thiết bị này? Cài đặt hiện tại cùng khóa sẽ bị ghi đè."))return;for(const [k,v] of entries)localStorage.setItem(k,typeof v==="string"?v:JSON.stringify(v));setStatus("Đã khôi phục "+entries.length+" mục cài đặt. Tải lại trang để áp dụng.");}catch(e){setStatus("Không khôi phục được: "+e.message);}finally{ev.target.value="";}
});
$("kwBackupClear")?.addEventListener("click",()=>{if(!confirm("Xóa các cài đặt KIỆT WATCH được phép sao lưu trên thiết bị này? Không xóa tài khoản hay dữ liệu Supabase."))return;let n=0;for(let i=localStorage.length-1;i>=0;i--){const k=localStorage.key(i);if(k&&safeKey(k)){localStorage.removeItem(k);n++;}}setStatus("Đã xóa "+n+" mục cài đặt cục bộ. Tải lại trang nếu muốn áp dụng mặc định.");});
})();