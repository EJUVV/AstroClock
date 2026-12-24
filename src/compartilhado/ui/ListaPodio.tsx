import { formatarHoras } from '@/compartilhado/datas'
import type { LinhaPodio } from '@/compartilhado/tipos'
import { AvatarMembro } from '@/compartilhado/ui/AvatarMembro'
import { MarcaSelo } from '@/compartilhado/ui/SeloMembro'
import { cn } from '@/compartilhado/ui/utils'
import { EtiquetaSetor } from '@/compartilhado/ui/EtiquetaSetor'

// Ouro, prata e bronze (as mesmas cores do pódio do ranking do RH).
const CORES_POSICAO = ['bg-[#FDE68A] text-[#92400E]', 'bg-[#E5E7EB] text-[#374151]', 'bg-[#FED7AA] text-[#9A3412]']

// Pódio do mês: só nome, setor e horas. Cada um tem a sua posição (1º, 2º, 3º...): o desempate
// é pelas horas na sede e por quem chegou primeiro (seção 12 do regras-de-negocio.md).
export function ListaPodio({ linhas, destaqueId }: { linhas: LinhaPodio[]; destaqueId?: string }) {
  if (linhas.length === 0) {
    return <p className="py-6 text-center text-sm text-muted-foreground">Ainda não há horas registradas neste mês.</p>
  }
  return (
    <ol className="flex flex-col gap-2">
      {linhas.map((l) => (
        <li
          key={l.membroId}
          className={cn(
            'flex items-center gap-3 rounded-2xl border bg-card px-3 py-2.5',
            l.membroId === destaqueId && 'border-primary bg-secondary',
          )}
        >
          <span
            className={cn(
              'flex size-8 shrink-0 items-center justify-center rounded-[10px] text-sm font-bold',
              CORES_POSICAO[l.posicao - 1] ?? 'bg-muted text-muted-foreground',
            )}
          >
            {l.posicao}º
          </span>
          <AvatarMembro nome={l.nome} membroId={l.membroId} className="size-8" />
          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-semibold">
              {l.nome}
              {l.membroId === destaqueId && <span className="font-normal text-muted-foreground"> (você)</span>}
            </p>
            <MarcaSelo membroId={l.membroId} className="mb-0.5" />
            <EtiquetaSetor setor={l.setor} className="max-w-full text-xs text-muted-foreground" />
          </div>
          <span className="shrink-0 text-sm font-bold tabular-nums">{formatarHoras(l.horasTotal)}</span>
        </li>
      ))}
    </ol>
  )
}
