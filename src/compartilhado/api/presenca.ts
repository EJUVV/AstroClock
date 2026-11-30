// Presença na sede (B13): não registra horas, só avisa quem está na sede agora.
// Quem vê o quê é decidido no banco: os outros aparecem só com nome, setor e desde.
import type { PresencaSede, SituacaoSede } from '../tipos.ts'
import { supabase } from '../supabase.ts'
import { loginFalso } from './auth.ts'
import { erroDoBanco } from './banco.ts'
import * as falso from './presenca-falso.ts'

export async function quemEstaNaSede(): Promise<PresencaSede[]> {
  if (loginFalso) return falso.quemEstaNaSede()
  const { data, error } = await supabase.rpc('quem_esta_na_sede')
  if (error) throw erroDoBanco(error)
  return data.map((l) => ({ membroId: l.membro_id, nome: l.nome, setor: l.setor, desde: l.desde }))
}

export async function estouNaSede(): Promise<boolean> {
  if (loginFalso) return falso.estouNaSede()
  const { data, error } = await supabase.rpc('estou_na_sede')
  if (error) throw erroDoBanco(error)
  return data
}

export async function marcarNaSede(): Promise<void> {
  if (loginFalso) return falso.marcarNaSede()
  const { error } = await supabase.rpc('marcar_na_sede')
  if (error) throw erroDoBanco(error)
}

// Devolve true se era a última pessoa na sede (a tela pergunta se ela trancou).
export async function desmarcarNaSede(): Promise<boolean> {
  if (loginFalso) return falso.desmarcarNaSede()
  const { data, error } = await supabase.rpc('desmarcar_na_sede')
  if (error) throw erroDoBanco(error)
  return data
}

export async function situacaoDaSede(): Promise<SituacaoSede> {
  if (loginFalso) return falso.situacaoDaSede()
  const { data, error } = await supabase.rpc('situacao_da_sede')
  if (error) throw erroDoBanco(error)
  const l = data[0]
  if (!l) throw new Error('Você não está logado. Entre novamente.')
  return {
    aberta: l.aberta,
    abertaPor: l.aberta_por_nome,
    abertaEm: l.aberta_em,
    fechadaPor: l.fechada_por_nome,
    fechadaEm: l.fechada_em,
  }
}

// Quem abre já fica presente.
export async function abrirSede(): Promise<void> {
  if (loginFalso) return falso.abrirSede()
  const { error } = await supabase.rpc('abrir_sede')
  if (error) throw erroDoBanco(error)
}

// Fechar tira da presença todos que estavam marcados.
export async function fecharSede(): Promise<void> {
  if (loginFalso) return falso.fecharSede()
  const { error } = await supabase.rpc('fechar_sede')
  if (error) throw erroDoBanco(error)
}
