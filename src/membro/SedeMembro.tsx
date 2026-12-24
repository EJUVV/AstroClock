import { useLocation } from 'react-router-dom'
import { DoorClosedIcon, DoorOpenIcon, MapPinIcon, MapPinOffIcon } from 'lucide-react'
import { toast } from 'sonner'
import { fecharSede, quemEstaNaSede, situacaoDaSede } from '@/compartilhado/api/presenca'
import { horaDe } from '@/compartilhado/datas'
import { AvatarMembro } from '@/compartilhado/ui/AvatarMembro'
import { MarcaSelo } from '@/compartilhado/ui/SeloMembro'
import { Carregavel, useCarregar } from '@/compartilhado/ui/demo'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/compartilhado/ui/shadcn/card'
import { Skeleton } from '@/compartilhado/ui/shadcn/skeleton'
import { EtiquetaSetor } from '@/compartilhado/ui/EtiquetaSetor'
import { useAcaoDaNotificacao } from '@/compartilhado/ui/useAcaoDaNotificacao'
import { FraseSede } from './FraseSede'
import { usePresenca } from './usePresenca'

function SedeMembro() {
  const { naSede, sede, enviando, alternar, abrir, fechar, atualizar } = usePresenca()
  // Botão "Fechei" do aviso de sede vazia (?acao=fechar-sede). O aviso pode ser antigo: confere no banco.
  useAcaoDaNotificacao('fechar-sede', async () => {
    try {
      if (!(await situacaoDaSede()).aberta) {
        toast('A sede já está fechada')
        return
      }
      await fecharSede()
      toast.success('Sede fechada')
    } finally {
      atualizar()
    }
  })
  const carga = useCarregar(() => quemEstaNaSede(), [naSede, sede?.aberta], 60_000)
  const aberta = sede?.aberta ?? false
  // No painel do RH, o topo já mostra o título em todos os tamanhos de tela.
  const noPainelRH = useLocation().pathname.startsWith('/rh')

  return (
    <>
      <div className={noPainelRH ? 'hidden' : 'lg:hidden'}>
        <h1 className="text-2xl font-bold tracking-tight">Sede</h1>
        <p className="text-sm text-muted-foreground">Veja quem está lá agora e avise quando você chegar.</p>
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[380px_1fr] lg:items-start">
      <section className="cartao-roxo relative overflow-hidden rounded-[24px] p-5">
        <div className="pointer-events-none absolute -top-16 -right-12 size-48 rounded-full border-[22px] border-white/10" />
        <div className="relative flex flex-col gap-4">
          <div>
            <p className="flex items-center gap-2 text-2xl font-bold">
              <span className={aberta ? 'size-3 rounded-full bg-emerald-400' : 'size-3 rounded-full bg-red-400'} aria-hidden />
              {sede === null ? '...' : aberta ? 'Sede aberta' : 'Sede fechada'}
            </p>
            <p className="text-sm text-white/80">
              <FraseSede sede={sede} />
              {aberta && naSede !== null && <> · você está {naSede ? 'lá' : 'fora'}</>}
            </p>
          </div>
          {/* sede === null: ainda carregando, ou o banco sem a sede_aberta (só a presença funciona). */}
          {aberta || sede === null ? (
            <div className="flex flex-col gap-2 sm:flex-row">
              <button
                type="button"
                onClick={() => void alternar()}
                disabled={enviando || naSede === null}
                className="flex h-12 items-center sm:flex-1 justify-center gap-2 rounded-full bg-white text-sm font-bold text-[#5B3FD9] shadow-md transition-transform active:scale-95 disabled:opacity-60"
              >
                {naSede ? <MapPinOffIcon className="size-4" /> : <MapPinIcon className="size-4" />}
                {naSede ? 'Saí da sede' : 'Estou na sede'}
              </button>
              <button
                type="button"
                onClick={() => void fechar()}
                disabled={enviando || sede === null}
                className="flex h-12 items-center sm:flex-1 justify-center gap-2 rounded-full border border-white/60 text-sm font-bold text-white transition-transform active:scale-95 disabled:opacity-60"
              >
                <DoorClosedIcon className="size-4" /> Fechei a sede
              </button>
            </div>
          ) : (
            <button
              type="button"
              onClick={() => void abrir()}
              disabled={enviando || sede === null}
              className="flex h-12 items-center justify-center gap-2 rounded-full bg-white text-sm font-bold text-[#5B3FD9] shadow-md transition-transform active:scale-95 disabled:opacity-60"
            >
              <DoorOpenIcon className="size-4" /> Abri a sede
            </button>
          )}
          <p className="text-xs text-white/80">Quem tem a chave abre e tranca. Isto não registra horas: para contar na meta, use o cronômetro ou lance as horas.</p>
        </div>
      </section>

      <Card>
        <CardHeader>
          <CardTitle className="text-lg">Quem está na sede agora</CardTitle>
          {carga.status === 'conteudo' && (
            <CardDescription>
              {carga.dados.length} {carga.dados.length === 1 ? 'pessoa' : 'pessoas'}
            </CardDescription>
          )}
        </CardHeader>
        <CardContent>
          <Carregavel
            carga={carga}
            esqueleto={
              <div className="flex flex-col gap-3">
                {[0, 1, 2].map((i) => (
                  <Skeleton key={i} className="h-14 rounded-2xl" />
                ))}
              </div>
            }
            vazio={
              aberta
                ? { titulo: 'Ninguém lá agora', descricao: 'A sede está aberta, mas ninguém marcou presença.' }
                : { titulo: 'Sede fechada', descricao: 'Quando alguém abrir, aparece aqui.' }
            }
            ehVazio={(d) => d.length === 0}
          >
            {(lista) => (
              <div className="flex flex-col gap-4">
                <div className="flex items-center -space-x-3">
                  {lista.slice(0, 7).map((p) => (
                    <AvatarMembro key={p.membroId} nome={p.nome} membroId={p.membroId} className="size-11 ring-3 ring-card" />
                  ))}
                  {lista.length > 7 && (
                    <span className="flex size-11 items-center justify-center rounded-full bg-secondary text-sm font-semibold text-secondary-foreground ring-3 ring-card">
                      +{lista.length - 7}
                    </span>
                  )}
                </div>
                <ul className="flex flex-col divide-y">
                  {lista.map((p) => (
                    <li key={p.membroId} className="flex items-center gap-3 py-3">
                      <AvatarMembro nome={p.nome} membroId={p.membroId} />
                      <div className="min-w-0 flex-1">
                        <p className="truncate font-semibold">{p.nome}</p>
                        <MarcaSelo membroId={p.membroId} className="mb-0.5" />
                        <EtiquetaSetor setor={p.setor} className="max-w-full text-xs text-muted-foreground" />
                      </div>
                      <span className="rounded-full bg-muted px-2.5 py-1 text-xs font-medium text-muted-foreground">
                        desde {horaDe(p.desde)}
                      </span>
                    </li>
                  ))}
                </ul>
              </div>
            )}
          </Carregavel>
        </CardContent>
      </Card>

      </div>

      <p className="text-sm text-muted-foreground">Esqueceu de avisar que saiu, ou a sede ficou aberta? O sistema desmarca e fecha sozinho à meia-noite.</p>
    </>
  )
}

export default SedeMembro
