import { loginFalso } from './api/auth.ts'

// Partes do piloto que ainda não estão no banco: no login real ficam escondidas, para ninguém ver
// dados de demonstração (decidido pelo Victor em 27/11/2026, para começar o P0 em 30/11). Na
// demonstração (VITE_LOGIN_FALSO=true) continuam aparecendo. Quando a parte ficar real, troque
// por `true` e apague a linha.
export const temSede = true // presença na sede: real desde 27/11/2026 (B13 e G9)
export const temRequerimentos = true // requerimentos: real desde 27/11/2026 (B8, G7 e J7)
// notificações: no login real, só onde VITE_NOTIFICACOES=true (site de teste, no horas-dev). Virar
// `true` depois de aplicar a notificacoes_base no horas-prod e pôr a chave pública na produção.
export const temNotificacoes = loginFalso || import.meta.env.VITE_NOTIFICACOES === 'true'
// horas de cada membro ao abrir um setor no ranking: a função horas_dos_membros_do_setor só está no
// horas-dev (24/12/2026). No login real, aparece só no site ligado a ele. Virar `true` depois de
// aplicar a migração 20261217120000_horas_dos_membros_do_setor no horas-prod.
export const temHorasPorSetor =
  loginFalso || String(import.meta.env.VITE_SUPABASE_URL ?? '').includes('cwvnzzqpqohvqjzigalu')
