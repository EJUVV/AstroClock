// Fotos de perfil na tela: uma busca só para o site inteiro, guardada aqui e compartilhada por todos os
// AvatarMembro. Os links das fotos escolhidas valem 1 hora, então a busca é refeita depois de 50 min.
import { useEffect, useSyncExternalStore } from 'react'
import { fotosDosMembros, type FotoDoMembro } from '@/compartilhado/api/fotos'

const VALIDADE_MS = 50 * 60 * 1000

let fotos: Record<string, FotoDoMembro> = {}
let buscadoEm = 0
let buscando: Promise<void> | null = null
const avisos = new Set<() => void>()

function avisar() {
  for (const a of avisos) a()
}

// Busca de novo (depois de trocar a foto, ou quando os links estão perto de vencer).
export function recarregarFotos(): Promise<void> {
  buscando ??= fotosDosMembros()
    .then((novas) => {
      fotos = novas
      buscadoEm = Date.now()
      avisar()
    })
    .catch(() => {
      // sem fotos, ficam as iniciais; tenta de novo na próxima vez que alguém pedir
      buscadoEm = 0
    })
    .finally(() => {
      buscando = null
    })
  return buscando
}

function assinar(aviso: () => void) {
  avisos.add(aviso)
  return () => avisos.delete(aviso)
}

// A foto de uma pessoa (null = sem foto: o avatar mostra as iniciais). Sem id, não busca nada.
export function useFotoDoMembro(membroId: string | null | undefined): FotoDoMembro | null {
  const atual = useSyncExternalStore(
    assinar,
    () => (membroId ? (fotos[membroId] ?? null) : null),
    () => null,
  )
  useEffect(() => {
    if (membroId && Date.now() - buscadoEm > VALIDADE_MS) void recarregarFotos()
  }, [membroId])
  return atual
}

