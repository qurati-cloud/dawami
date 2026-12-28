// opens without internet: the app's own files are kept on the phone, and refreshed when there is a connection
const C='dawami-v4',F=['./','index.html','team.html','admin.html','style.css?v=4','base.js?v=4','app.js?v=4','team.js?v=4','texts.js?v=4','manifest-team.webmanifest','icon-team-192.png','manifest.webmanifest','icon-192.png','icon-512.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(F)));self.skipWaiting()});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==C&&x.startsWith('dawami-')).map(x=>caches.delete(x)))));self.clients.claim()});
self.addEventListener('fetch',e=>{const q=e.request,u=new URL(q.url);if(q.method!=='GET')return;const own=u.origin===location.origin,font=/^https:\/\/fonts\.(googleapis|gstatic)\.com$/.test(u.origin);if(!own&&!font)return;
 const keep=r=>{if(r&&(r.ok||r.type==='opaque')){const c=r.clone();caches.open(C).then(x=>x.put(q,c))}return r};
 if(font){e.respondWith(caches.match(q).then(h=>h||fetch(q).then(keep)));return}
 e.respondWith(new Promise(ok=>{const old=()=>caches.match(q,{ignoreSearch:q.mode==='navigate'}).then(h=>h||(q.mode==='navigate'?caches.match(/\/(team|admin)(\.html)?$/.test(u.pathname)?'team.html':'index.html'):null));const t=setTimeout(()=>old().then(h=>h&&ok(h)),3000);
  fetch(q).then(r=>{clearTimeout(t);ok(keep(r))}).catch(()=>{clearTimeout(t);old().then(h=>ok(h||Response.error()))})}))});
