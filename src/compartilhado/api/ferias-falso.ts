// FALSO: versão de demonstração, usada só com VITE_LOGIN_FALSO=true (ver ferias.ts)
import type { Ferias } from '../tipos.ts'
import { atraso, copia, ferias, perfilEfetivoFalso, segundaDaSemana, semanaAtual } from './dados-falsos.ts'

function exigirDiretor(acao: string): void {
  if (perfilEfetivoFalso() !== 'diretor_rh') throw new Error(`Só o diretor do RH ${acao} as férias.`)
}

function buscar(id: string): Ferias {
  const f = ferias.find((x) => x.id === id)
  if (!f) throw new Error('Férias não encontradas.')
  return f
}

function conferirSobreposicao(inicio: string, fim: string, menos?: string): void {
  if (ferias.some((f) => f.id !== menos && f.inicio <= fim && inicio <= f.fim)) {
    throw new Error('Já existem férias cadastradas nessas datas.')
  }
}

export async function listarFerias(): Promise<Ferias[]> {
  await atraso()
  return copia([...ferias].sort((a, b) => b.inicio.localeCompare(a.inicio)))
}

export async function cadastrarFerias(inicio: string, fim: string): Promise<void> {
  await atraso()
  exigirDiretor('cadastra')
  if (fim < inicio) throw new Error('O fim das férias não pode ser antes do início.')
  if (segundaDaSemana(inicio) <= semanaAtual()) throw new Error('As férias só podem começar a partir da semana que vem.')
  conferirSobreposicao(inicio, fim)
  ferias.push({ id: crypto.randomUUID(), inicio, fim })
}

export async function mudarFimDasFerias(id: string, fim: string): Promise<void> {
  await atraso()
  exigirDiretor('altera')
  const f = buscar(id)
  if (fim < f.inicio) throw new Error('O fim das férias não pode ser antes do início.')
  if (segundaDaSemana(fim < f.fim ? fim : f.fim) < semanaAtual()) {
    throw new Error('As semanas que já começaram não mudam: escolha um fim a partir desta semana.')
  }
  conferirSobreposicao(f.inicio, fim, id)
  f.fim = fim
}

export async function cancelarFerias(id: string): Promise<void> {
  await atraso()
  exigirDiretor('cancela')
  const f = buscar(id)
  if (segundaDaSemana(f.inicio) <= semanaAtual()) throw new Error('Estas férias já começaram: mude a data do fim.')
  ferias.splice(ferias.indexOf(f), 1)
}
