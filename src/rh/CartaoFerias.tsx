import { useState } from 'react'
import type { DateRange } from 'react-day-picker'
import { ptBR } from 'react-day-picker/locale'
import { toast } from 'sonner'
import { cadastrarFerias, cancelarFerias, listarFerias, mudarFimDasFerias } from '@/compartilhado/api/ferias'
import { diaMes, rotuloSemana, segundaDaSemana, semanaAtual, somarDias } from '@/compartilhado/datas'
import type { Ferias } from '@/compartilhado/tipos'
import { ConfirmDialog } from '@/compartilhado/ui/ConfirmDialog'
import { Carregavel, useCarregar } from '@/compartilhado/ui/demo'
import { StatusPill } from '@/compartilhado/ui/StatusPill'
import { Button } from '@/compartilhado/ui/shadcn/button'
import { Calendar } from '@/compartilhado/ui/shadcn/calendar'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/compartilhado/ui/shadcn/card'
import { FieldDescription, FieldError } from '@/compartilhado/ui/shadcn/field'
import { Skeleton } from '@/compartilhado/ui/shadcn/skeleton'

function paraISO(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

function paraData(iso: string): Date {
  const [a, m, d] = iso.split('-').map(Number)
  return new Date(a, m - 1, d)
}

function comAno(data: string): string {
  return `${diaMes(data)} de ${data.slice(0, 4)}`
}

// Férias da EJ (seção 1): o diretor do RH escolhe o início e o fim. Toda semana tocada fica com 5h no total
// e sem exigência de sede, para todos. A semana atual e as passadas nunca mudam: férias em andamento só
// trocam o fim. Só aparece para o diretor do RH (tela de Metas).
export function CartaoFerias({ onMudou }: { onMudou: () => void }) {
  const [versao, setVersao] = useState(0)
  const carga = useCarregar(() => listarFerias(), [versao])
  const [periodo, setPeriodo] = useState<DateRange | undefined>()
  // Férias em que o fim está sendo trocado (o calendário passa a escolher um dia só).
  const [editando, setEditando] = useState<Ferias | null>(null)
  const [fimNovo, setFimNovo] = useState<Date | undefined>()
  const [cancelando, setCancelando] = useState<Ferias | null>(null)
  const [erro, setErro] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  const hojeSemana = semanaAtual()
  const primeiroInicio = somarDias(hojeSemana, 7)

  function recarregar() {
    setVersao((v) => v + 1)
    onMudou()
  }

  function pararDeEditar() {
    setEditando(null)
    setFimNovo(undefined)
    setErro(null)
  }

  async function salvar() {
    setErro(null)
    if (editando ? !fimNovo : !periodo?.from || !periodo.to) {
      setErro(editando ? 'Escolha o novo fim no calendário' : 'Escolha o início e o fim no calendário')
      return
    }
    setEnviando(true)
    try {
      if (editando && fimNovo) {
        await mudarFimDasFerias(editando.id, paraISO(fimNovo))
        toast.success('Fim das férias alterado', { description: `As férias vão até ${comAno(paraISO(fimNovo))}.` })
        pararDeEditar()
      } else if (periodo?.from && periodo.to) {
        await cadastrarFerias(paraISO(periodo.from), paraISO(periodo.to))
        toast.success('Férias cadastradas')
        setPeriodo(undefined)
      }
      recarregar()
    } catch (e) {
      setErro((e as Error).message)
    } finally {
      setEnviando(false)
    }
  }

  async function cancelar() {
    if (!cancelando) return
    try {
      await cancelarFerias(cancelando.id)
      toast.success('Férias canceladas', { description: 'A meta normal volta a valer nessas semanas.' })
      if (editando?.id === cancelando.id) pararDeEditar()
      recarregar()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }

  // O menor fim que não mexe em semana que já começou.
  const menorFim = editando && editando.inicio > hojeSemana ? editando.inicio : hojeSemana
  const estilo = { locale: ptBR, className: 'bg-transparent [--cell-size:--spacing(10)]' }

  return (
    <Card className="h-fit">
      <CardHeader>
        <CardTitle className="text-lg">Férias</CardTitle>
        <CardDescription>
          Vale para todos: 5h no total e sem exigência de sede. A semana que pega só um pedaço das férias conta inteira.
        </CardDescription>
      </CardHeader>
      <CardContent className="flex flex-col gap-4">
        <Carregavel
          carga={carga}
          esqueleto={<Skeleton className="h-16 rounded-2xl" />}
          ehVazio={(l) => l.length === 0}
          vazio={{ titulo: 'Nenhum período de férias cadastrado' }}
        >
          {(lista) => (
            <ul className="flex flex-col divide-y rounded-2xl border">
              {lista.map((f) => {
                const comecou = segundaDaSemana(f.inicio) <= hojeSemana
                const acabou = segundaDaSemana(f.fim) < hojeSemana
                return (
                  <li key={f.id} className="flex flex-col gap-1.5 px-4 py-3">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="font-semibold">
                        {comAno(f.inicio)} a {comAno(f.fim)}
                      </span>
                      <StatusPill tom={acabou ? 'neutro' : comecou ? 'sucesso' : 'roxo'}>
                        {acabou ? 'Encerradas' : comecou ? 'Em andamento' : 'Programadas'}
                      </StatusPill>
                    </div>
                    {!acabou && (
                      <div className="-ml-3 flex flex-wrap">
                        <Button
                          variant="ghost"
                          size="sm"
                          onClick={() => {
                            setErro(null)
                            setEditando(f)
                            setFimNovo(paraData(f.fim))
                          }}
                        >
                          Mudar o fim
                        </Button>
                        {!comecou && (
                          <Button variant="ghost" size="sm" className="text-destructive" onClick={() => setCancelando(f)}>
                            Cancelar
                          </Button>
                        )}
                      </div>
                    )}
                  </li>
                )
              })}
            </ul>
          )}
        </Carregavel>

        <div className="flex flex-col gap-3">
          <p className="text-sm font-semibold">{editando ? `Novo fim das férias de ${comAno(editando.inicio)}` : 'Cadastrar férias'}</p>
          <div className="flex justify-center rounded-[20px] border bg-card">
            {editando ? (
              <Calendar
                key={editando.id}
                {...estilo}
                mode="single"
                selected={fimNovo}
                defaultMonth={paraData(editando.fim)}
                onSelect={setFimNovo}
                startMonth={paraData(menorFim)}
                disabled={{ before: paraData(menorFim) }}
              />
            ) : (
              <Calendar
                {...estilo}
                mode="range"
                selected={periodo}
                defaultMonth={paraData(primeiroInicio)}
                onSelect={(p) => {
                  setPeriodo(p)
                  setErro(null)
                }}
                startMonth={paraData(primeiroInicio)}
                disabled={{ before: paraData(primeiroInicio) }}
              />
            )}
          </div>
          {!editando && (
            <FieldDescription>
              {periodo?.from && periodo.to
                ? `Meta de férias da semana de ${rotuloSemana(segundaDaSemana(paraISO(periodo.from)))} à semana de ${rotuloSemana(segundaDaSemana(paraISO(periodo.to)))}.`
                : 'Escolha o primeiro e o último dia. As férias começam da semana que vem em diante.'}
            </FieldDescription>
          )}
          {erro && <FieldError>{erro}</FieldError>}
          <div className="flex gap-2">
            {editando && (
              <Button variant="outline" className="flex-1" onClick={pararDeEditar} disabled={enviando}>
                Voltar
              </Button>
            )}
            <Button className="flex-1" onClick={() => void salvar()} disabled={enviando}>
              {enviando ? 'Salvando...' : editando ? 'Salvar novo fim' : 'Cadastrar férias'}
            </Button>
          </div>
        </div>
      </CardContent>

      <ConfirmDialog
        aberto={cancelando !== null}
        onAbertoChange={(a) => !a && setCancelando(null)}
        titulo="Cancelar estas férias?"
        descricao={cancelando ? `De ${comAno(cancelando.inicio)} a ${comAno(cancelando.fim)}. A meta normal volta a valer nessas semanas.` : ''}
        confirmar="Cancelar férias"
        perigoso
        onConfirmar={cancelar}
      />
    </Card>
  )
}
