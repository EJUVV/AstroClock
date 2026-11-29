// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver fotos.ts)
// As fotos escolhidas ficam só na memória da aba (somem ao recarregar). Ninguém tem foto do Google.
import { reduzirImagem } from '../imagem.ts'
import { atraso, membroLogado, membros } from './dados-falsos.ts'
import type { FotoDoMembro } from './fotos.ts'

const escolhidas = new Map<string, string>()

function paraDataUrl(imagem: Blob): Promise<string> {
  return new Promise((resolver, rejeitar) => {
    const leitor = new FileReader()
    leitor.onload = () => resolver(String(leitor.result))
    leitor.onerror = () => rejeitar(new Error('Não foi possível processar a imagem.'))
    leitor.readAsDataURL(imagem)
  })
}

export async function fotosDosMembros(): Promise<Record<string, FotoDoMembro>> {
  await atraso()
  const fotos: Record<string, FotoDoMembro> = {}
  for (const m of membros) {
    if (!m.ativo) continue
    const url = escolhidas.get(m.id) ?? null
    fotos[m.id] = { url, escolhida: url !== null }
  }
  return fotos
}

export async function trocarMinhaFoto(arquivo: File): Promise<void> {
  const url = await paraDataUrl(await reduzirImagem(arquivo))
  await atraso()
  escolhidas.set(membroLogado().id, url)
}

export async function voltarParaFotoDoGoogle(): Promise<void> {
  await atraso()
  escolhidas.delete(membroLogado().id)
}
