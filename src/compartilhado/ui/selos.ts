// Selos na tela: uma busca só para o site inteiro, guardada aqui e compartilhada por todas as marcas
// (mesmo jeito das fotos, ver fotos.ts). As horas mudam devagar, então a busca é refeita depois de 5 min.
import { useEffect, useSyncExternalStore } from 'react'
import { selosDosMembros } from '@/compartilhado/api/selos'
import { temSelos } from '@/compartilhado/recursos'
import type { SeloDoMembro } from '@/compartilhado/selos'

const VALIDADE_MS = 5 * 60 * 1000

let selos: Record<string, SeloDoMembro> = {}
let buscadoEm = 0
let buscando: Promise<void> | null = null
const avisos = new Set<() => void>()

function avisar() {
  for (const a of avisos) a()
}

export function recarregarSelos(): Promise<void> {
  buscando ??= selosDosMembros()
    .then((novos) => {
      selos = novos
      buscadoEm = Date.now()
      avisar()
    })
    .catch(() => {
      // sem selos, a tela fica sem a marca; tenta de novo na próxima vez que alguém pedir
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

// As horas e o selo de uma pessoa (null = ainda não chegou, ou a pessoa não está ativa).
export function useSeloDoMembro(membroId: string | null | undefined): SeloDoMembro | null {
  const atual = useSyncExternalStore(
    assinar,
    () => (membroId ? (selos[membroId] ?? null) : null),
    () => null,
  )
  useEffect(() => {
    if (temSelos && membroId && Date.now() - buscadoEm > VALIDADE_MS) void recarregarSelos()
  }, [membroId])
  return atual
}
