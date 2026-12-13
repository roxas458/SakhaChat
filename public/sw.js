self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
// Network only: do not cache authenticated requests or private chat contents.
self.addEventListener('fetch', event => {
  if (event.request.mode !== 'navigate') return;
  event.respondWith(fetch(event.request).catch(() => new Response('SakhaChat: нет подключения к интернету. Проверьте сеть и обновите страницу.', {status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}})));
});
