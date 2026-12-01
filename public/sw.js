// Service worker mínimo: existe para o navegador oferecer "Instalar app" e para receber as notificações.
// Não guarda nada em cache; funcionar sem internet fica para a Fase 2.
self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (evento) => evento.waitUntil(self.clients.claim()))

// Só repassa a abertura de páginas para a rede, sem cache.
self.addEventListener('fetch', (evento) => {
  if (evento.request.mode === 'navigate') evento.respondWith(fetch(evento.request))
})

// Notificação enviada pelo servidor: { titulo, corpo, url, tipo }.
// Agrupamento (tag) e botões (actions) dependem do tipo do aviso.
const TAGS = { cronometro_ligado: 'cronometro', sede_vazia: 'sede-vazia' }
const BOTOES = {
  sede_vazia: [
    { action: 'fechar-sede', title: 'Fechei' },
    { action: 'continua', title: 'Continua aberta' },
  ],
  cronometro_ligado: [{ action: 'parar-cronometro', title: 'Parar' }],
}
// Botões que levam o app a fazer algo (vão em ?acao=). "continua" só fecha a notificação.
const ACOES_DO_APP = ['fechar-sede', 'parar-cronometro']

self.addEventListener('push', (evento) => {
  let dados = {}
  try {
    dados = evento.data ? evento.data.json() : {}
  } catch {
    // Mensagem fora do formato: mostra o padrão abaixo.
  }
  // null, número, texto ou lista também viram o padrão (em vez de quebrar).
  if (!dados || typeof dados !== 'object' || Array.isArray(dados)) dados = {}
  const tipo = typeof dados.tipo === 'string' ? dados.tipo : ''
  const opcoes = {
    body: dados.corpo || '',
    icon: '/icone-192.png',
    badge: '/icone-192.png',
    data: { url: dados.url || '/' },
  }
  // Object.hasOwn: um tipo como "constructor" não pode cair em propriedades herdadas.
  if (Object.hasOwn(TAGS, tipo)) {
    opcoes.tag = TAGS[tipo]
    opcoes.renotify = true // com tag, avisa de novo mesmo substituindo a anterior
  }
  if (Object.hasOwn(BOTOES, tipo)) opcoes.actions = BOTOES[tipo]
  evento.waitUntil(self.registration.showNotification(dados.titulo || 'AstroClock', opcoes))
})

// Tocar na notificação (ou num botão): usa uma janela do app já aberta (indo para a página do aviso) ou abre uma nova.
self.addEventListener('notificationclick', (evento) => {
  evento.notification.close()
  // "Continua aberta": só fecha a notificação.
  if (evento.action === 'continua') return
  const alvo = new URL(evento.notification.data?.url || '/', self.location.origin)
  // Botão de ação: acrescenta ?acao=... (a API de URL usa & se já houver ?, e troca um acao existente).
  if (ACOES_DO_APP.includes(evento.action)) alvo.searchParams.set('acao', evento.action)
  const url = alvo.href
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
