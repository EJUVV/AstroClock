import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'
import { MapPinIcon, MapPinOffIcon } from 'lucide-react'
import { toast } from 'sonner'
import { abrirSede, desmarcarNaSede, estouNaSede, fecharSede, marcarNaSede, situacaoDaSede } from '@/compartilhado/api/presenca'
import { temSede } from '@/compartilhado/recursos'
import type { SituacaoSede } from '@/compartilhado/tipos'
import { ConfirmDialog } from '@/compartilhado/ui/ConfirmDialog'
import { Button } from '@/compartilhado/ui/shadcn/button'

interface Presenca {
  naSede: boolean | null
  sede: SituacaoSede | null // aberta ou fechada, por quem e quando (seção 13)
  enviando: boolean
  // "Estou na sede" / "Saí da sede". Com a sede fechada, pergunta se foi a pessoa que abriu;
  // se era a última a sair, pergunta se ela trancou.
  alternar: () => Promise<void>
  abrir: () => Promise<void>
  fechar: () => Promise<void>
  // Lê de novo no banco (outra aba, virada do dia ou outra pessoa abriu/fechou a sede).
  atualizar: () => void
}

const ContextoPresenca = createContext<Presenca | null>(null)

// Presença na sede em tempo real: não registra horas, só avisa os outros membros.
// Fica num contexto para o botão do topo, o Início e a aba Sede mostrarem o mesmo estado.
export function ProvedorPresenca({ children }: { children: ReactNode }) {
  const [naSede, setNaSede] = useState<boolean | null>(null)
  const [sede, setSede] = useState<SituacaoSede | null>(null)
  const [enviando, setEnviando] = useState(false)
  const [perguntarSeAbriu, setPerguntarSeAbriu] = useState(false)
  const [perguntarSeTrancou, setPerguntarSeTrancou] = useState(false)

  const atualizar = useCallback(() => {
    if (!temSede) return
    estouNaSede()
      .then(setNaSede)
      .catch(() => setNaSede(false))
    situacaoDaSede()
      .then(setSede)
      .catch(() => setSede(null))
  }, [])

  // Outra pessoa pode abrir ou fechar a sede: lê de novo a cada minuto e quando a aba volta a aparecer.
  useEffect(() => {
    atualizar()
    const t = setInterval(atualizar, 60_000)
    const aoVoltar = () => {
      if (document.visibilityState === 'visible') atualizar()
    }
    document.addEventListener('visibilitychange', aoVoltar)
    return () => {
      clearInterval(t)
      document.removeEventListener('visibilitychange', aoVoltar)
    }
  }, [atualizar])

  // Envolve uma ação: mostra o erro em português e volta a ler o banco.
  const acao = useCallback(
    async (fazer: () => Promise<void>) => {
      setEnviando(true)
      try {
        await fazer()
      } catch (e) {
        toast.error((e as Error).message)
      } finally {
        setEnviando(false)
        atualizar()
      }
    },
    [atualizar],
  )

  const abrir = useCallback(
    () =>
      acao(async () => {
        await abrirSede()
        toast.success('Sede aberta. Agora todos veem que você está lá')
      }),
    [acao],
  )

  const fechar = useCallback(
    () =>
      acao(async () => {
        await fecharSede()
        toast.success('Sede fechada')
      }),
    [acao],
  )

  const alternar = useCallback(async () => {
    if (naSede) {
      await acao(async () => {
        const eraAUltima = await desmarcarNaSede()
        toast.success('Você saiu da sede')
        if (eraAUltima) setPerguntarSeTrancou(true)
      })
    } else if (sede && !sede.aberta) {
      setPerguntarSeAbriu(true)
    } else {
      await acao(async () => {
        await marcarNaSede()
        toast.success('Agora todos veem que você está na sede')
      })
    }
  }, [naSede, sede, acao])

  return (
    <ContextoPresenca.Provider value={{ naSede, sede, enviando, alternar, abrir, fechar, atualizar }}>
      {children}
      <ConfirmDialog
        aberto={perguntarSeAbriu}
        onAbertoChange={setPerguntarSeAbriu}
        titulo="A sede está fechada"
        descricao="Foi você que abriu a sede agora? Todos vão ver que ela está aberta e que você está lá."
        confirmar="Sim, abri a sede"
        onConfirmar={abrir}
      />
      <ConfirmDialog
        aberto={perguntarSeTrancou}
        onAbertoChange={setPerguntarSeTrancou}
        titulo="Você trancou a sede?"
        descricao="Você era a última pessoa lá. Se trancou, a sede aparece como fechada para todos. Se ela continua aberta (por exemplo, quem abriu foi almoçar), escolha a outra opção."
        confirmar="Sim, fechei a sede"
        cancelar="Não, continua aberta"
        onConfirmar={fechar}
      />
    </ContextoPresenca.Provider>
  )
}

export function usePresenca(): Presenca {
  const presenca = useContext(ContextoPresenca)
  if (!presenca) throw new Error('usePresenca fora de ProvedorPresenca')
  return presenca
}

export function BotaoSedeTopo() {
  const { naSede, enviando, alternar } = usePresenca()
  if (!temSede) return null // presença ainda não é real (recursos.ts)
  return (
    <Button
      variant={naSede ? 'outline' : 'default'}
      onClick={() => void alternar()}
      disabled={enviando || naSede === null}
      aria-label={naSede ? 'Saí da sede' : 'Estou na sede'}
      // No celular o botão vira só o ícone: 48 px (como os da aba Sede) para dar para tocar com o dedo.
      className="max-sm:size-12 max-sm:px-0"
    >
      {naSede ? <MapPinOffIcon data-icon="inline-start" /> : <MapPinIcon data-icon="inline-start" />}
      {/* No celular, só o ícone, para o título do topo caber. */}
      <span className="hidden sm:inline">{naSede ? 'Saí da sede' : 'Estou na sede'}</span>
    </Button>
  )
}
