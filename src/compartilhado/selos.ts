// Selos de horas (regras-de-negocio.md, seção 12). Os limites (50, 100, 200 e 400 horas totais, de sempre)
// são calculados no banco (selos_dos_membros); aqui ficam os títulos e a conta do próximo selo.
export const LIMITES_DOS_SELOS = [50, 100, 200, 400] as const
export type LimiteDeSelo = (typeof LIMITES_DOS_SELOS)[number]

export const TITULOS_DOS_SELOS: Record<LimiteDeSelo, string> = {
  50: 'Cadete',
  100: 'Astronauta',
  200: 'Comandante',
  400: 'Lenda Estelar',
}

export interface SeloDoMembro {
  // horas de sempre, desde a entrada na EJUVV; null = quem está vendo só pode ver o selo
  horasTotal: number | null
  selo: 0 | LimiteDeSelo // 0 = ainda sem selo
}

export interface ProximoSelo {
  limite: LimiteDeSelo
  titulo: string
  faltam: number // horas que faltam
  fracao: number // 0 a 1: quanto do caminho do selo atual até este já foi
}

// null = já tem o maior selo.
export function proximoSelo(selo: SeloDoMembro['selo'], horasTotal: number): ProximoSelo | null {
  const limite = LIMITES_DOS_SELOS.find((l) => l > horasTotal)
  if (!limite) return null
  const base = selo
  return {
    limite,
    titulo: TITULOS_DOS_SELOS[limite],
    faltam: limite - horasTotal,
    fracao: Math.min(1, Math.max(0, (horasTotal - base) / (limite - base))),
  }
}

export function tituloDoSelo(selo: SeloDoMembro['selo']): string | null {
  return selo === 0 ? null : TITULOS_DOS_SELOS[selo]
}
