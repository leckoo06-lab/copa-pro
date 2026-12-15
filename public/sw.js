const CACHE_VERSION = 'copa-pro-v3-10';
const CORE = [
  './', './index.html', './manifest.webmanifest', './icon-512.png', './apple-touch-icon.png', './og.png',
  './copa-pro-online-ui.js', './copa-pro-turnstile.js', './copa-pro-resources.js', './copa-pro-resources.css', './copa-pro-friendly.js', './copa-pro-friendly.css', './copa-pro-audio.js', './copa-pro-audio.css', './copa-pro-journey.js', './copa-pro-journey.css', './copa-pro-coach.css', './professor-bola-v1.png', './copa-pro-npc-league.js', './copa-pro-npc-league.css',
  './bloco-3-central.html', './bloco-2-clube.html', './bloco-2-estudio.html', './bloco-4-album.html',
  './bloco-5-ranking.html', './bloco-6-elenco.html', './bloco-7-partida.html', './bloco-8-taticas.html',
  './bloco-10-evolucao.html', './bloco-11-estadio.html', './bloco-12-social.html'
];
const BUILD_ASSETS = [/*__BUILD_ASSETS__*/];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE_VERSION).then((cache) => cache.addAll([...CORE, ...BUILD_ASSETS])).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((key) => key.startsWith('copa-pro-') && key !== CACHE_VERSION).map((key) => caches.delete(key)))).then(() => self.clients.claim()));
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;
  if (request.mode === 'navigate') {
    event.respondWith(fetch(request).then((response) => {
      const copy = response.clone();
      caches.open(CACHE_VERSION).then((cache) => cache.put(request, copy));
      return response;
    }).catch(async () => (await caches.match(request)) || (await caches.match('./index.html'))));
    return;
  }
  if (['script', 'style', 'image', 'font', 'manifest'].includes(request.destination)) {
    event.respondWith(caches.match(request).then((cached) => {
      const fresh = fetch(request).then((response) => {
        if (response.ok) caches.open(CACHE_VERSION).then((cache) => cache.put(request, response.clone()));
        return response;
      }).catch(() => cached);
      return cached || fresh;
    }));
  }
});
