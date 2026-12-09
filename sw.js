/* Service worker: guarda o app no celular para abrir sem sinal.
   Os dados (jornadas) NÃO passam por aqui: vão direto ao Supabase, e a fila de envio fica no próprio app. */
const VERSAO = 'bordo-v4';
const LOCAIS = ['./', './index.html', './supabase-config.js', './manifest.webmanifest', './icon.svg'];
const EXTERNOS = ['https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js'];

self.addEventListener('install', e => {
  e.waitUntil((async () => {
    const c = await caches.open(VERSAO);
    await Promise.all(LOCAIS.map(u => c.add(u).catch(() => {})));
    await Promise.all(EXTERNOS.map(u => fetch(u, { mode: 'no-cors' }).then(r => c.put(u, r)).catch(() => {})));
    await self.skipWaiting();
  })());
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
  const fonte = ['fonts.googleapis.com', 'fonts.gstatic.com', 'cdn.jsdelivr.net'].includes(url.hostname);
  if (url.origin !== location.origin && !fonte) return; // Supabase e demais APIs vão direto à rede

  // Páginas: rede primeiro (pega versão nova); sem sinal ou sinal ruim (4 s), usa o app guardado.
  if (req.mode === 'navigate') {
    e.respondWith(
      Promise.race([
        fetch(req).then(r => { const cp = r.clone(); caches.open(VERSAO).then(c => c.put('./index.html', cp)); return r; }),
        new Promise((_, rej) => setTimeout(() => rej(new Error('lento')), 4000))
      ]).catch(() => caches.match('./index.html').then(r => r || caches.match('./')))
    );
    return;
  }
  // Demais arquivos: guardado primeiro, atualiza em segundo plano.
  e.respondWith(
    caches.match(req).then(hit => {
      const rede = fetch(req).then(r => {
        if (r && (r.ok || r.type === 'opaque')) { const cp = r.clone(); caches.open(VERSAO).then(c => c.put(req, cp)); }
        return r;
      }).catch(() => hit);
      return hit || rede;
    })
  );
});
