const CACHE_NAME="kiet-watch-shell-v28";
const APP_SHELL=["./","./index.html","./manifest.json","./icons/icon-192.svg","./icons/icon-512.svg"];

self.addEventListener("install",event=>{
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then(cache=>cache.addAll(APP_SHELL))
      .then(()=>self.skipWaiting())
  );
});

self.addEventListener("activate",event=>{
  event.waitUntil(
    caches.keys()
      .then(keys=>Promise.all(
        keys.filter(key=>key.startsWith("kiet-watch-shell-")&&key!==CACHE_NAME)
          .map(key=>caches.delete(key))
      ))
      .then(()=>self.clients.claim())
  );
});

self.addEventListener("message",event=>{
  if(event.data?.type==="SKIP_WAITING")self.skipWaiting();
});


self.addEventListener("push",event=>{
  let payload={title:"KIỆT WATCH",body:"Bạn có thông báo mới.",url:"./"};
  try{if(event.data)payload={...payload,...event.data.json()};}catch(_){}
  event.waitUntil(self.registration.showNotification(payload.title||"KIỆT WATCH",{
    body:payload.body||"Bạn có thông báo mới.",
    icon:"./icons/icon-192.svg",
    badge:"./icons/icon-192.svg",
    data:{url:payload.url||"./"},
    tag:payload.tag||"kiet-watch-room",
    renotify:true
  }));
});

self.addEventListener("notificationclick",event=>{
  event.notification.close();
  const target=new URL(event.notification.data?.url||"./",self.location.origin).href;
  event.waitUntil((async()=>{
    const windows=await self.clients.matchAll({type:"window",includeUncontrolled:true});
    for(const client of windows){
      if("focus" in client){await client.focus();if("navigate" in client)await client.navigate(target);return;}
    }
    if(self.clients.openWindow)await self.clients.openWindow(target);
  })());
});

self.addEventListener("fetch",event=>{
  const request=event.request;
  if(request.method!=="GET")return;
  const url=new URL(request.url);
  if(url.origin!==self.location.origin)return;

  const isNavigation=request.mode==="navigate";
  const isCode=request.destination==="script"||request.destination==="style"||
    /\.(?:js|css)$/i.test(url.pathname);

  // Luôn ưu tiên bản mới từ máy chủ cho trang, JavaScript và CSS.
  // Chỉ dùng bản cache khi thiết bị mất mạng.
  if(isNavigation||isCode){
    event.respondWith((async()=>{
      try{
        const response=await fetch(request,{cache:"no-cache"});
        if(response.ok){
          const cache=await caches.open(CACHE_NAME);
          await cache.put(request,response.clone());
        }
        return response;
      }catch(error){
        const cached=await caches.match(request);
        if(cached)return cached;
        if(isNavigation){
          const shell=await caches.match("./index.html");
          if(shell)return shell;
        }
        return new Response(
          isNavigation?"KIỆT WATCH đang ngoại tuyến. Hãy kết nối mạng rồi tải lại.":"Tài nguyên tạm thời không khả dụng khi ngoại tuyến.",
          {status:503,headers:{"Content-Type":"text/plain; charset=utf-8"}}
        );
      }
    })());
    return;
  }

  // Tài nguyên tĩnh khác: hiển thị cache ngay, đồng thời cập nhật cache nền.
  event.respondWith((async()=>{
    const cached=await caches.match(request);
    const network=fetch(request).then(async response=>{
      if(response.ok){
        const cache=await caches.open(CACHE_NAME);
        await cache.put(request,response.clone());
      }
      return response;
    }).catch(()=>null);
    return cached||await network||new Response("",{status:504});
  })());
});
