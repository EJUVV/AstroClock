// Notificações: a escolha dos avisos vale para a pessoa (no banco); a ativação vale para o aparelho
// (a inscrição do navegador, guardada em aparelhos_notificacao).
import type { EstadoAparelho, PreferenciaNotificacao, TipoNotificacao } from '../tipos.ts'
import { supabase } from '../supabase.ts'
import { ehIOS, jaInstalado } from '../aparelho.ts'
import { loginFalso } from './auth.ts'
import { erroDoBanco } from './banco.ts'
import * as falso from './notificacoes-falso.ts'

const CHAVE_PUBLICA = import.meta.env.VITE_VAPID_PUBLICA ?? ''
const ERRO_ATIVAR = 'Não foi possível ativar as notificações neste aparelho. Tente de novo.'

export async function minhasNotificacoes(): Promise<PreferenciaNotificacao[]> {
  if (loginFalso) return falso.minhasNotificacoes()
  const { data, error } = await supabase.rpc('minhas_notificacoes')
  if (error) throw erroDoBanco(error)
  return data.map((l) => ({ tipo: l.tipo as TipoNotificacao, ligada: l.ligada }))
}

export async function ligarNotificacao(tipo: TipoNotificacao, ligada: boolean): Promise<void> {
  if (loginFalso) return falso.ligarNotificacao(tipo, ligada)
  const { error } = await supabase.rpc('ligar_notificacao', { p_tipo: tipo, p_ligada: ligada })
  if (error) throw erroDoBanco(error)
}

export async function estadoNesteAparelho(): Promise<EstadoAparelho> {
  if (loginFalso) return falso.estadoNesteAparelho()
  // O service worker só é registrado no site publicado (ver registrarServiceWorker).
  if (!import.meta.env.PROD) return 'sem-suporte'
  // No iPhone, as notificações só existem no app instalado pela Tela de Início.
  if (ehIOS() && !jaInstalado()) return 'precisa-instalar'
  if (!('serviceWorker' in navigator) || !('PushManager' in window) || !('Notification' in window)) return 'sem-suporte'
  if (!CHAVE_PUBLICA) {
    console.warn('Notificações: VITE_VAPID_PUBLICA está vazia; sem ela o aparelho não pode ser ativado.')
    return 'sem-suporte'
  }
  if (Notification.permission === 'denied') return 'bloqueado'
  const registro = await navigator.serviceWorker.getRegistration()
  const inscricao = await registro?.pushManager.getSubscription()
  return inscricao ? 'ativado' : 'desativado'
}

// Pede a permissão do navegador, inscreve este aparelho e o registra para quem está logado.
export async function ativarNesteAparelho(): Promise<void> {
  if (loginFalso) return falso.ativarNesteAparelho()
  const permissao = await Notification.requestPermission()
  if (permissao === 'denied') throw new Error('Notificações bloqueadas no navegador: libere nas configurações do site.')
  if (permissao !== 'granted') throw new Error('Permita as notificações para ativar neste aparelho.')

  let inscricao: PushSubscription
  let novaInscricao = false
  try {
    await navigator.serviceWorker.register('/sw.js')
    const registro = await navigator.serviceWorker.ready
    const existente = await registro.pushManager.getSubscription()
    novaInscricao = !existente
    inscricao = existente ?? (await registro.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: chaveParaBytes(CHAVE_PUBLICA),
    }))
  } catch {
    throw new Error(ERRO_ATIVAR)
  }

  try {
    await registrarInscricao(inscricao)
  } catch (erro) {
    // Sem o registro no banco nada chegaria: desfaz para o aparelho não parecer ativado.
    if (novaInscricao) await inscricao.unsubscribe().catch(() => false)
    throw erro
  }
}

// Chamada ao entrar no painel, quando o aparelho já está ativado: registra de novo a inscrição para quem
// está logado agora. Se outra pessoa usou este navegador e a sessão dela acabou sem sair(), os avisos dela
// param de chegar aqui. Erros são ignorados (o aparelho continua aparecendo como ativado).
export async function confirmarNesteAparelho(): Promise<void> {
  if (loginFalso) return falso.confirmarNesteAparelho()
  try {
    const registro = await navigator.serviceWorker.getRegistration()
    const inscricao = await registro?.pushManager.getSubscription()
    if (inscricao) await registrarInscricao(inscricao)
  } catch {
    // Tenta de novo na próxima vez que o site abrir.
  }
}

// O cronômetro parou: fecha neste aparelho os avisos dele que ainda estão na tela (tag 'cronometro', ver
// public/sw.js). Erros são ignorados.
export async function fecharAvisosDoCronometro(): Promise<void> {
  if (loginFalso) return falso.fecharAvisosDoCronometro()
  try {
    if (!('serviceWorker' in navigator)) return
    const registro = await navigator.serviceWorker.getRegistration()
    const avisos = await registro?.getNotifications({ tag: 'cronometro' })
    avisos?.forEach((aviso) => aviso.close())
  } catch {
    // Sem permissão ou sem suporte: os avisos ficam até a pessoa dispensar.
  }
}

async function registrarInscricao(inscricao: PushSubscription): Promise<void> {
  const { endpoint, keys } = inscricao.toJSON()
  if (!endpoint || !keys?.p256dh || !keys.auth) throw new Error(ERRO_ATIVAR)
  const { error } = await supabase.rpc('registrar_aparelho', { p_endpoint: endpoint, p_p256dh: keys.p256dh, p_auth: keys.auth })
  if (error) throw erroDoBanco(error)
}

// Usada ao sair da conta: este aparelho para de receber os avisos de quem saiu. Erros são ignorados.
export async function desativarNesteAparelho(): Promise<void> {
  if (loginFalso) return falso.desativarNesteAparelho()
  try {
    if (!('serviceWorker' in navigator)) return
    const registro = await navigator.serviceWorker.getRegistration()
    const inscricao = await registro?.pushManager?.getSubscription()
    if (!inscricao) return
    await supabase.rpc('remover_aparelho', { p_endpoint: inscricao.endpoint })
    await inscricao.unsubscribe()
  } catch {
    // Sair da conta nunca falha por causa disso.
  }
}

// A chave pública VAPID vem em base64url; o navegador quer os bytes.
function chaveParaBytes(base64url: string): Uint8Array<ArrayBuffer> {
  const base64 = base64url.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (base64url.length % 4)) % 4)
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0))
}
