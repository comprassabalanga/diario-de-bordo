/* Service worker: guarda o app no celular para abrir sem sinal.
   Os dados (jornadas) NÃO passam por aqui: vão direto ao Supabase, e a fila de envio fica no próprio app. */
const VERSAO = 'bordo-v3';
const ARQUIVOS = [
  './', './index.html', './supabase-config.js', './manifest.webmanifest',
  './icon-192.png', './icon-512.png', './apple-touch-icon.png'
,  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSAO).then(c => c.addAll(ARQUIVOS)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys().then(ks => Promise.all(ks.filter(k => k !== VERSAO).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  const fonte = ['fonts.googleapis.com','fonts.gstatic.com','cdn.jsdelivr.net'].includes(url.hostname);
  if (url.origin !== location.origin && !fonte) return; // Supabase e demais APIs vão direto à rede

  // Páginas: tenta a rede primeiro (pega versão nova), cai para o cache sem sinal.
  if (req.mode === 'navigate') {
    e.respondWith(
      fetch(req).then(r => { caches.open(VERSAO).then(c => c.put('./index.html', r.clone())); return r; })
        .catch(() => caches.match('./index.html'))
    );
    return;
  }
  // Demais arquivos: cache primeiro, atualiza em segundo plano.
  e.respondWith(
    caches.match(req).then(hit => {
      const rede = fetch(req).then(r => {
        if (r && (r.ok || r.type === 'opaque')) caches.open(VERSAO).then(c => c.put(req, r.clone()));
        return r;
      }).catch(() => hit);
      return hit || rede;
    })
  );
});
