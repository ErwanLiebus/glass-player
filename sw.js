/* Service worker léger : met seulement l’interface en cache (ouverture hors ligne).
   Il ne touche à rien d’autre : les fichiers audio/vidéo/photos locaux sont des URL blob:
   ou des flux Range, qui ne passent jamais par ici. Changer CACHE pour forcer une mise à jour. */
const CACHE = 'glass-player-v1';
const SHELL = ['./', './index.html', './manifest.json',
  './icons/icon-192.png', './icons/icon-512.png', './icons/icon-maskable-512.png', './icons/icon.svg'];

self.addEventListener('install', e => {
  e.waitUntil(
    caches.open(CACHE)
      .then(c => Promise.allSettled(SHELL.map(u => c.add(u))))   /* un fichier manquant n’empêche pas l’installation */
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin || r.headers.has('range')) return;   /* on laisse passer tout le reste */
  const inShell = r.mode === 'navigate' || SHELL.some(p => new URL(p, self.registration.scope).pathname === u.pathname);
  if (!inShell) return;
  e.respondWith(
    fetch(r)                                                     /* réseau d’abord : toujours la dernière version en ligne */
      .then(res => { if (res.ok) { const copy = res.clone(); caches.open(CACHE).then(c => c.put(r, copy)); } return res; })
      .catch(() => caches.match(r, { ignoreSearch: true }).then(m => m || caches.match('./index.html')))
  );
});
