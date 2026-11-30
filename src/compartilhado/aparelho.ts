// Perguntas sobre o aparelho em que o site está aberto (usadas para instalar o app e para as notificações).

// Aberto como app instalado (Tela de Início), não numa aba do navegador.
export function jaInstalado(): boolean {
  const iosStandalone = (navigator as Navigator & { standalone?: boolean }).standalone === true
  return window.matchMedia('(display-mode: standalone)').matches || iosStandalone
}

// iPhone e iPad não têm o evento de instalar: a instalação é pelo menu Compartilhar do Safari.
export function ehIOS(): boolean {
  return /iphone|ipad|ipod/i.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
}
