import { useState } from 'react'
import { Link } from 'react-router-dom'
import {
  BuildingIcon,
  ChevronLeftIcon,
  ChevronRightIcon,
  DoorOpenIcon,
  LaptopIcon,
  MapPinIcon,
  MapPinOffIcon,
  SigmaIcon,
  TrophyIcon,
} from 'lucide-react'
import { horasPorDia, minhaPosicaoNoRanking, progressoDaSemana, progressoDoMes } from '@/compartilhado/api/progresso'
import { quemEstaNaSede } from '@/compartilhado/api/presenca'
import { podioDoMes } from '@/compartilhado/api/ranking'
import {
  diaMes,
  diasCurtos,
  formatarHoras,
  hoje,
  mesAtual,
  mesDoRanking,
  rotuloMes,
  rotuloSemana,
  semanaAtual,
  somarDias,
  somarMeses,
  tempoDecorrido,
} from '@/compartilhado/datas'
import type { HorasDoDia, PodioDoMes, PosicaoRanking, ProgressoSemana } from '@/compartilhado/tipos'
import { AvatarMembro } from '@/compartilhado/ui/AvatarMembro'
import { CartaoPico } from '@/compartilhado/ui/CartaoPico'
import { GraficoColunas } from '@/compartilhado/ui/GraficoColunas'
import { CartaoSemana, PilulaSituacao, situacaoDaSemana } from '@/compartilhado/ui/CartaoSemana'
import { Carregavel, useCarregar, type Carregamento } from '@/compartilhado/ui/demo'
import { Horas } from '@/compartilhado/ui/Horas'
import { KpiCard } from '@/compartilhado/ui/KpiCard'
import { useSessao } from '@/compartilhado/ui/RotaProtegida'
import { ListaPodio } from '@/compartilhado/ui/ListaPodio'
import { Button } from '@/compartilhado/ui/shadcn/button'
import { Card, CardAction, CardContent, CardDescription, CardHeader, CardTitle } from '@/compartilhado/ui/shadcn/card'
import { Skeleton } from '@/compartilhado/ui/shadcn/skeleton'
import { useEhDesktop } from '@/compartilhado/ui/useEhDesktop'
import { cn } from '@/compartilhado/ui/utils'
import { CartaoCronometro } from './CartaoCronometro'
import { frasePosicao } from './frasePosicao.ts'
import { temSede } from '@/compartilhado/recursos'
import { FraseSede } from './FraseSede'
import { usePresenca } from './usePresenca'

type Carga<T> = Carregamento<T> & { recarregar: () => void }

const COR_SITUACAO = {
  cumpriu: 'bg-sucesso-fundo text-sucesso border-sucesso/30',
  andamento: 'bg-alerta-fundo text-alerta border-alerta/30',
  naoCumpriu: 'bg-perigo-fundo text-perigo border-perigo/30',
  dispensada: 'bg-secondary text-secondary-foreground border-primary/20',
  futura: 'bg-muted text-muted-foreground border-transparent',
  semMeta: 'bg-muted text-muted-foreground border-transparent',
}

function BarrasDeTempo({ progresso }: { progresso?: ProgressoSemana }) {
  const t = tempoDecorrido()
  const pctMeta = progresso && progresso.metaTotal > 0 ? Math.min(100, Math.round((progresso.horasTotal / progresso.metaTotal) * 100)) : null
  const linhas = [
    { rotulo: 'Dia', valor: t.dia },
    { rotulo: 'Semana', valor: t.semana },
    { rotulo: 'Mês', valor: t.mes },
    { rotulo: 'Ano', valor: t.ano },
  ]
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-lg">Quanto do tempo já passou</CardTitle>
        <CardDescription>Compare com o quanto você já fez da meta.</CardDescription>
      </CardHeader>
      <CardContent className="flex flex-col gap-3">
        {linhas.map((l) => (
          <div key={l.rotulo} className="grid grid-cols-[56px_1fr_40px] items-center gap-3 text-sm">
            <span className="text-muted-foreground">{l.rotulo}</span>
            <div className="h-2.5 overflow-hidden rounded-full bg-muted">
              <div className="h-full rounded-full bg-online" style={{ width: `${l.valor}%` }} />
            </div>
            <span className="text-right font-semibold tabular-nums">{l.valor}%</span>
          </div>
        ))}
        {pctMeta !== null && (
          <p className="rounded-2xl bg-secondary px-3 py-2 text-xs text-secondary-foreground">
            Já passou <strong>{t.semana}%</strong> da semana e você fez <strong>{pctMeta}%</strong> da meta total.
          </p>
        )}
      </CardContent>
    </Card>
  )
}

function GradeDoMes({ selecionada, onSelecionar, dica }: { selecionada: string; onSelecionar: (s: string) => void; dica: string }) {
  const [mes, setMes] = useState(mesAtual())
  const carga = useCarregar(() => progressoDoMes(mes), [mes])
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-lg">Semanas do mês</CardTitle>
        <CardDescription>{rotuloMes(mes)}</CardDescription>
        <CardAction className="flex gap-1">
          <Button variant="outline" size="icon-sm" aria-label="Mês anterior" onClick={() => setMes(somarMeses(mes, -1))}>
            <ChevronLeftIcon />
          </Button>
          <Button variant="outline" size="icon-sm" aria-label="Próximo mês" onClick={() => setMes(somarMeses(mes, 1))}>
            <ChevronRightIcon />
          </Button>
        </CardAction>
      </CardHeader>
      <CardContent>
        <Carregavel
          carga={carga}
          esqueleto={<Skeleton className="h-20 rounded-2xl" />}
          vazio={{ titulo: 'Nenhuma semana neste mês' }}
          ehVazio={(d) => d.length === 0}
        >
          {(semanas) => (
            <div className="grid grid-cols-5 gap-2">
              {semanas.map((s) => {
                const situacao = situacaoDaSemana(s)
                return (
                  <button
                    key={s.semana}
                    type="button"
                    onClick={() => onSelecionar(s.semana)}
                    aria-pressed={s.semana === selecionada}
                    className={cn(
                      'flex flex-col items-center gap-1 rounded-2xl border px-1 py-2.5 text-xs font-semibold transition-all',
                      COR_SITUACAO[situacao],
                      s.semana === selecionada && 'ring-2 ring-primary ring-offset-2 ring-offset-card',
                    )}
                    title={rotuloSemana(s.semana)}
                  >
                    <span className="text-[10px] font-medium opacity-75">{rotuloSemana(s.semana).split(' – ')[0]}</span>
                    <span className="tabular-nums">{Math.round(s.horasTotal)}h</span>
                  </button>
                )
              })}
            </div>
          )}
        </Carregavel>
        <p className="mt-3 text-xs text-muted-foreground">{dica}</p>
      </CardContent>
    </Card>
  )
}

function CartaoSede({ comBotao = true }: { comBotao?: boolean }) {
  const { naSede, sede, enviando, alternar, abrir } = usePresenca()
  const carga = useCarregar(() => quemEstaNaSede(), [naSede, sede?.aberta], 60_000)
  const aberta = sede?.aberta ?? false
  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2 text-lg">
          <span className={aberta ? 'size-2.5 rounded-full bg-sucesso' : 'size-2.5 rounded-full bg-perigo'} aria-hidden />
          {sede === null ? 'Sede' : aberta ? 'Sede aberta' : 'Sede fechada'}
        </CardTitle>
        <CardDescription>
          <FraseSede sede={sede} />
        </CardDescription>
        <CardAction>
          <Button variant="link" size="sm" asChild>
            <Link to="/membro/sede">Ver todos</Link>
          </Button>
        </CardAction>
      </CardHeader>
      <CardContent className="flex flex-col gap-4">
        <Carregavel
          carga={carga}
          esqueleto={<Skeleton className="h-14 rounded-2xl" />}
          vazio={{ titulo: aberta ? 'Ninguém lá agora' : 'Ninguém na sede' }}
          ehVazio={(d) => d.length === 0}
        >
          {(lista) => (
            <div className="flex flex-wrap items-center gap-3">
              {lista.slice(0, 6).map((p) => (
                <div key={p.membroId} className="flex w-14 shrink-0 flex-col items-center gap-1">
                  <AvatarMembro nome={p.nome} membroId={p.membroId} className="size-12" />
                  <span className="w-full truncate text-center text-[11px] text-muted-foreground">{p.nome.split(' ')[0]}</span>
                </div>
              ))}
              {lista.length > 6 && (
                <span className="flex size-12 shrink-0 items-center justify-center rounded-full bg-secondary text-sm font-semibold text-secondary-foreground">
                  +{lista.length - 6}
                </span>
              )}
            </div>
          )}
        </Carregavel>
        {comBotao &&
          (aberta || sede === null ? (
            <Button size="lg" variant={naSede ? 'outline' : 'default'} onClick={() => void alternar()} disabled={enviando || naSede === null}>
              {naSede ? <MapPinOffIcon data-icon="inline-start" /> : <MapPinIcon data-icon="inline-start" />}
              {naSede ? 'Saí da sede' : 'Estou na sede'}
            </Button>
          ) : (
            <Button size="lg" onClick={() => void abrir()} disabled={enviando}>
              <DoorOpenIcon data-icon="inline-start" /> Abri a sede
            </Button>
          ))}
      </CardContent>
    </Card>
  )
}

function CartaoHorasPorDia({
  semana,
  progresso,
  porDia,
  altura,
}: {
  semana: string
  progresso: Carga<ProgressoSemana>
  porDia: Carga<HorasDoDia[]>
  altura?: number
}) {
  const hojeData = hoje()
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-lg">Horas por dia</CardTitle>
        <CardDescription>{rotuloSemana(semana)}</CardDescription>
        {progresso.status === 'conteudo' && (
          <CardAction>
            <PilulaSituacao situacao={situacaoDaSemana(progresso.dados)} />
          </CardAction>
        )}
      </CardHeader>
      <CardContent>
        <Carregavel
          carga={porDia}
          esqueleto={<Skeleton className="h-48 rounded-2xl" />}
          vazio={{ titulo: 'Nenhuma hora nesta semana', descricao: 'Use o cronômetro ou lance horas na aba Registros.' }}
          ehVazio={(d) => d.every((x) => x.horasTotal === 0)}
        >
          {(dias) => (
            <GraficoColunas
              altura={altura}
              dias={dias.map((d, i) => ({
                rotulo: diasCurtos[i],
                sede: d.horasSede,
                online: Math.max(0, d.horasTotal - d.horasSede),
                ativo: d.dia === hojeData,
                balao: d.dia === hojeData ? 'Hoje' : undefined,
              }))}
            />
          )}
        </Carregavel>
      </CardContent>
    </Card>
  )
}

// Mini pódio da EJ (3 primeiros: a lista inteira fica na página Ranking) e a posição de quem está logado, com o link para a página Ranking.
function CartaoRanking({ posicao, podio, euId }: { posicao: Carga<PosicaoRanking | null>; podio: Carga<PodioDoMes>; euId: string }) {
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-lg">Ranking do mês</CardTitle>
        <CardDescription>{rotuloMes(mesDoRanking())} · por horas totais</CardDescription>
        <CardAction>
          <Button asChild variant="outline" size="sm">
            <Link to="/membro/ranking">Ver ranking</Link>
          </Button>
        </CardAction>
      </CardHeader>
      <CardContent className="flex flex-col gap-3">
        <Carregavel carga={podio} esqueleto={<Skeleton className="h-32 rounded-2xl" />}>
          {(p) => <ListaPodio linhas={p.ej.slice(0, 3)} destaqueId={euId} />}
        </Carregavel>
        <Carregavel carga={posicao} esqueleto={<Skeleton className="h-10 rounded-2xl" />}>
          {(p) => (
            <p className="flex items-center gap-2 rounded-2xl bg-muted px-4 py-3 text-sm font-medium">
              <TrophyIcon className="size-4 shrink-0 text-primary" /> {frasePosicao(p, 'ej')}
            </p>
          )}
        </Carregavel>
      </CardContent>
    </Card>
  )
}

// Total do mês no estilo "pico" (25/11): o número grande e a linha semana a semana, com a melhor semana marcada.
// Só as semanas que já começaram: as futuras (0h) fariam a linha despencar no fim.
function CartaoHorasNoMes() {
  const mes = mesAtual()
  const carga = useCarregar(() => progressoDoMes(mes), [mes])
  return (
    <Carregavel carga={carga} esqueleto={<Skeleton className="h-72 rounded-[24px]" />}>
      {(semanas) => {
        const ate = semanas.filter((s) => s.semana <= semanaAtual())
        const total = ate.reduce((soma, s) => soma + s.horasTotal, 0)
        const sede = ate.reduce((soma, s) => soma + s.horasSede, 0)
        return (
          <CartaoPico
            titulo="Horas no mês"
            descricao={`${rotuloMes(mes)} · semana a semana`}
            valor={total}
            formatar={formatarHoras}
            pontos={ate.map((s) => ({ rotulo: diaMes(s.semana), valor: s.horasTotal }))}
            formatarPonto={formatarHoras}
            legenda={`${formatarHoras(sede)} na sede e ${formatarHoras(Math.max(0, total - sede))} online`}
          />
        )
      }}
    </Carregavel>
  )
}

// Variação em horas contra a semana anterior, para a pílula do KPI.
function variacao(atual: number, anterior?: number) {
  if (anterior === undefined) return undefined
  const dif = atual - anterior
  return { texto: `${formatarHoras(Math.abs(dif))} vs. anterior`, positiva: dif >= 0 }
}

function frasePara(valor: number, meta: number, nome: string): string {
  if (meta === 0) return `Sem exigência de ${nome} nesta semana`
  if (valor >= meta) return `Meta de ${nome} batida`
  return `Faltam ${formatarHoras(meta - valor)} para a meta de ${nome}`
}

function pctDaMeta(valor: number, meta: number): string {
  return meta > 0 ? `${Math.min(100, Math.round((valor / meta) * 100))}% da meta` : 'Não exigida'
}

function InicioMembro() {
  const { eu } = useSessao()
  const ehDesktop = useEhDesktop()
  const [semana, setSemana] = useState(semanaAtual())
  const [versao, setVersao] = useState(0)
  const progresso = useCarregar(() => progressoDaSemana(semana), [semana, versao])
  const anterior = useCarregar(() => progressoDaSemana(somarDias(semana, -7)), [semana, versao])
  const porDia = useCarregar(() => horasPorDia(semana), [semana, versao])
  const posicao = useCarregar(() => minhaPosicaoNoRanking(mesDoRanking()), [versao])
  const podio = useCarregar(() => podioDoMes(mesDoRanking()), [versao])
  const ehAtual = semana === semanaAtual()
  const tempo = <BarrasDeTempo progresso={progresso.status === 'conteudo' && ehAtual ? progresso.dados : undefined} />
  const cronometro = <CartaoCronometro preencher={ehDesktop} onMudou={() => setVersao((v) => v + 1)} />

  // Computador: dashboard no estilo da Visão geral do RH.
  if (ehDesktop) {
    const kpiEsqueleto = <Skeleton className="h-40 rounded-[24px]" />
    const ant = anterior.status === 'conteudo' ? anterior.dados : undefined
    return (
      <>
        <div className="flex flex-wrap items-center justify-between gap-3">
          <p className="flex items-center gap-2 text-sm text-muted-foreground">
            Semana de <strong className="text-foreground">{rotuloSemana(semana)}</strong>
            {progresso.status === 'conteudo' && <PilulaSituacao situacao={situacaoDaSemana(progresso.dados)} />}
          </p>
          {!ehAtual && (
            <Button variant="outline" size="sm" onClick={() => setSemana(semanaAtual())}>
              Voltar para a semana atual
            </Button>
          )}
        </div>

        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2 xl:grid-cols-3">
          <Carregavel carga={progresso} esqueleto={kpiEsqueleto}>
            {(p) => (
              <KpiCard
                titulo="Horas na sede"
                valor={
                  <>
                    <Horas valor={p.horasSede} />
                    {p.metaSede > 0 && <span className="text-lg font-semibold text-muted-foreground"> / {formatarHoras(p.metaSede)}</span>}
                  </>
                }
                variacao={variacao(p.horasSede, ant?.horasSede)}
                comparacao={frasePara(p.horasSede, p.metaSede, 'sede')}
                linhas={[
                  { icone: BuildingIcon, texto: pctDaMeta(p.horasSede, p.metaSede) },
                  { icone: LaptopIcon, texto: 'Online não compensa a sede' },
                ]}
              />
            )}
          </Carregavel>
          <Carregavel carga={progresso} esqueleto={kpiEsqueleto}>
            {(p) => (
              <KpiCard
                titulo="Horas no total"
                valor={
                  <>
                    <Horas valor={p.horasTotal} />
                    <span className="text-lg font-semibold text-muted-foreground"> / {formatarHoras(p.metaTotal)}</span>
                  </>
                }
                variacao={variacao(p.horasTotal, ant?.horasTotal)}
                comparacao={frasePara(p.horasTotal, p.metaTotal, 'total')}
                linhas={[
                  { icone: SigmaIcon, texto: pctDaMeta(p.horasTotal, p.metaTotal) },
                  { icone: LaptopIcon, texto: `${formatarHoras(Math.max(0, p.horasTotal - p.horasSede))} online` },
                ]}
              />
            )}
          </Carregavel>
          {/* Ranking no topo (pedido do Victor em 25/11): o mini pódio já traz a posição de quem está logado. */}
          <div className="lg:col-span-2 xl:col-span-1">
            <CartaoRanking posicao={posicao} podio={podio} euId={eu.id} />
          </div>
        </div>

        <div className="grid grid-cols-1 gap-4 xl:grid-cols-[1fr_400px]">
          <CartaoHorasPorDia semana={semana} progresso={progresso} porDia={porDia} altura={220} />
          {cronometro}
        </div>

        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          <GradeDoMes selecionada={semana} onSelecionar={setSemana} dica="Clique numa semana para ver os números dela acima." />
          <CartaoHorasNoMes />
          {temSede ? tempo : <div className="lg:col-span-2">{tempo}</div>}
          {temSede && <CartaoSede comBotao={false} />}
        </div>
      </>
    )
  }

  // Celular: cartões empilhados, com o ranking no topo (pedido do Victor em 25/11). No tablet, em duas colunas.
  return (
    <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
      <CartaoRanking posicao={posicao} podio={podio} euId={eu.id} />
      <Carregavel carga={progresso} esqueleto={<Skeleton className="h-64 rounded-[24px]" />}>
        {(p) => (
          <div className="flex flex-col gap-2">
            <CartaoSemana progresso={p} />
            {!ehAtual && (
              <Button variant="link" size="sm" className="self-center" onClick={() => setSemana(semanaAtual())}>
                Voltar para a semana atual
              </Button>
            )}
          </div>
        )}
      </Carregavel>
      {cronometro}
      <CartaoHorasPorDia semana={semana} progresso={progresso} porDia={porDia} />
      <GradeDoMes selecionada={semana} onSelecionar={setSemana} dica="Toque numa semana para ver o detalhe dela no cartão acima." />
      <CartaoHorasNoMes />
      {tempo}
      {temSede && (
        <div className="md:col-span-2">
          <CartaoSede />
        </div>
      )}
    </div>
  )
}

export default InicioMembro
