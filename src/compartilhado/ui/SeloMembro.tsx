import { CrownIcon, MedalIcon, RocketIcon, SparklesIcon, StarIcon } from 'lucide-react'
import type { ComponentType } from 'react'
import { formatarHoras } from '@/compartilhado/datas'
import { proximoSelo, TITULOS_DOS_SELOS, type LimiteDeSelo } from '@/compartilhado/selos'
import { useSeloDoMembro } from '@/compartilhado/ui/selos'
import { Progress } from '@/compartilhado/ui/shadcn/progress'
import { cn } from '@/compartilhado/ui/utils'

// Cada selo tem ícone e cor (o ícone e o nome também diferenciam, para quem não distingue cores).
const VISUAL: Record<LimiteDeSelo, { Icone: ComponentType<{ className?: string }>; cor: string }> = {
  50: { Icone: StarIcon, cor: 'bg-orange-100 text-orange-800 dark:bg-orange-500/20 dark:text-orange-300' },
  100: { Icone: RocketIcon, cor: 'bg-slate-200 text-slate-700 dark:bg-slate-400/20 dark:text-slate-200' },
  200: { Icone: MedalIcon, cor: 'bg-amber-100 text-amber-800 dark:bg-amber-500/20 dark:text-amber-300' },
  400: { Icone: CrownIcon, cor: 'bg-violet-100 text-violet-800 dark:bg-violet-500/20 dark:text-violet-300' },
}

// Marca pequena junto ao nome (ranking, pódio, quem está na sede). Sem selo, não mostra nada.
export function MarcaSelo({ membroId, className }: { membroId: string | null | undefined; className?: string }) {
  const s = useSeloDoMembro(membroId)
  if (!s || s.selo === 0) return null
  const { Icone, cor } = VISUAL[s.selo]
  const titulo = TITULOS_DOS_SELOS[s.selo]
  return (
    <span
      title={`${titulo} · ${s.selo} horas`}
      className={cn('inline-flex shrink-0 items-center gap-1 rounded-full px-2 py-0.5 align-middle text-xs font-semibold', cor, className)}
    >
      <Icone className="size-3" />
      {titulo}
    </span>
  )
}

// Cartão do perfil: título, horas de sempre e quanto falta para o próximo selo.
export function CartaoSelo({ membroId, className }: { membroId: string | null | undefined; className?: string }) {
  const s = useSeloDoMembro(membroId)
  if (!s) return null
  const proximo = s.horasTotal === null ? null : proximoSelo(s.selo, s.horasTotal)
  const atual = s.selo === 0 ? null : VISUAL[s.selo]
  const Icone = atual?.Icone ?? SparklesIcon
  return (
    <div className={cn('flex flex-col gap-3 rounded-2xl border p-4', className)}>
      <div className="flex items-center gap-3">
        <span className={cn('flex size-11 shrink-0 items-center justify-center rounded-full', atual?.cor ?? 'bg-muted text-muted-foreground')}>
          <Icone className="size-5" />
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate font-bold">{s.selo === 0 ? 'Ainda sem selo' : TITULOS_DOS_SELOS[s.selo]}</p>
          {s.horasTotal !== null && <p className="text-sm text-muted-foreground">{formatarHoras(s.horasTotal)} no total desde a entrada</p>}
        </div>
      </div>
      {proximo && (
        <div className="flex flex-col gap-1.5">
          <Progress value={Math.round(proximo.fracao * 100)} />
          <p className="text-xs text-muted-foreground">
            Faltam {formatarHoras(proximo.faltam)} para <span className="font-semibold">{proximo.titulo}</span> ({proximo.limite} horas)
          </p>
        </div>
      )}
      {s.selo === 400 && <p className="text-xs text-muted-foreground">Maior selo alcançado.</p>}
    </div>
  )
}
