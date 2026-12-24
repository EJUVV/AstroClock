import { useState } from 'react'
import { ChevronDownIcon } from 'lucide-react'
import { horasDosMembrosDoSetor } from '@/compartilhado/api/ranking'
import { formatarHoras } from '@/compartilhado/datas'
import { temHorasPorSetor } from '@/compartilhado/recursos'
import type { LinhaRankingSetor } from '@/compartilhado/tipos'
import { AvatarMembro } from '@/compartilhado/ui/AvatarMembro'
import { corDoSetor } from '@/compartilhado/ui/coresSetor'
import { Carregavel, useCarregar } from '@/compartilhado/ui/demo'
import { Skeleton } from '@/compartilhado/ui/shadcn/skeleton'
import { cn } from '@/compartilhado/ui/utils'

// Ranking dos setores pela média de horas por membro no mês, em barras horizontais ordenadas
// (uma por setor, na cor dele, todas começando do zero): dá para comparar setores com médias próximas.
// Com `mes`, cada setor abre e mostra as horas de cada membro dele no mês (seção 12: qualquer pessoa
// abre qualquer setor; os dispensados aparecem, sem marca; só nome e horas).
// Usado no painel do membro, no ranking do RH e na visão geral.
export function RankingSetores({
  linhas,
  meuSetor,
  mes: mesPedido,
}: {
  linhas: LinhaRankingSetor[]
  meuSetor?: string
  mes?: string
}) {
  const mes = temHorasPorSetor ? mesPedido : undefined // ainda não está no horas-prod (recursos.ts)
  const [aberto, setAberto] = useState<string | null>(null)
  if (linhas.length === 0) {
    return <p className="py-6 text-center text-sm text-muted-foreground">Ainda não há horas registradas neste mês.</p>
  }
  const maior = Math.max(...linhas.map((l) => l.mediaTotal), 0.01)
  return (
    <ol className="flex flex-col gap-2" aria-label="Ranking dos setores: média de horas por membro no mês">
      {linhas.map((l) => {
        const cor = corDoSetor(l.setor)
        const meu = l.setor === meuSetor
        const largura = l.mediaTotal > 0 ? Math.max(2, (l.mediaTotal / maior) * 100) : 0
        const estaAberto = mes !== undefined && aberto === l.setor
        const idLista = `membros-do-setor-${l.posicao}`
        const conteudo = (
          <>
            <span className="flex size-8 shrink-0 items-center justify-center rounded-[10px] bg-muted text-sm font-bold">{l.posicao}º</span>
            <div className="flex min-w-0 flex-1 flex-col gap-1.5">
              <div className="flex items-baseline justify-between gap-2">
                <p className="flex min-w-0 items-center gap-1.5 text-sm font-semibold">
                  <span aria-hidden="true" className="size-2 shrink-0 rounded-full" style={{ backgroundColor: cor }} />
                  <span className="truncate">{l.setor}</span>
                </p>
                <span className="shrink-0 text-sm font-bold tabular-nums">{formatarHoras(l.mediaTotal)}</span>
              </div>
              {/* Trilho cinza = 100% do maior setor; a barra começa sempre do zero. */}
              <div className="h-2.5 overflow-hidden rounded-full bg-muted">
                <div className="h-full rounded-full" style={{ width: `${largura}%`, backgroundColor: cor }} />
              </div>
              <p className="text-xs text-muted-foreground">
                {meu && <span className="font-semibold text-foreground">Seu setor · </span>}
                {l.membrosContados} {l.membrosContados === 1 ? 'membro' : 'membros'} · {formatarHoras(l.mediaSede)} na sede, em média
              </p>
            </div>
            {mes !== undefined && (
              <ChevronDownIcon
                aria-hidden="true"
                className={cn('size-4 shrink-0 text-muted-foreground transition-transform', estaAberto && 'rotate-180')}
              />
            )}
          </>
        )
        return (
          <li
            key={l.setor}
            className={cn('rounded-2xl border bg-card', meu && 'border-primary bg-secondary')}
            title={`${l.setor}: ${formatarHoras(l.mediaTotal)} por membro, ${formatarHoras(l.mediaSede)} na sede, em média`}
          >
            {mes === undefined ? (
              <div className="flex items-center gap-3 px-3 py-3">{conteudo}</div>
            ) : (
              <button
                type="button"
                className="flex w-full items-center gap-3 rounded-2xl px-3 py-3 text-left"
                aria-expanded={estaAberto}
                aria-controls={idLista}
                aria-label={`${l.setor}: ${estaAberto ? 'esconder' : 'ver'} as horas de cada membro`}
                onClick={() => setAberto(estaAberto ? null : l.setor)}
              >
                {conteudo}
              </button>
            )}
            {estaAberto && (
              <div id={idLista} className="px-3 pb-3">
                <MembrosDoSetor mes={mes} setor={l.setor} />
              </div>
            )}
          </li>
        )
      })}
    </ol>
  )
}

// Quanto cada membro do setor somou no mês, na ordem do ranking.
function MembrosDoSetor({ mes, setor }: { mes: string; setor: string }) {
  const carga = useCarregar(() => horasDosMembrosDoSetor(mes, setor), [mes, setor])
  return (
    <Carregavel
      carga={carga}
      esqueleto={<Skeleton className="h-24 rounded-xl" />}
      ehVazio={(membros) => membros.length === 0}
      vazio={{ titulo: 'Ninguém deste setor entra no ranking do mês.' }}
    >
      {(membros) => (
        <ol className="flex flex-col divide-y rounded-xl border bg-background" aria-label={`Horas de cada membro de ${setor} no mês`}>
          {membros.map((m) => (
            <li key={m.membroId} className="flex items-center gap-3 px-3 py-2">
              <AvatarMembro nome={m.nome} membroId={m.membroId} className="size-7" />
              <p className="min-w-0 flex-1 truncate text-sm">{m.nome}</p>
              <div className="shrink-0 text-right">
                <p className="text-sm font-semibold tabular-nums">{formatarHoras(m.horasTotal)}</p>
                <p className="text-xs text-muted-foreground tabular-nums">{formatarHoras(m.horasSede)} na sede</p>
              </div>
            </li>
          ))}
        </ol>
      )}
    </Carregavel>
  )
}
