// Guarda o app no celular para abrir mesmo sem sinal.
// Rede primeiro (pega versão nova); se a rede falhar ou demorar mais de 4 s, usa a cópia guardada.
const CACHE = 'pat-app-v3';
const ARQUIVOS = ['./', 'index.html', 'vendor/supabase.js'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(ARQUIVOS)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== self.location.origin) return;
  const guardada = () => caches.match(e.request, { ignoreSearch: true }).then(r => r || caches.match('index.html'));
  const rede = fetch(e.request).then(r => {
    if (r.ok) { const copia = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copia)); }
    return r;
  });
  e.respondWith(new Promise(ok => {
    let feito = false;
    const fim = r => { if (!feito && r) { feito = true; ok(r); } };
    const t = setTimeout(() => guardada().then(r => { if (r) fim(r); }), 4000);
    rede.then(r => { clearTimeout(t); fim(r); })
        .catch(() => { clearTimeout(t); guardada().then(r => fim(r || Response.error())); });
  }));
});
