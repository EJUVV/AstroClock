import { useEffect, useState } from 'react'
import { BellIcon, CheckIcon, RotateCwIcon } from 'lucide-react'
import { toast } from 'sonner'
import {
  ativarNesteAparelho,
  estadoNesteAparelho,
  ligarNotificacao,
  minhasNotificacoes,
} from '@/compartilhado/api/notificacoes'
import type { EstadoAparelho, PreferenciaNotificacao, TipoNotificacao } from '@/compartilhado/tipos'
import { BotaoInstalarApp } from '@/compartilhado/ui/instalarApp'
import { Button } from '@/compartilhado/ui/shadcn/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/compartilhado/ui/shadcn/card'
import { Switch } from '@/compartilhado/ui/shadcn/switch'
import { cn } from '@/compartilhado/ui/utils'

// Nome de cada aviso na tela.
const NOMES: Partial<Record<TipoNotificacao, string>> = {
  sede_aberta: 'Sede aberta',
  sede_fechada: 'Sede fechada',
  sede_vazia: 'Sede vazia há 2h',
  cronometro_ligado: 'Cronômetro ligado',
  cronometro_limite: 'Cronômetro perto do limite',
  lembrete_meta: 'Lembrete de meta',
  podio: 'Entrada no pódio',
  requerimento_respondido: 'Requerimento respondido',
  requerimento_novo: 'Novo requerimento',
  cronometro_revisao: 'Cronômetro para revisar',
}

const TEXTO_APARELHO: Record<EstadoAparelho, string> = {
  'sem-suporte': 'Disponível no app publicado',
  'precisa-instalar': 'No iPhone, instale o app pela Tela de Início',
  bloqueado: 'Notificações bloqueadas no navegador: libere nas configurações do site',
  desativado: 'Os avisos chegam neste aparelho mesmo com o app fechado.',
  ativado: 'Ativadas neste aparelho',
}

export function CartaoNotificacoes() {
  const [aparelho, setAparelho] = useState<EstadoAparelho | null>(null)
  const [ativando, setAtivando] = useState(false)
  const [preferencias, setPreferencias] = useState<PreferenciaNotificacao[] | null>(null)
  const [erro, setErro] = useState('')
  const [tentativa, setTentativa] = useState(0)

  // A inscrição deste aparelho passa a ser de quem está logado ao entrar no painel (useConfirmarAparelho).
  useEffect(() => {
    estadoNesteAparelho()
      .then(setAparelho)
      .catch(() => setAparelho('desativado'))
  }, [])

  useEffect(() => {
    let ativo = true
    minhasNotificacoes()
      .then((p) => ativo && setPreferencias(p))
      .catch((e: Error) => ativo && setErro(e.message))
    return () => {
      ativo = false
    }
  }, [tentativa])

  function tentarDeNovo() {
    setErro('')
    setPreferencias(null)
    setTentativa((t) => t + 1)
  }

  async function ativar() {
    setAtivando(true)
    try {
      await ativarNesteAparelho()
      setAparelho('ativado')
      toast.success('Notificações ativadas neste aparelho')
    } catch (e) {
      toast.error((e as Error).message)
      // A pessoa pode ter bloqueado no pedido de permissão: a linha passa a explicar isso.
      setAparelho(await estadoNesteAparelho().catch((): EstadoAparelho => 'desativado'))
    } finally {
      setAtivando(false)
    }
  }

  // Muda na hora; se o banco recusar, volta como estava.
  async function alternar(tipo: TipoNotificacao, ligada: boolean) {
    const marcar = (valor: boolean) =>
      setPreferencias((atuais) => atuais?.map((p) => (p.tipo === tipo ? { ...p, ligada: valor } : p)) ?? null)
    marcar(ligada)
    try {
      await ligarNotificacao(tipo, ligada)
    } catch (e) {
      marcar(!ligada)
      toast.error((e as Error).message)
    }
  }

  const todas = preferencias?.find((p) => p.tipo === 'todas')
  const avisos = preferencias?.filter((p) => p.tipo !== 'todas') ?? []

  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-lg">Notificações</CardTitle>
        <CardDescription>
          Avisos no celular ou no computador. A escolha dos avisos vale para todos os seus aparelhos.
        </CardDescription>
      </CardHeader>
      <CardContent className="flex flex-col gap-4">
        <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2">
          <div className="min-w-0">
            <p className="font-semibold">Ativar neste aparelho</p>
            <p className="text-sm text-muted-foreground">{aparelho ? TEXTO_APARELHO[aparelho] : 'Verificando este aparelho...'}</p>
          </div>
          {aparelho === 'desativado' && (
            <Button onClick={() => void ativar()} disabled={ativando}>
              <BellIcon />
              {ativando ? 'Ativando...' : 'Ativar'}
            </Button>
          )}
          {aparelho === 'precisa-instalar' && <BotaoInstalarApp className="border" />}
          {aparelho === 'ativado' && <CheckIcon className="size-5 text-sucesso" aria-hidden />}
        </div>

        {erro ? (
          <div className="flex flex-wrap items-center justify-between gap-2 border-t pt-4">
            <p className="text-sm text-perigo">{erro}</p>
            <Button variant="outline" size="sm" onClick={tentarDeNovo}>
              <RotateCwIcon />
              Tentar novamente
            </Button>
          </div>
        ) : !preferencias ? (
          <p className="border-t pt-4 text-sm text-muted-foreground">Carregando suas escolhas...</p>
        ) : !todas ? (
          <p className="border-t pt-4 text-sm text-muted-foreground">Nenhum aviso disponível para você.</p>
        ) : (
          <>
            <div className="flex items-center justify-between gap-4 border-t pt-4">
              <label htmlFor="notificacao-todas" className="min-w-0">
                <span className="block font-semibold">Receber notificações</span>
                <span className="block text-sm text-muted-foreground">Desligado, nenhum aviso chega.</span>
              </label>
              <Switch id="notificacao-todas" checked={todas.ligada} onCheckedChange={(v) => void alternar('todas', v)} />
            </div>
            {avisos.length > 0 && (
              <div className="flex flex-col gap-3 pl-4">
                {avisos.map((p) => (
                  <div key={p.tipo} className="flex items-center justify-between gap-4">
                    <label
                      htmlFor={`notificacao-${p.tipo}`}
                      className={cn('min-w-0 text-sm font-medium', !todas.ligada && 'text-muted-foreground')}
                    >
                      {NOMES[p.tipo] ?? p.tipo}
                    </label>
                    <Switch
                      id={`notificacao-${p.tipo}`}
                      checked={p.ligada}
                      disabled={!todas.ligada}
                      onCheckedChange={(v) => void alternar(p.tipo, v)}
                    />
                  </div>
                ))}
              </div>
            )}
          </>
        )}
      </CardContent>
    </Card>
  )
}
