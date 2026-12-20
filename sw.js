/* DSOPS service worker: keeps the screens usable offline (the field app queues reports until it is back online).
   Calls to the demo database always go to the network. */
const VERSION = 'dsops-v3';
const SHELL = ['./', 'index.html', 'field.html', 'cc.html', 'facility.html', 'admin.html', 'manifest.webmanifest',
  'assets/app.css?v=2', 'assets/config.js?v=2', 'assets/core.js?v=2', 'assets/field.js?v=2', 'assets/cc.js?v=3', 'assets/map.js?v=2',
  'assets/forecast.js?v=2', 'assets/facility.js?v=2', 'assets/admin.js?v=3', 'assets/img/icon-192.png', 'assets/img/ehealthflex-logo.png',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSION).then(c => Promise.all(SHELL.map(u => c.add(new Request(u, { mode: u.startsWith('http') ? 'cors' : 'same-origin' })).catch(() => {})))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.hostname.endsWith('supabase.co') || u.hostname.includes('tile.openstreetmap.org')) return;
  e.respondWith(caches.open(VERSION).then(async c => {
    const hit = await c.match(e.request, { ignoreSearch: u.origin === location.origin && !u.search.includes('v=') });
    const net = fetch(e.request).then(r => { if (r && (r.ok || r.type === 'opaque')) c.put(e.request, r.clone()); return r; }).catch(() => hit);
    return hit || net;
  }));
});
