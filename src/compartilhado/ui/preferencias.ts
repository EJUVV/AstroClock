import { useEffect, useState, useSyncExternalStore } from 'react'
import { minhaFotoDoGoogle } from '@/compartilhado/api/auth'
import { useFotoDoMembro } from '@/compartilhado/ui/fotos'

// Preferências da pessoa guardadas neste aparelho (localStorage), e a foto de perfil (no banco).
const EVENTO = 'preferencias-mudou'

function ler(chave: string): string | null {
  try {
    return localStorage.getItem(chave)
  } catch {
    return null
  }
}

// Devolve false se o navegador não deixou gravar (aba anônima, espaço cheio): quem chamou avisa a pessoa.
function gravar(chave: string, valor: string | null): boolean {
  let gravou = true
  try {
    if (valor === null) localStorage.removeItem(chave)
    else localStorage.setItem(chave, valor)
  } catch {
    gravou = false
  }
  window.dispatchEvent(new Event(EVENTO))
  return gravou
}

function assinar(aviso: () => void) {
  window.addEventListener(EVENTO, aviso)
  window.addEventListener('storage', aviso)
  return () => {
    window.removeEventListener(EVENTO, aviso)
    window.removeEventListener('storage', aviso)
  }
}

// ---- Foto de perfil ----
// Por padrão, a foto da conta Google (regras-de-negocio.md, seção dos selos). A pessoa pode escolher
// outra nas Configurações: ela fica no banco e todos veem (G14; ver ui/fotos.ts e api/fotos.ts).

// Lida uma vez por carregamento da página: não muda enquanto a pessoa está logada. Serve de reserva
// enquanto as fotos de todos ainda não chegaram.
let fotoDoGoogle: Promise<string | null> | null = null

export function useFotoDoGoogle(): string | null {
  const [foto, setFoto] = useState<string | null>(null)
  useEffect(() => {
    let ativo = true
    fotoDoGoogle ??= minhaFotoDoGoogle().catch(() => null)
    void fotoDoGoogle.then((f) => ativo && setFoto(f))
    return () => {
      ativo = false
    }
  }, [])
  return foto
}

// A foto que aparece no meu avatar: a do banco (escolhida ou do Google), senão a do Google desta sessão.
export function useMinhaFoto(membroId: string): string | null {
  const doBanco = useFotoDoMembro(membroId)
  const doGoogle = useFotoDoGoogle()
  return doBanco?.url ?? doGoogle
}

// A foto escolhida antes da G14 ficava só neste navegador: descartada (decisão do Victor em 29/11).
try {
  for (const chave of Object.keys(localStorage)) if (chave.startsWith('fotoPerfil:')) localStorage.removeItem(chave)
} catch {
  // sem acesso ao localStorage: nada a limpar
}

// ---- Fundo animado de estrelas ----
export function useFundoAnimado(): boolean {
  return useSyncExternalStore(assinar, () => ler('fundoAnimado') !== 'desligado', () => true)
}

export function definirFundoAnimado(ligado: boolean) {
  gravar('fundoAnimado', ligado ? null : 'desligado')
}
