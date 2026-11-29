import { Avatar, AvatarFallback, AvatarImage } from '@/compartilhado/ui/shadcn/avatar'
import { useFotoDoMembro } from '@/compartilhado/ui/fotos'
import { cn } from '@/compartilhado/ui/utils'

// Com membroId, mostra a foto da pessoa (a escolhida nas Configurações ou a da conta Google; ver
// ui/fotos.ts). Sem foto, iniciais com um tom fixo por pessoa. `foto` passada à mão tem prioridade.
const TONS = [
  'bg-[#EFEAFF] text-[#5B3FD9]',
  'bg-[#E0F2FE] text-[#0369A1]',
  'bg-[#FCE7F3] text-[#BE185D]',
  'bg-[#DCFCE7] text-[#15803D]',
  'bg-[#FEF3C7] text-[#B45309]',
  'bg-[#E0E7FF] text-[#4338CA]',
]

function iniciais(nome: string): string {
  const partes = nome.trim().split(/\s+/)
  return ((partes[0]?.[0] ?? '') + (partes.length > 1 ? partes[partes.length - 1][0] : '')).toUpperCase()
}

function tom(nome: string): string {
  let soma = 0
  for (const letra of nome) soma += letra.charCodeAt(0)
  return TONS[soma % TONS.length]
}

export function AvatarMembro({
  nome,
  membroId,
  foto,
  className,
}: {
  nome: string
  membroId?: string | null
  foto?: string | null
  className?: string
}) {
  const daPessoa = useFotoDoMembro(foto === undefined ? membroId : null)
  const url = foto === undefined ? (daPessoa?.url ?? null) : foto
  return (
    <Avatar className={cn('size-10', className)}>
      {/* no-referrer: a foto do Google às vezes não carrega quando o navegador diz de qual site veio. */}
      {url && <AvatarImage src={url} alt={nome} referrerPolicy="no-referrer" />}
      <AvatarFallback className={cn('font-semibold', tom(nome))}>{iniciais(nome)}</AvatarFallback>
    </Avatar>
  )
}
