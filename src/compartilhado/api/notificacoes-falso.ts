// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver notificacoes.ts)
import type { EstadoAparelho, PreferenciaNotificacao, TipoNotificacao } from '../tipos.ts'
import { atraso, perfilEfetivoFalso, perfilFalso } from './dados-falsos.ts'

// Tudo começa ligado; a escolha fica só na memória (volta ao padrão ao recarregar). Guarda só o que foi desligado.
const desligadas = new Set<TipoNotificacao>()

// Os mesmos avisos, na mesma ordem, que minhas_notificacoes() devolve no banco: o geral e os da sede para
// todos; os do cronômetro, meta, pódio e resposta do requerimento para quem tem meta (membro e rh);
// "novo requerimento" para o rh e quem dirige o RH; "cronômetro para revisar" para quem revisa (rh, quem
// dirige o RH e presidente).
function meusTipos(): TipoNotificacao[] {
  const perfil = perfilFalso()
  if (!perfil) return []
  const dirigeRH = perfilEfetivoFalso() === 'diretor_rh'
  const tipos: TipoNotificacao[] = ['todas', 'sede_aberta', 'sede_fechada', 'sede_vazia']
  if (perfil === 'membro' || perfil === 'rh') {
    tipos.push('cronometro_ligado', 'cronometro_limite', 'lembrete_meta', 'podio', 'requerimento_respondido')
  }
  if (perfil === 'rh' || dirigeRH) tipos.push('requerimento_novo')
  if (perfil === 'rh' || perfil === 'presidente' || dirigeRH) tipos.push('cronometro_revisao')
  return tipos
}

export async function minhasNotificacoes(): Promise<PreferenciaNotificacao[]> {
  await atraso()
  return meusTipos().map((tipo) => ({ tipo, ligada: !desligadas.has(tipo) }))
}

export async function ligarNotificacao(tipo: TipoNotificacao, ligada: boolean): Promise<void> {
  await atraso()
  if (!meusTipos().includes(tipo)) throw new Error('Tipo de notificação inválido')
  if (ligada) desligadas.delete(tipo)
  else desligadas.add(tipo)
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

export async function fecharAvisosDoCronometro(): Promise<void> {}

export async function desativarNesteAparelho(): Promise<void> {}
