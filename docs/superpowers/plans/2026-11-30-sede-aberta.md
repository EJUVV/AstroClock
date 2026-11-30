# Sede aberta ou fechada — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** separar o estado da sede (aberta/fechada, por quem e quando) da presença das pessoas.

**Architecture:** tabela `aberturas_sede` lida só por funções `security definer`; `marcar_na_sede` exige sede aberta; `desmarcar_na_sede` devolve se era a última pessoa; a tarefa da meia-noite fecha aberturas esquecidas. Site com diálogos "Foi você que abriu?" e "Você trancou a sede?".

**Tech Stack:** Supabase Postgres (RLS, pg_cron), React + TypeScript.

**Spec:** `docs/superpowers/specs/2026-11-30-sede-aberta-design.md`

## Global Constraints

- Migração nova `supabase/migrations/20261130120000_sede_aberta.sql`; não editar as aplicadas.
- Erros com `errcode = 'P0002'`: "A sede já está aberta (por <nome> às <HH:MM>)", "A sede já está fechada", "A sede está fechada".
- "Hoje" e meia-noite em `America/Sao_Paulo` (reusar `public.inicio_de_hoje()`).
- Telas não importam `supabase`; versão falsa em `// FALSO:`.

## Review Focus

- Duas pessoas apertando "Abri a sede" ao mesmo tempo → uma abre, a outra recebe "já está aberta".
- Sede aberta ontem e esquecida, hoje alguém abre → a de ontem é fechada antes (na meia-noite seguinte), a nova abre.
- Última pessoa sai e responde "não" → sede continua aberta e vazia; a lista mostra "Ninguém lá agora".
- Pessoa marcada e a sede é fechada por outra → presença dela fecha; o botão dela volta a "Estou na sede".
- Conta sem cadastro → `situacao_da_sede` sem linha / erro ao abrir.

---

### Task 1: Banco

**Files:** Create `supabase/migrations/20261130120000_sede_aberta.sql`, `supabase/testes/teste-sede-aberta.sql`; Modify `supabase/testes/teste-presenca.sql` (abrir a sede antes de marcar).

**Interfaces — Produces:** `situacao_da_sede() → table(aberta boolean, aberta_por_nome text, aberta_em timestamptz, fechada_por_nome text, fechada_em timestamptz)`; `abrir_sede() → void`; `fechar_sede() → void`; `desmarcar_na_sede() → boolean`; `marcar_na_sede()` exige sede aberta.

- [ ] Teste (padrão zz do `teste-presenca.sql`): abrir → aberta, quem abriu presente; abrir de novo → `'P0002:%já está aberta%'`; Beto marca → ok; Ana desmarca → false (Beto ainda lá); Beto desmarca → true; sede continua aberta; fechar sem estar marcado (Caio) → fechada, `fechada_por_nome = 'zz Caio'`; marcar com sede fechada → `'P0002:%está fechada%'`; fechar de novo → `'P0002:%já está fechada%'`; fechar com pessoas marcadas fecha as presenças; abertura de ontem esquecida → `situacao_da_sede` diz fechada? (não: a de ontem não conta como aberta hoje → `aberta = false`), `encerrar_presencas_de_ontem` fecha com `fechada_em` = meia-noite; ninguém lê `aberturas_sede` direto; conta sem cadastro não abre.
- [ ] Ensaio (`begin; teste; rollback;`) → falha.
- [ ] Migração; `teste-presenca.sql` abre a sede antes de marcar.
- [ ] Ensaio migração + `teste-sede-aberta`, `teste-presenca`, `teste` → OK.
- [ ] Commit `feat: sede aberta ou fechada no banco`.

### Task 2: Site

**Files:** Modify `src/compartilhado/api/presenca.ts`, `presenca-falso.ts`, `dados-falsos.ts` (estado falso da sede), `tipos.ts` (`SituacaoSede`), `tipos-banco.ts` (à mão), `src/membro/usePresenca.tsx`, `src/membro/SedeMembro.tsx`, `src/membro/InicioMembro.tsx` (`CartaoSede`), `docs/arquitetura.md`, `docs/regras-de-negocio.md` (seção 13).

**Interfaces — Produces:** `situacaoDaSede(): Promise<SituacaoSede>` (`{ aberta, abertaPor, abertaEm, fechadaPor, fechadaEm }`), `abrirSede(): Promise<void>`, `fecharSede(): Promise<void>`, `desmarcarNaSede(): Promise<boolean>`.

- [ ] api real/falsa e tipos.
- [ ] `usePresenca`: estado `sede`; `alternar` abre o diálogo certo (`ConfirmDialog` existente); `abrir`/`fechar` expostos; recarrega a situação junto com a presença.
- [ ] Telas: estado 🟢/🔴 com quem/quando, botões "Abri a sede"/"Fechei a sede", "Ninguém lá agora"; texto da meia-noite corrigido.
- [ ] `npm run lint` sem erro novo, `npm run build`, demonstração (abrir, entrar, sair por último dizendo "não", fechar).
- [ ] Commit `feat: sede aberta ou fechada no site`.
