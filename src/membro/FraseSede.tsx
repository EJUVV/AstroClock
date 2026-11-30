import { horaDe } from '@/compartilhado/datas'
import type { SituacaoSede } from '@/compartilhado/tipos'

// "Aberta por Bernardo às 09:12" / "Fechada por Ana às 18:40" / "Fechou sozinha à meia-noite".
export function FraseSede({ sede }: { sede: SituacaoSede | null }) {
  if (!sede) return null
  if (sede.aberta) return <>Aberta por {sede.abertaPor} às {horaDe(sede.abertaEm ?? '')}</>
  if (!sede.fechadaEm) return <>Ainda não foi aberta</>
  if (!sede.fechadaPor) return <>Fechou sozinha à meia-noite</>
  return <>Fechada por {sede.fechadaPor} às {horaDe(sede.fechadaEm)}</>
}
