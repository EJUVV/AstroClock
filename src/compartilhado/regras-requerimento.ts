// Limite de datas do requerimento (seção 7 do regras-de-negocio.md, decidido pelo líder do projeto
// em 29/11/2026). O banco confere de novo (trigger requerimentos_limite_de_datas): estes números
// precisam ser iguais aos da migração 20261129120000_requerimento_limites.
import { hoje, somarDias } from './datas.ts'

export const DIAS_PARA_TRAS = 30 // o início pode ser até 30 dias antes de hoje (atestado que chega depois)
export const DIAS_PARA_FRENTE = 90 // o fim pode ser até 90 dias depois de hoje (ausência maior: pedido novo)

// Primeiro e último dia que o calendário deixa escolher, no horário de Brasília.
export function limitesDoRequerimento(dataDeHoje = hoje()): { primeiro: string; ultimo: string } {
  return { primeiro: somarDias(dataDeHoje, -DIAS_PARA_TRAS), ultimo: somarDias(dataDeHoje, DIAS_PARA_FRENTE) }
}

// Mensagem de erro das datas, ou null se estão boas. Datas em 'AAAA-MM-DD'.
export function erroNasDatasDoRequerimento(inicio: string, fim: string, dataDeHoje = hoje()): string | null {
  if (!inicio || !fim) return 'Escolha as datas'
  if (fim < inicio) return 'O fim precisa ser depois do início'
  const { primeiro, ultimo } = limitesDoRequerimento(dataDeHoje)
  if (inicio < primeiro) return `O início pode ser no máximo ${DIAS_PARA_TRAS} dias atrás`
  if (fim > ultimo) return `O fim pode ser no máximo ${DIAS_PARA_FRENTE} dias à frente. Para uma ausência maior, envie outro pedido depois.`
  return null
}
