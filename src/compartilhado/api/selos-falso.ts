// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver selos.ts)
// Horas inventadas, uma por membro (a Ana está perto do selo de 100 horas), para ver todos os selos.
import { LIMITES_DOS_SELOS, type SeloDoMembro } from '../selos.ts'
import { atraso, membros } from './dados-falsos.ts'

const HORAS = [92.5, 38, 415, 160, 52, 0, 230, 12]

export async function selosDosMembros(): Promise<Record<string, SeloDoMembro>> {
  await atraso()
  const selos: Record<string, SeloDoMembro> = {}
  membros.forEach((m, i) => {
    if (!m.ativo) return
    const horasTotal = HORAS[i % HORAS.length]
    const limite = [...LIMITES_DOS_SELOS].reverse().find((l) => horasTotal >= l)
    selos[m.id] = { horasTotal, selo: limite ?? 0 }
  })
  return selos
}
