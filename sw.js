/* Yusr HR service worker — app shell cache with a clean update path. */
var CACHE = 'yusr-hr-v1';
var SHELL = [
  './cloud.html',
  './manifest.json',
  './icon-192.png',
  './icon-512.png',
  './icon-maskable-512.png',
  './apple-touch-icon-180.png'
];

self.addEventListener('install', function (event) {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE).then(function (cache) {
      return Promise.all(SHELL.map(function (url) {
        return cache.add(new Request(url, { cache: 'reload' })).catch(function () {});
      }));
    })
  );
});

self.addEventListener('activate', function (event) {
  event.waitUntil((async function () {
    try {
      var keys = await caches.keys();
      await Promise.all(keys.map(function (k) {
        return k === CACHE ? null : caches.delete(k);
      }));
    } catch (e) {}
    try { await self.clients.claim(); } catch (e) {}
  })());
});

self.addEventListener('fetch', function (event) {
  var req = event.request;
  if (req.method !== 'GET') return;

  var url;
  try { url = new URL(req.url); } catch (e) { return; }
  // Never touch another origin: the database and login traffic must always be live.
  if (url.origin !== self.location.origin) return;

  if (req.mode === 'navigate') {
    event.respondWith((async function () {
      try {
        var fresh = await fetch(req, { cache: 'no-store' });
        try {
          var c = await caches.open(CACHE);
          await c.put(req, fresh.clone());
        } catch (e) {}
        return fresh;
      } catch (e) {
        var cache = await caches.open(CACHE);
        var hit = await cache.match(req, { ignoreSearch: true });
        if (hit) return hit;
        var shell = await cache.match('./cloud.html');
        if (shell) return shell;
        return new Response('', { status: 503, statusText: 'offline' });
      }
    })());
    return;
  }

  event.respondWith((async function () {
    var cache = await caches.open(CACHE);
    var hit = await cache.match(req, { ignoreSearch: true });
    if (hit) return hit;
    try {
      var res = await fetch(req);
      if (res && res.ok && res.type === 'basic') {
        try { await cache.put(req, res.clone()); } catch (e) {}
      }
      return res;
    } catch (e) {
      return new Response('', { status: 503, statusText: 'offline' });
    }
  })());
});
