// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver presenca.ts)
import type { PresencaSede, SituacaoSede } from '../tipos.ts'
import { aberturasSede, atraso, desmarcarQuemFicouDeOntem, membroLogado, membros, presencas } from './dados-falsos.ts'

const nomeDe = (id: string | null) => (id ? (membros.find((m) => m.id === id)?.nome ?? null) : null)
const aberturaAtual = () => aberturasSede.find((a) => a.fechadaEm === null)

function minhaPresenca(membroId: string) {
  desmarcarQuemFicouDeOntem()
  return presencas.find((p) => p.membroId === membroId && p.saida === null)
}

// Não registra horas: só informa quem está na sede agora.
export async function quemEstaNaSede(): Promise<PresencaSede[]> {
  await atraso()
  desmarcarQuemFicouDeOntem()
  return presencas
    .filter((p) => p.saida === null)
    .map((p) => ({
      membroId: p.membroId,
      nome: membros.find((m) => m.id === p.membroId)?.nome ?? '',
      setor: membros.find((m) => m.id === p.membroId)?.setor ?? '',
      desde: p.entrada,
    }))
    .sort((a, b) => a.nome.localeCompare(b.nome))
}

export async function estouNaSede(): Promise<boolean> {
  await atraso()
  return minhaPresenca(membroLogado().id) !== undefined
}

export async function marcarNaSede(): Promise<void> {
  await atraso()
  const membroId = membroLogado().id
  if (!aberturaAtual()) throw new Error('A sede está fechada')
  if (minhaPresenca(membroId)) throw new Error('Você já está marcado como na sede')
  presencas.push({ membroId, entrada: new Date().toISOString(), saida: null })
}

export async function desmarcarNaSede(): Promise<boolean> {
  await atraso()
  const presenca = minhaPresenca(membroLogado().id)
  if (!presenca) throw new Error('Você não está marcado como na sede')
  presenca.saida = new Date().toISOString()
  return !presencas.some((p) => p.saida === null)
}

export async function situacaoDaSede(): Promise<SituacaoSede> {
  await atraso()
  desmarcarQuemFicouDeOntem()
  const a = aberturaAtual() ?? aberturasSede.at(-1)
  return {
    aberta: !!a && a.fechadaEm === null,
    abertaPor: nomeDe(a?.abertaPor ?? null),
    abertaEm: a?.abertaEm ?? null,
    fechadaPor: nomeDe(a?.fechadaPor ?? null),
    fechadaEm: a?.fechadaEm ?? null,
  }
}

export async function abrirSede(): Promise<void> {
  await atraso()
  desmarcarQuemFicouDeOntem()
  const atual = aberturaAtual()
  if (atual) {
    const hora = new Date(atual.abertaEm).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })
    throw new Error(`A sede já está aberta (por ${nomeDe(atual.abertaPor)} às ${hora})`)
  }
  const membroId = membroLogado().id
  const agora = new Date().toISOString()
  aberturasSede.push({ abertaPor: membroId, abertaEm: agora, fechadaPor: null, fechadaEm: null })
  if (!minhaPresenca(membroId)) presencas.push({ membroId, entrada: agora, saida: null })
}

export async function fecharSede(): Promise<void> {
  await atraso()
  desmarcarQuemFicouDeOntem()
  const atual = aberturaAtual()
  if (!atual) throw new Error('A sede já está fechada')
  const agora = new Date().toISOString()
  atual.fechadaPor = membroLogado().id
  atual.fechadaEm = agora
  for (const p of presencas) if (p.saida === null) p.saida = agora
}
