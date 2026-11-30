// Service worker mínimo: existe para o navegador oferecer "Instalar app" e para receber as notificações.
// Não guarda nada em cache; funcionar sem internet fica para a Fase 2.
self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (evento) => evento.waitUntil(self.clients.claim()))

// Só repassa a abertura de páginas para a rede, sem cache.
self.addEventListener('fetch', (evento) => {
  if (evento.request.mode === 'navigate') evento.respondWith(fetch(evento.request))
})

// Notificação enviada pelo servidor: { titulo, corpo, url }.
self.addEventListener('push', (evento) => {
  let dados = {}
  try {
    dados = evento.data ? evento.data.json() : {}
  } catch {
    // Mensagem fora do formato: mostra o padrão abaixo.
  }
  // null, número, texto ou lista também viram o padrão (em vez de quebrar).
  if (!dados || typeof dados !== 'object' || Array.isArray(dados)) dados = {}
  evento.waitUntil(
    self.registration.showNotification(dados.titulo || 'AstroClock', {
      body: dados.corpo || '',
      icon: '/icone-192.png',
      badge: '/icone-192.png',
      data: { url: dados.url || '/' },
    }),
  )
})

// Tocar na notificação: usa uma janela do app já aberta (indo para a página do aviso) ou abre uma nova.
self.addEventListener('notificationclick', (evento) => {
  evento.notification.close()
  const url = new URL(evento.notification.data?.url || '/', self.location.origin).href
  evento.waitUntil(
    // Só janelas controladas por este service worker (as do app): só elas aceitam navigate().
    self.clients.matchAll({ type: 'window' }).then(async (janelas) => {
      const janela = janelas[0]
      if (!janela) return self.clients.openWindow(url)
      try {
        await janela.focus()
      } catch {
        // Sem permissão para focar: segue para a navegação.
      }
      try {
        const navegou = await janela.navigate(url)
        if (navegou) return navegou
      } catch {
        // A janela não aceitou navegar: abre uma nova abaixo.
      }
      return self.clients.openWindow(url)
    }),
  )
})
