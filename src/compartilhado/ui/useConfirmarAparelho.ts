import { useEffect } from 'react'
import { loginFalso } from '@/compartilhado/api/auth'
import { confirmarNesteAparelho, estadoNesteAparelho } from '@/compartilhado/api/notificacoes'
import { temNotificacoes } from '@/compartilhado/recursos'

// Uma vez por carregamento da página: entrar no site sempre recarrega (login pelo Google, sair da conta).
let confirmado = false

// Ao entrar no painel: se este aparelho já está ativado, a inscrição passa a ser de quem está logado agora
// (outra pessoa pode ter usado o navegador e a sessão dela ter acabado sem sair()). Erros são ignorados.
export function useConfirmarAparelho(): void {
  useEffect(() => {
    if (loginFalso || !temNotificacoes || confirmado) return
    confirmado = true
    estadoNesteAparelho()
      .then((estado) => (estado === 'ativado' ? confirmarNesteAparelho() : undefined))
      .catch(() => {})
  }, [])
}
