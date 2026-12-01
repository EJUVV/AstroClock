import { useEffect, useRef } from 'react'
import { useSearchParams } from 'react-router-dom'
import { toast } from 'sonner'

export type AcaoDaNotificacao = 'parar-cronometro' | 'fechar-sede'

// Botão tocado numa notificação: o sw.js abre a página com ?acao=... (a pessoa já está logada, a rota
// protegida passou). Executa a ação uma vez e tira o parâmetro da URL (replace, sem voltar a ele no
// "voltar" do navegador). Quem chama confere a situação no banco, porque o aviso pode ser antigo.
export function useAcaoDaNotificacao(acao: AcaoDaNotificacao, executar: () => Promise<void>): void {
  const [params, setParams] = useSearchParams()
  const pedida = params.get('acao') === acao
  const executarAtual = useRef(executar)
  const feita = useRef(false)

  useEffect(() => {
    executarAtual.current = executar
  })

  useEffect(() => {
    // Sem o parâmetro, libera para uma próxima ação nesta mesma página.
    if (!pedida) {
      feita.current = false
      return
    }
    if (feita.current) return
    feita.current = true
    setParams(
      (atuais) => {
        const novos = new URLSearchParams(atuais)
        novos.delete('acao')
        return novos
      },
      { replace: true },
    )
    executarAtual.current().catch((e: Error) => toast.error(e.message))
  }, [pedida, setParams])
}
