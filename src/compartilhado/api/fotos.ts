// Foto de perfil (G14; banco na B16). A foto escolhida vai do navegador direto para o bucket privado
// "fotos", no caminho <meu id>/<uuid>.jpg; quem não escolheu aparece com a foto da conta Google.
// Só a própria pessoa troca a sua (regras do Storage e definir_minha_foto); todo membro ativo vê.
import { supabase } from '../supabase.ts'
import { loginFalso } from './auth.ts'
import { erroDoBanco, meuId } from './banco.ts'
import * as falso from './fotos-falso.ts'
import { reduzirImagem } from '../imagem.ts'

const BUCKET = 'fotos'
const LINK_VALE_SEGUNDOS = 60 * 60 // a tela pede links novos antes de acabar (ver ui/fotos.ts)

export interface FotoDoMembro {
  url: string | null // a escolhida (link temporário) ou, sem ela, a do Google; null = iniciais
  escolhida: boolean // true = a pessoa escolheu uma foto (aparece "Voltar para a foto do Google")
}

// Fotos de todos os membros ativos, por id. Uma busca só, para a tela inteira.
export async function fotosDosMembros(): Promise<Record<string, FotoDoMembro>> {
  if (loginFalso) return falso.fotosDosMembros()
  const { data, error } = await supabase.rpc('fotos_dos_membros', {})
  if (error) throw erroDoBanco(error)
  const caminhos = data.flatMap((l) => (l.foto_caminho ? [l.foto_caminho] : []))
  const links = new Map<string, string>()
  if (caminhos.length > 0) {
    const assinados = await supabase.storage.from(BUCKET).createSignedUrls(caminhos, LINK_VALE_SEGUNDOS)
    // Sem link (erro do Storage), a pessoa aparece com a foto do Google até a próxima busca.
    for (const a of assinados.data ?? []) if (a.path && a.signedUrl) links.set(a.path, a.signedUrl)
  }
  const fotos: Record<string, FotoDoMembro> = {}
  for (const l of data) {
    const escolhida = l.foto_caminho ? (links.get(l.foto_caminho) ?? null) : null
    fotos[l.membro_id] = { url: escolhida ?? l.foto_google ?? null, escolhida: l.foto_caminho !== null }
  }
  return fotos
}

// Arquivo antigo que ninguém mais usa: se não der para apagar, só ocupa espaço (não aparece).
async function apagarArquivo(caminho: string | null): Promise<void> {
  if (!caminho) return
  try {
    await supabase.storage.from(BUCKET).remove([caminho])
  } catch {
    // fica para trás, sem efeito na tela
  }
}

// Envia a foto (já reduzida) e passa a usá-la. Se gravar no banco falhar, apaga o arquivo enviado.
export async function trocarMinhaFoto(arquivo: File): Promise<void> {
  if (loginFalso) return falso.trocarMinhaFoto(arquivo)
  const imagem = await reduzirImagem(arquivo)
  const caminho = `${await meuId()}/${crypto.randomUUID()}.jpg`
  const envio = await supabase.storage.from(BUCKET).upload(caminho, imagem, { contentType: 'image/jpeg', upsert: false })
  if (envio.error) throw new Error('Não foi possível enviar a foto. Verifique sua internet e tente de novo.')
  const { data: antigo, error } = await supabase.rpc('definir_minha_foto', { p_caminho: caminho })
  if (error) {
    await apagarArquivo(caminho)
    throw erroDoBanco(error)
  }
  await apagarArquivo(antigo)
}

// Tira a foto escolhida: a pessoa volta a aparecer com a foto do Google (ou com as iniciais).
export async function voltarParaFotoDoGoogle(): Promise<void> {
  if (loginFalso) return falso.voltarParaFotoDoGoogle()
// O banco aceita null (apaga a foto), mas o gerador de tipos não marca parâmetros de função como opcionais.
const { data: antigo, error } = await supabase.rpc('definir_minha_foto', { p_caminho: null as unknown as string })
  if (error) throw erroDoBanco(error)
  await apagarArquivo(antigo)
}
