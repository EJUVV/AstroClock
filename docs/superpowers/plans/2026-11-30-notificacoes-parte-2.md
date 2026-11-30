# Notificações, parte 2 (sede vazia, cronômetro e revisão) — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** sair os avisos 3 (sede vazia há 2h, com **Fechei** e **Continua aberta**), 4 (cronômetro ligado, com **Parar**), 5 (cronômetro perto do limite / foi para revisão) e 10 (cronômetro para revisar), mais os ajustes que a parte 1 deixou para antes dos avisos pessoais.

**Architecture:** sobre a base da parte 1 (fila com chave única, `enfileirar_notificacao`, `chamar_envio`, função `enviar-notificacoes`). Avisos na hora por gatilhos em `registros`; avisos com horário por uma função `avisos_com_horario()` chamada pela tarefa do `pg_cron` que já roda a cada 5 minutos. A fila passa a mandar o `tipo` para o aparelho, e o `sw.js` decide botões e agrupamento pelo tipo. O app executa a ação do botão (`?acao=`) já logado.

**Tech Stack:** Supabase Postgres (`pg_cron`, `pg_net`), Edge Function (Deno, `npm:web-push`), React + TypeScript, Service Worker.

**Spec:** `docs/superpowers/specs/2026-11-30-notificacoes-design.md` (inclui "Parte 2: decisões de 30/11") e a seção 16 do `docs/regras-de-negocio.md`.

## Global Constraints

- Migrações novas: `supabase/migrations/20261130230000_notificacoes_cronometro.sql` (Task 1) e `supabase/migrations/20261130230100_notificacoes_sede_vazia.sql` (Task 2). Não editar as aplicadas (a `notificacoes_base` já está no `horas-dev` e no `horas-prod`).
- Funções `security definer` com `set search_path = ''`; internas sem `execute` para `anon`/`authenticated`; erros das regras com `errcode = 'P0002'`.
- Avisos entram só por `enfileirar_notificacao(p_membro, p_tipo, p_titulo, p_corpo, p_url, p_chave)` (já filtra ativo, aparelho, preferência e chave repetida).
- Primeiro nome = `split_part(btrim(nome), ' ', 1)`. Horas em `America/Sao_Paulo`, formato `HH24:MI`.
- Textos (exatos):
  - 4, ao ligar: título `Cronômetro ligado`, corpo `Desde <HH:MI>`.
  - 4, com 3h: título `Cronômetro ligado há 3h`, corpo `Desde <HH:MI>`.
  - 5, 1h antes do limite: título `Cronômetro perto do limite`, corpo `Seu cronômetro para sozinho em 1h`.
  - 5, foi para revisão: título `Cronômetro em revisão`, corpo `Seu cronômetro parou sozinho e foi para revisão`.
  - 10: título `Cronômetro para revisar`, corpo `Cronômetro de <primeiro nome> parou sozinho e espera revisão`.
  - 3: título `Sede vazia`, corpo `A sede está aberta e ninguém marcou presença há <N>h` (N = 2, 4, 6…).
- Links: 4 e 5 (1h antes) → `/membro`; 5 (revisão) → `/membro/registros`; 10 → `/rh/cronometros`; 3 → perfil `membro` `/membro/sede`, os outros `/rh/sede`.
- Chaves: `cronometro_ligado:<registro>:inicio`, `cronometro_ligado:<registro>:3h`, `cronometro_limite:<registro>:1h`, `cronometro_limite:<registro>:revisao`, `cronometro_revisao:<registro>`, `sede_vazia:<abertura>:<epoch de vazia_desde>:<N>`.
- Quem tem cronômetro (avisos 4 e 5): perfis `membro` e `rh`. Quem revisa (aviso 10): perfil `rh`, quem dirige o RH (`public.dirige_rh(id)`) e `presidente`, ativos, **menos o dono do cronômetro**.
- Ações (`?acao=`): `parar-cronometro`, `fechar-sede`. Botão **Continua aberta** (`continua`) só fecha a notificação.
- Mensagens de commit **sem** `Co-Authored-By`, sem "Generated with" e sem menção a IA (pedido do Victor).
- Telas não importam `supabase`; versão falsa em `*-falso.ts` com `// FALSO:`.

## Review Focus

- Cronômetro parado antes de 3h, ou cancelado → nenhum aviso de 3h / 1h antes; e nenhum aviso repete a cada 5 minutos (teste na Task 1).
- Cronômetro dividido na meia-noite e indo para revisão → um aviso 5 e um aviso 10 por revisor, não um por pedaço (teste na Task 1).
- Pessoa sai e outra entra na sede vazia, depois esvazia de novo → a contagem de 2h recomeça (chave nova) (teste na Task 2).
- Quem abriu a sede foi desativado → nenhum aviso 3; membro desativado → aparelhos apagados (teste na Task 2).
- Tocar em **Parar** / **Fechei** num aviso antigo, quando já não há cronômetro ou a sede já fechou → o app explica, sem erro (conferência na Task 4).

---

### Task 1: Banco — cronômetro (avisos 4, 5 e 10)

**Files:** Create `supabase/migrations/20261130230000_notificacoes_cronometro.sql`, `supabase/testes/teste-notificacoes-cronometro.sql`. Modify `docs/regras-de-negocio.md` (seção 16: coluna "Situação" — 1 e 2 "no ar desde 30/11", 3/4/5/10 "parte 2"; tirar "Por enquanto nenhum aviso sai…"; seção 15: avisos guardados 30 dias), `docs/arquitetura.md` (seção 5).

**Interfaces — Produces:**
- `public.limite_do_cronometro() → interval` (`immutable`, devolve `interval '10 hours'`). `registros_ao_parar_cronometro()` e `encerrar_cronometros_esquecidos()` recriadas usando-a — copiar a **definição mais recente** de cada uma (conferir com `grep` em todas as migrações) e trocar só a constante.
- Gatilho `registros_avisar_cronometro` em `registros`:
  - after insert, origem `cronometro`, `fim` nulo, não cancelado → aviso 4 "ao ligar".
  - after update, `old.precisa_revisao = false` e `new.precisa_revisao = true` → aviso 5 "revisão" para o dono e aviso 10 para cada revisor. As partes criadas na meia-noite nascem por insert e **não** geram aviso.
  - Depois de enfileirar, `chamar_envio()` só se algo entrou (como na parte 1).
- `public.avisos_com_horario() → void` (interna): enfileira 4 "com 3h" (`inicio <= now() - interval '3 hours'`) e 5 "1h antes" (`inicio <= now() - (limite_do_cronometro() - interval '1 hour')`) para cronômetros ligados (`fim` nulo, não cancelados). A Task 2 acrescenta o aviso 3 aqui.
- Tarefa `enviar-notificacoes` passa a rodar `select public.avisos_com_horario(); select public.chamar_envio_se_pendente();` (mesmo nome = atualiza).
- `pegar_para_envio(p_limite int default 100)` devolve também `tipo text` (última coluna): `drop` + `create` com os mesmos grants (só `service_role`).
- `minhas_notificacoes()` recriada: `todas`, `sede_aberta`, `sede_fechada`, `sede_vazia` para todos; + `cronometro_ligado`, `cronometro_limite` para `membro` e `rh`; + `cronometro_revisao` para quem revisa. `ligar_notificacao` aceita os tipos que `minhas_notificacoes` devolve (conferir se ela valida por essa função; se tiver lista própria, atualizar).

- [ ] **Teste** `teste-notificacoes-cronometro.sql` (padrão zz, bloco desfeito, "OK: notificações do cronômetro passou"). Pessoas: Caio (`membro`, aparelho), Rita (`rh`, aparelho), Dora (dirige o RH, aparelho), Pedro (`presidente`, aparelho), Beto (`membro`, sem aparelho). Casos:
  - Caio liga o cronômetro (como `authenticated`) → fila tem `cronometro_ligado` para Caio com `corpo = 'Desde ' || to_char(…, 'HH24:MI')` e chave `…:inicio`.
  - Cronômetro de Caio com `inicio = now() - 3h05` (insert como `postgres`) → `avisos_com_horario()` gera `…:3h`; chamar de novo não gera outro.
  - `inicio = now() - 9h05` → gera `cronometro_limite …:1h` (e o de 3h, se ainda não havia).
  - Cronômetro parado em 2h, ou cancelado → nenhum aviso de 3h/1h.
  - Caio com cronômetro de 12h parado (vai para revisão) → `cronometro_limite …:revisao` para Caio; `cronometro_revisao` para Rita, Dora e Pedro; nada para Beto; só uma linha por pessoa mesmo com o cronômetro atravessando a meia-noite.
  - Rita (rh) com cronômetro em revisão → aviso 10 para Dora e Pedro, **não** para a própria Rita.
  - `encerrar_cronometros_esquecidos()` com um cronômetro de 10h05 → registro em revisão e os avisos 5/10 saem.
  - `limite_do_cronometro() = interval '10 hours'`; o corte em 10h continua igual (as suítes `teste.sql` e as outras passam).
  - `minhas_notificacoes()` como Caio tem `cronometro_ligado` e não tem `cronometro_revisao`; como Pedro tem `cronometro_revisao` e não tem `cronometro_ligado`.
  - Como `authenticated`: `avisos_com_horario()` → `insufficient_privilege`.
- [ ] Ensaio `begin; <migração>; <teste>; rollback;` no `horas-dev` (`npx supabase db query --linked -f …`) → falha.
- [ ] Migração.
- [ ] Ensaio `begin; <migração>; <teste-notificacoes-cronometro>; <teste-notificacoes>; <teste-sede-aberta>; <teste-presenca>; <teste>; rollback;` → todos OK.
- [ ] Docs (regras 15 e 16, arquitetura 5).
- [ ] Commit `feat: avisos do cronômetro no banco`.

### Task 2: Banco — sede vazia (aviso 3), limpeza de 30 dias e desativados

**Files:** Create `supabase/migrations/20261130230100_notificacoes_sede_vazia.sql`, `supabase/testes/teste-notificacoes-sede-vazia.sql`. Modify `docs/arquitetura.md` (seção 5).

**Interfaces — Consumes:** `avisos_com_horario()` (Task 1). **Produces:**
- `avisos_com_horario()` recriada com o aviso 3: para a abertura em andamento de hoje (`fechada_em` nula), sem nenhuma presença aberta (`presenca_sede.saida` nula), `vazia_desde = greatest(aberta_em, max(saida) das presenças com entrada >= aberta_em)`; se `now() - vazia_desde >= 2h`, `N = 2 * floor(horas vazias / 2)`; aviso para `aberta_por` com a chave `sede_vazia:<abertura>:<extract(epoch from vazia_desde)::bigint>:<N>`.
- Limpeza: `public.limpar_avisos_antigos() → integer` (interna) apaga da `fila_notificacoes` as linhas com `criada_em < now() - interval '30 days'`; tarefa `limpar-notificacoes` no `pg_cron`, `0 6 * * *` (03:00 em Brasília).
- Gatilho em `membros` (after update of `ativo`, `old.ativo and not new.ativo`) apaga os `aparelhos_notificacao` da pessoa.

- [ ] **Teste** `teste-notificacoes-sede-vazia.sql` (padrão zz, "OK: notificações da sede vazia passou"). Casos:
  - Ana abre; presença dela com `saida = now() - 2h10` e abertura com `aberta_em = now() - 3h` → aviso `sede_vazia` para Ana com `corpo` "…há 2h"; chamar de novo não repete.
  - Vazia há 4h10 → novo aviso "…há 4h" (chave com N = 4).
  - Beto entra e sai (nova `saida = now() - 30min`) → nenhum aviso; quando passar 2h dessa saída, aviso com chave nova (outro `vazia_desde`).
  - Sede fechada, ou alguém presente → nada.
  - Abertura de ontem esquecida (fecha na meia-noite) → nada.
  - Ana desativada → nenhum aviso; e os aparelhos dela somem da `aparelhos_notificacao`.
  - `limpar_avisos_antigos()` apaga uma linha de 31 dias e mantém uma de 29.
  - Tarefas `enviar-notificacoes` e `limpar-notificacoes` existem com os comandos e horários certos.
- [ ] Ensaio com a migração da Task 1 e esta → falha antes, passa depois; junto com as outras suítes → todas OK.
- [ ] Docs (arquitetura 5).
- [ ] Commit `feat: aviso de sede vazia, limpeza de 30 dias e aparelhos de desativados`.

### Task 3: Função e `sw.js` — tipo, botões e agrupamento

**Files:** Modify `supabase/functions/enviar-notificacoes/index.ts`, `public/sw.js`.

**Interfaces — Consumes:** `pegar_para_envio` com `tipo` (Task 1). **Produces:** payload `{ titulo, corpo, url, tipo }`; no `sw.js`:
- `tag`: `cronometro_ligado` → `cronometro` (o de 3h substitui o "ao ligar"); `sede_vazia` → `sede-vazia`; os outros sem tag. Com tag, `renotify: true`.
- `actions`: `sede_vazia` → `[{ action: 'fechar-sede', title: 'Fechei' }, { action: 'continua', title: 'Continua aberta' }]`; `cronometro_ligado` → `[{ action: 'parar-cronometro', title: 'Parar' }]`.
- Clique: `continua` → só fecha; `fechar-sede` / `parar-cronometro` → abre/navega para `url` com `?acao=<action>` (respeitando `?` já existente); sem ação → `url`. Mantém a robustez da parte 1 (payload inválido, `focus`/`navigate` com fallback para `openWindow`).

- [ ] Função manda `tipo` no payload; o resto igual.
- [ ] `sw.js` com tag, actions e clique.
- [ ] `npm run lint`, `npm run build` OK (o `sw.js` é JS puro em `public/`; conferir à mão).
- [ ] Commit `feat: botões e agrupamento das notificações`.

### Task 4: Site — ações dos botões, aparelho confirmado ao entrar e nomes em Configurações

**Files:** Create `src/compartilhado/ui/useAcaoDaNotificacao.ts`. Modify `src/membro/CartaoCronometro.tsx`, `src/membro/usePresenca.tsx` (ou `SedeMembro.tsx`, onde fizer mais sentido), `src/compartilhado/api/notificacoes.ts`, `notificacoes-falso.ts`, `src/compartilhado/ui/LayoutPainel.tsx`, `src/compartilhado/ui/CartaoNotificacoes.tsx`, `docs/arquitetura.md` (seção 6).

**Interfaces — Consumes:** `?acao=` do `sw.js` (Task 3); `minhas_notificacoes` com os tipos novos (Task 1). **Produces:**
- `useAcaoDaNotificacao(acao: 'parar-cronometro' | 'fechar-sede', executar: () => Promise<void>): void` — lê `acao` da URL, executa uma vez, tira o parâmetro (`replace`).
- `fecharAvisosDoCronometro(): Promise<void>` em `notificacoes.ts` — fecha as notificações com tag `cronometro` deste aparelho (`registration.getNotifications({ tag: 'cronometro' })`); demonstração: nada; erros ignorados.
- Cronômetro: `?acao=parar-cronometro` → com cronômetro ligado, para e mostra `toast.success('Cronômetro parado')`; sem cronômetro, `toast('Nenhum cronômetro ligado')`. Ao parar (pelo botão ou pela ação), chama `fecharAvisosDoCronometro()`.
- Sede: `?acao=fechar-sede` → com a sede aberta, fecha e mostra `toast.success('Sede fechada')`; já fechada, `toast('A sede já está fechada')`. Nas duas rotas da página Sede (`/membro/sede` e `/rh/sede`).
- `LayoutPainel`: ao montar no login real, se `estadoNesteAparelho()` for `ativado`, chama `confirmarNesteAparelho()`; tirar a chamada de dentro do `CartaoNotificacoes` (fica só no layout).
- `CartaoNotificacoes` — nomes: `sede_vazia` "Sede vazia há 2h", `cronometro_ligado` "Cronômetro ligado", `cronometro_limite` "Cronômetro perto do limite", `cronometro_revisao` "Cronômetro para revisar". Na demonstração, `minhasNotificacoes` falsa devolve os tipos do perfil escolhido.

- [ ] Implementar e documentar na arquitetura (seção 6).
- [ ] `npm run lint` sem erro novo, `npm run build` OK; demonstração: `/membro?acao=parar-cronometro` com e sem cronômetro, `/membro/sede?acao=fechar-sede` com a sede aberta e fechada, nomes novos em Configurações, o parâmetro some da URL.
- [ ] Commit `feat: ações das notificações no app`.

### Task 5: Ligar no `horas-dev`, testar com o Victor e levar à produção

**Files:** Modify `docs/andamento-fase-0.md`.

- [ ] Aplicar as duas migrações no `horas-dev` (arquivo + `migration repair`); rodar todas as suítes → OK.
- [ ] Publicar a função no `horas-dev`; enviar a branch (prévia na Vercel).
- [ ] Teste com o Victor na prévia (a IA age como membros de teste quando precisar): cronômetro ligado chega com **Parar** e o Parar para; aviso de 3h substitui o anterior; perto do limite e revisão (a IA ajusta o `inicio` de um cronômetro de teste); aviso 10 chega para o Victor (`rh`) quando um membro de teste vai para revisão; sede vazia com **Fechei** (fecha) e **Continua aberta** (só fecha a notificação); desligar cada um em Configurações.
- [ ] PR (descrição sem marcas de IA) e merge pelo Victor.
- [ ] Produção, com o OK do Victor: backup manual; aplicar as duas migrações (`db query --linked --project-ref gzjmavrrkqfqtqjycdnq` e conferir que mira a produção antes) + `migration repair`; publicar a função no `horas-prod`; conferir a tarefa do `pg_cron` e uma chamada 200.
- [ ] `andamento-fase-0.md` e commit `docs: notificações parte 2`.
