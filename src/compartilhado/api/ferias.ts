// Férias da EJ (regras-de-negocio.md, seção 1; migração ferias). Só o diretor do RH cadastra, muda o fim
// e cancela, e nunca mexe em semana que já começou (o banco confere). Nas semanas tocadas, a meta_da_semana
// devolve 5h no total e 0h na sede.
import type { Ferias } from '../tipos.ts'
import { supabase } from '../supabase.ts'
import { loginFalso } from './auth.ts'
import { erroDoBanco } from './banco.ts'
import * as falso from './ferias-falso.ts'

// Os períodos que valem, do mais novo para o mais antigo.
export async function listarFerias(): Promise<Ferias[]> {
  if (loginFalso) return falso.listarFerias()
  const { data, error } = await supabase
    .from('ferias')
    .select('id, data_inicio, data_fim')
    .eq('cancelada', false)
    .order('data_inicio', { ascending: false })
  if (error) throw erroDoBanco(error)
  return data.map((l) => ({ id: l.id, inicio: l.data_inicio, fim: l.data_fim }))
}

export async function cadastrarFerias(inicio: string, fim: string): Promise<void> {
  if (loginFalso) return falso.cadastrarFerias(inicio, fim)
  const { error } = await supabase.rpc('cadastrar_ferias', { p_inicio: inicio, p_fim: fim })
  if (error) throw erroDoBanco(error)
}

export async function mudarFimDasFerias(id: string, fim: string): Promise<void> {
  if (loginFalso) return falso.mudarFimDasFerias(id, fim)
  const { error } = await supabase.rpc('mudar_fim_das_ferias', { p_id: id, p_fim: fim })
  if (error) throw erroDoBanco(error)
}

// Só férias que ainda não começaram.
export async function cancelarFerias(id: string): Promise<void> {
  if (loginFalso) return falso.cancelarFerias(id)
  const { error } = await supabase.rpc('cancelar_ferias', { p_id: id })
  if (error) throw erroDoBanco(error)
}
