// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver notificacoes.ts)
import type { EstadoAparelho, PreferenciaNotificacao, TipoNotificacao } from '../tipos.ts'
import { atraso } from './dados-falsos.ts'

// Tudo começa ligado; a escolha fica só na memória (volta ao padrão ao recarregar).
const preferencias: PreferenciaNotificacao[] = [
  { tipo: 'todas', ligada: true },
  { tipo: 'sede_aberta', ligada: true },
  { tipo: 'sede_fechada', ligada: true },
]

export async function minhasNotificacoes(): Promise<PreferenciaNotificacao[]> {
  await atraso()
  return preferencias.map((p) => ({ ...p }))
}

export async function ligarNotificacao(tipo: TipoNotificacao, ligada: boolean): Promise<void> {
  await atraso()
  const preferencia = preferencias.find((p) => p.tipo === tipo)
  if (!preferencia) throw new Error('Tipo de notificação inválido')
  preferencia.ligada = ligada
}

// Na demonstração o aparelho nunca é inscrito.
export async function estadoNesteAparelho(): Promise<EstadoAparelho> {
  await atraso()
  return 'desativado'
}

export async function ativarNesteAparelho(): Promise<void> {
  await atraso()
  throw new Error('Na demonstração as notificações não são ativadas.')
}

export async function confirmarNesteAparelho(): Promise<void> {}

export async function desativarNesteAparelho(): Promise<void> {}
