# Notificações, parte 3 (meta, pódio e requerimentos) — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** sair os avisos 6 (lembrete de meta), 7 (entrada no pódio), 8 (novo requerimento) e 9 (requerimento respondido), com os botões deles em Configurações.

**Architecture:** sobre a base das partes 1 e 2. Avisos 8 e 9 por um gatilho em `requerimentos`. Avisos 6 e 7 por duas funções novas com o "agora" como parâmetro (para os testes simularem o dia e a hora), chamadas por `avisos_com_horario()` na tarefa de 5 minutos que já existe. Nenhuma mudança no `sw.js` nem na função `enviar-notificacoes` (sem botões nem agrupamento).

**Tech Stack:** Supabase Postgres (`pg_cron`, `pg_net`), React + TypeScript.

**Spec:** `docs/superpowers/specs/2026-11-30-notificacoes-design.md` (seção "Parte 3: decisões de 01/12") e a seção 16 do `docs/regras-de-negocio.md`.

## Global Constraints

- Migrações novas: `supabase/migrations/20261201120000_notificacoes_requerimentos.sql` (Task 1) e `supabase/migrations/20261201120100_notificacoes_meta_e_podio.sql` (Task 2). Não editar as aplicadas.
- Funções `security definer` com `set search_path = ''`; internas sem `execute` para `public`/`anon`/`authenticated`; erros das regras com `errcode = 'P0002'`.
- Avisos entram só por `enfileirar_notificacao(p_membro, p_tipo, p_titulo, p_corpo, p_url, p_chave)`; nos gatilhos, `chamar_envio()` só se algo entrou (como `registros_avisar_cronometro`).
- **Rodando pelo `pg_cron` não há `meu_id()`:** usar `ajuste_da_semana_interno`, nunca `ajuste_da_semana` nem `progresso_de_membro` (devolvem "não dispensado" para quem não é o próprio).
- Primeiro nome = `split_part(btrim(nome), ' ', 1)`. Horas em `America/Sao_Paulo`.
- Textos (exatos):
  - 6: título `Meta da semana`; corpo `Faltam <T> no total e <S> na sede para a meta da semana`, ou `Faltam <S> na sede para a meta da semana` (total cumprido), ou `Faltam <T> no total para a meta da semana` (sede cumprida ou meta de sede 0). Horas que faltam arredondadas **para cima** em meia hora: `3h`, `1h30`, `30min`.
  - 7: título `Pódio`; corpo `Você entrou no pódio do setor (<n>º)` / `Você entrou no pódio da EJ (<n>º)`.
  - 8: título `Novo requerimento`; corpo `Novo requerimento de <primeiro nome>`. Nunca o motivo nem o anexo.
  - 9: título `Requerimento respondido`; corpo `Seu requerimento foi aprovado` / `Seu requerimento foi reprovado: <motivo_resposta>` (motivo cortado em 120 caracteres, com `…` quando cortado).
- Links: 6 → `/membro`; 7 → `/membro/ranking`; 8 → `/rh/requerimentos`; 9 → `/membro/requerimentos`.
- Chaves: `lembrete_meta:<segunda>:quinta` / `lembrete_meta:<segunda>:domingo`; `podio:<AAAA-MM>:ej` / `podio:<AAAA-MM>:setor`; `requerimento_novo:<requerimento>`; `requerimento_respondido:<requerimento>`.
- Mensagens de commit **sem** `Co-Authored-By`, sem "Generated with" e sem menção a IA (pedido do Victor).
- Telas não importam `supabase`; versão falsa em `*-falso.ts` com `// FALSO:`.

## Review Focus

- Membro com requerimento de ausência total aprovado na semana → nenhum lembrete de meta, mesmo rodando sem `meu_id()` (teste na Task 2).
- Pessoa entra no pódio, sai e volta no mesmo mês → um aviso só; entra no mês seguinte → aviso novo (teste na Task 2).
- Rodada às 22h05 ou 07h55 → nenhum aviso de pódio; às 08h00 sai (teste na Task 2).
- `rh` abre o próprio requerimento → não recebe o aviso 8; quem dirige o RH recebe (teste na Task 1).
- Reprovação com motivo de 300 caracteres → corpo cortado em 120 + `…` (teste na Task 1).

---

### Task 1: Banco — requerimentos (avisos 8 e 9) e os tipos novos em Configurações

**Files:** Create `supabase/migrations/20261201120000_notificacoes_requerimentos.sql`, `supabase/testes/teste-notificacoes-requerimentos.sql`. Modify `docs/regras-de-negocio.md` (seção 16: Situação de 3, 4, 5 e 10 → "no ar desde 01/12"; de 6 a 9 → "parte 3, em construção"), `docs/arquitetura.md` (seção 5, parágrafo novo "Notificações dos requerimentos, da meta e do pódio").

**Interfaces — Produces:**
- Gatilho `requerimentos_avisar` (after insert or update of `situacao` on `public.requerimentos`, função `public.requerimentos_avisar()`):
  - insert → aviso 8 para cada membro ativo com `perfil = 'rh'` ou `public.dirige_rh(id)`, menos `new.membro_id`.
  - update com `old.situacao = 'pendente'` e `new.situacao <> 'pendente'` → aviso 9 para `new.membro_id`.
- `public.minhas_notificacoes()` recriada (copiar a da `20261130230000_notificacoes_cronometro.sql`) com as linhas `(7, 'lembrete_meta')`, `(8, 'podio')`, `(9, 'requerimento_respondido')` para quem tem meta (`perfil_tem_meta`) e `(10, 'requerimento_novo')` para `perfil = 'rh'` ou `dirige_rh(id)`. `ligar_notificacao` já valida por ela.

- [ ] **Teste** `teste-notificacoes-requerimentos.sql` (padrão zz das outras suítes, bloco desfeito, `select 'OK: notificações dos requerimentos passou'`). Pessoas: Caio (`membro`, aparelho), Rita (`rh`, aparelho), Dora (dirige o RH, aparelho), Pedro (`presidente` que não dirige o RH, aparelho), Beto (`rh`, desativado, aparelho). Casos:
  - Caio cria um requerimento (como `authenticated`) → `requerimento_novo` para Rita e Dora com corpo `Novo requerimento de Caio`; nada para Pedro, Beto e Caio; o corpo não contém o motivo.
  - Rita cria um requerimento → aviso 8 para Dora, **não** para a própria Rita.
  - Dora aprova o de Caio (`responder_requerimento`) → `requerimento_respondido` para Caio, corpo `Seu requerimento foi aprovado`.
  - Dora reprova o de Rita com motivo de 300 caracteres → corpo = `'Seu requerimento foi reprovado: ' || left(motivo, 120) || '…'`.
  - Atualizar outro campo de um requerimento já respondido → nenhum aviso novo.
  - `minhas_notificacoes()` como Caio tem `lembrete_meta`, `podio`, `requerimento_respondido` e não tem `requerimento_novo`; como Rita tem os quatro; como Pedro não tem nenhum dos quatro.
- [ ] Ensaio `begin; <migração>; <teste>; rollback;` no `horas-dev` (`npx supabase db query --linked -f …`) → falha sem a migração.
- [ ] Migração.
- [ ] Ensaio com a migração, este teste e as outras 10 suítes → todas OK.
- [ ] Docs (regras 16, arquitetura 5).
- [ ] Commit `feat: avisos dos requerimentos no banco`.

### Task 2: Banco — lembrete de meta (6) e entrada no pódio (7)

**Files:** Create `supabase/migrations/20261201120100_notificacoes_meta_e_podio.sql`, `supabase/testes/teste-notificacoes-meta-podio.sql`. Modify `docs/arquitetura.md` (o parágrafo da Task 1).

**Interfaces — Produces:**
- `public.horas_que_faltam(p_horas numeric) → text` (immutable, interna): arredonda para cima em meia hora; `3` → `3h`, `1.2` → `1h30`, `0.1` → `30min`.
- `public.avisos_de_meta(p_agora timestamptz default now()) → void` (interna). Só faz algo se, em Brasília, `p_agora` é quinta com hora ≥ 17 (chave `:quinta`) ou domingo com hora ≥ 10 (chave `:domingo`). Para a semana de `p_agora` (`segunda_da_semana`): cada membro com `elegivel_na_semana(...)`, meta da semana não nula, não `dispensada` (`ajuste_da_semana_interno`), meta de sede = 0 se `so_remoto`, e que não cumpriu (total ou sede abaixo, horas de `horas_da_semana(seg, id)`) → aviso 6.
- `public.avisos_de_podio(p_agora timestamptz default now()) → void` (interna). Só faz algo se a hora em Brasília está entre 08:00 e 21:59 e a segunda da semana de `p_agora` é do dia 8 em diante do mês dela (2ª semana). Mês = `to_char(segunda_da_semana(p_agora::date), 'YYYY-MM')`. De `ranking_interno(mês)` com `horas_total > 0` e não `dispensado`: `posicao_ej <= 5` → aviso EJ; `posicao_setor <= 3` → aviso setor.
- `public.avisos_com_horario()` recriada: copiar a da `20261130230100_notificacoes_sede_vazia.sql` e acrescentar no fim `perform public.avisos_de_meta(); perform public.avisos_de_podio();`.

- [ ] **Teste** `teste-notificacoes-meta-podio.sql` (padrão zz, `select 'OK: notificações da meta e do pódio passou'`). Use uma semana passada com meta vigente (a semana anterior à atual) e um `p_agora` nela; membros de teste com `data_entrada` antiga e aparelho. Casos:
  - `horas_que_faltam`: `3` → `3h`; `1.2` → `1h30`; `0.1` → `30min`; `2.5` → `2h30`.
  - Quinta 17h10 da semana: Ana (faltando total e sede) recebe com as duas partes; Bia (total cumprido, sede não) recebe só `…na sede…`; Caio (cumpriu) não recebe; Duda (ausência total aprovada) não recebe; Eli (só remoto aprovado, total abaixo) recebe só `…no total…`; Fabi (`diretor_setor`) não recebe. Rodar de novo → nada repetido.
  - Quinta 16h50 e quarta 18h → nada. Domingo 10h05 → chave `:domingo` (sai de novo para quem não cumpriu).
  - Pódio: num mês passado, com registros de 100h+ para os membros de teste (para ficarem no topo) e `p_agora` numa quarta 12h de uma semana cuja segunda é do dia 8 em diante → aviso EJ com a posição certa e aviso setor; segunda rodada → nada; o mesmo membro com `p_agora` no mês seguinte (2ª semana, também no topo) → aviso novo.
  - Pódio às 22h05 e às 07h55 → nada; às 08h00 → sai. `p_agora` na 1ª semana do mês → nada.
  - Membro dispensado no mês → nenhum aviso de pódio.
  - Como `authenticated`: `avisos_de_meta()` e `avisos_de_podio()` → `insufficient_privilege`.
- [ ] Ensaio com a migração da Task 1 e esta → falha antes, passa depois; com as outras suítes → todas OK.
- [ ] Docs (arquitetura 5).
- [ ] Commit `feat: lembrete de meta e aviso do pódio no banco`.

### Task 3: Site — nomes em Configurações e demonstração

**Files:** Modify `src/compartilhado/ui/CartaoNotificacoes.tsx`, `src/compartilhado/api/notificacoes-falso.ts`, `src/compartilhado/tipos.ts` (comentário de `TipoNotificacao`), `docs/arquitetura.md` (seção 6, se citar os tipos).

**Interfaces — Consumes:** `minhas_notificacoes` com os tipos novos (Task 1).

- [ ] `NOMES`: `lembrete_meta` "Lembrete de meta", `podio` "Entrada no pódio", `requerimento_respondido` "Requerimento respondido", `requerimento_novo` "Novo requerimento"; tirar o comentário "os da parte 3 entram aqui".
- [ ] `meusTipos()` falso na mesma ordem do banco: os três de quem tem meta para `membro` e `rh`; `requerimento_novo` para `rh` e para `perfilEfetivoFalso() === 'diretor_rh'`.
- [ ] `npm run lint` sem erro novo, `npm run build` OK; na demonstração, Configurações como `membro`, `rh` e `presidente` mostra os avisos certos.
- [ ] Commit `feat: avisos da parte 3 em Configurações`.

### Task 4: Ligar no `horas-dev`, testar com o Victor e levar à produção

**Files:** Modify `docs/andamento-fase-0.md`, `docs/regras-de-negocio.md` (seção 16: 6 a 9 "no ar desde <data>").

- [ ] Aplicar as duas migrações no `horas-dev` (arquivo numa transação + `migration repair`); rodar todas as suítes → OK.
- [ ] Enviar a branch (prévia na Vercel; adicionar a URL dela nas Redirect URLs do `horas-dev`, se o padrão não cobrir).
- [ ] Teste com o Victor na prévia (a IA age como membros de teste e chama `avisos_de_meta`/`avisos_de_podio` com um `p_agora` simulado quando precisar): Ana Lima cria um requerimento → aviso 8 chega para o Victor (`rh`) e abre Requerimentos; um requerimento do Victor respondido → aviso 9; lembrete de meta para o Victor; aviso do pódio; os quatro botões novos em Configurações.
- [ ] PR (descrição sem marcas de IA) e merge pelo Victor.
- [ ] Produção, com o OK do Victor: backup manual; conferir que mira o `horas-prod`; aplicar as duas migrações + `migration repair`; conferir a chamada 200.
- [ ] `andamento-fase-0.md`, regras 16 e commit `docs: notificações parte 3`.
