// BOINK! offline: het spel werkt ook zonder internet nadat je het één keer hebt geopend.
const CACHE='boink-v22-8-web';
const FILES=['./','./index.html','./manifest.webmanifest','./icon-192.png','./icon-512.png','./icon-maskable-512.png','./apple-touch-icon.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(FILES)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const r=e.request;if(r.method!=='GET')return;

  // De pagina zelf halen we het liefst vers van het net. Deden we dat niet,
  // dan kreeg je na een update eerst nog de oude versie te zien en moest je
  // twee keer herladen. Lukt het ophalen niet, dan pakken we alsnog wat er
  // in de opslag staat, zodat het spel offline gewoon blijft werken.
  if(r.mode==='navigate'||r.destination==='document'){
    e.respondWith(
      fetch(r).then(res=>{
        if(res&&res.ok){const cp=res.clone();caches.open(CACHE).then(c=>c.put(r,cp))}
        return res;
      }).catch(()=>caches.match(r).then(h=>h||caches.match('./index.html')))
    );
    return;
  }

  // Al het andere (plaatjes, het manifest) komt wel uit de opslag als het
  // er staat; dat verandert bijna nooit en zo opent het spel razendsnel.
  e.respondWith(caches.match(r).then(hit=>{
    const net=fetch(r).then(res=>{if(res&&(res.ok||res.type==='opaque')){const cp=res.clone();caches.open(CACHE).then(c=>c.put(r,cp))}return res}).catch(()=>hit);
    return hit||net;
  }));
});
