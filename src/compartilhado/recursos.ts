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
// Site ligado ao horas-dev (site de teste). Para o que está na main, mas ainda não foi para a produção.
const noHorasDev = String(import.meta.env.VITE_SUPABASE_URL ?? '').includes('cwvnzzqpqohvqjzigalu')
// selos de horas: a migração 20261224120000_selos_de_horas só está no horas-dev. Virar `true` depois de
// aplicá-la no horas-prod.
export const temSelos = loginFalso || noHorasDev
// férias: a migração 20261224150000_ferias só está no horas-dev (site de teste). Virar `true` depois de
// aplicá-la no horas-prod.
export const temFerias = loginFalso || noHorasDev
export const temHorasPorSetor = true // horas de cada membro ao abrir um setor: real desde 24/12/2026 (horas-dev e horas-prod)
