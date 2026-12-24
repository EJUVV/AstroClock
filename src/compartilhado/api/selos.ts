// Selos de horas (regras-de-negocio.md, seção 12; função do banco selos_dos_membros). Todo membro
// ativo vê os selos de todos; as horas totais só vêm da própria pessoa ou para quem já vê os registros
// dela (RH, presidência e quem dirige o setor). Os títulos ficam em selos.ts, na tela.
import { supabase } from '../supabase.ts'
import { loginFalso } from './auth.ts'
import { erroDoBanco } from './banco.ts'
import * as falso from './selos-falso.ts'
import { LIMITES_DOS_SELOS, type SeloDoMembro } from '../selos.ts'

// Selo de cada membro ativo, por id. Uma busca só, para a tela inteira.
export async function selosDosMembros(): Promise<Record<string, SeloDoMembro>> {
  if (loginFalso) return falso.selosDosMembros()
  const { data, error } = await supabase.rpc('selos_dos_membros')
  if (error) throw erroDoBanco(error)
  const selos: Record<string, SeloDoMembro> = {}
  for (const l of data) {
    const limite = LIMITES_DOS_SELOS.find((x) => x === l.selo)
    selos[l.membro_id] = { horasTotal: l.horas_total === null ? null : Number(l.horas_total), selo: limite ?? 0 }
  }
  return selos
}
