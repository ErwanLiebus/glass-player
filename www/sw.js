/* Service worker léger : met seulement l’interface en cache (ouverture hors ligne).
   Il ne touche pas aux fichiers audio/vidéo/photos locaux (blob: ou flux Range).
   Changer CACHE pour forcer une mise à jour. */
const CACHE = 'glass-player-v12';
const CACHE_PREFIX = 'glass-player-';
const SHELL = ['./', './index.html', './manifest.json',
  './icons/icon-192.png', './icons/icon-512.png', './icons/icon-maskable-512.png', './icons/icon.svg'];
const CRITICAL = ['./index.html', './manifest.json'];

self.addEventListener('install', e => {
  e.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // Le shell critique doit réussir avant d'activer cette version.
    await Promise.all(CRITICAL.map(url => cache.add(url)));
    await Promise.allSettled(SHELL.map(url => cache.add(url)));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys
      .filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE)
      .map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin || r.headers.has('range')) return;
  const inShell = r.mode === 'navigate' ||
    SHELL.some(p => new URL(p, self.registration.scope).pathname === u.pathname);
  if (!inShell) return;

  e.respondWith((async () => {
    try {
      const res = await fetch(r); // réseau d'abord : toujours la dernière version en ligne
      if (res.ok) {
        const copy = res.clone();
        e.waitUntil(caches.open(CACHE).then(cache => cache.put(r, copy)).catch(() => {}));
      }
      return res;
    } catch (error) {
      const cached = await caches.match(r, { ignoreSearch: true });
      return cached || caches.match('./index.html');
    }
  })());
});
