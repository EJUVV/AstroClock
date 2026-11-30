# Notificações, parte 1 (base + sede aberta e fechada) — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** a pessoa ativa as notificações em Configurações e recebe "Bernardo abriu a sede" e "Ana fechou a sede" com o app fechado.

**Architecture:** o banco guarda os aparelhos, as preferências e uma fila de avisos com chave única (não repete). Um gatilho em `aberturas_sede` põe os avisos na fila e chama, pelo `pg_net`, uma Edge Function que envia por Web Push (VAPID). Uma tarefa do `pg_cron` a cada 5 minutos reenvia o que ficou na fila. O `public/sw.js` mostra a notificação e abre a página certa ao tocar.

**Tech Stack:** Supabase Postgres (RLS, `pg_cron`, `pg_net`, Vault), Supabase Edge Functions (Deno, `npm:web-push`), React + TypeScript, Service Worker.

**Spec:** `docs/superpowers/specs/2026-11-30-notificacoes-design.md`

## Global Constraints

- Migração nova `supabase/migrations/20261130210000_notificacoes_base.sql`; não editar as aplicadas.
- Funções `security definer` com `set search_path = ''`; tabelas novas com RLS ligado e sem acesso direto de `anon`/`authenticated` (tudo por funções). Erros das regras com `errcode = 'P0002'`.
- Códigos dos tipos de aviso (texto, check na tabela, valem para as 3 partes): `sede_aberta`, `sede_fechada`, `sede_vazia`, `cronometro_ligado`, `cronometro_limite`, `lembrete_meta`, `podio`, `requerimento_respondido`, `requerimento_novo`, `cronometro_revisao`; `todas` = o botão geral.
- Textos: título `Sede aberta` / `Sede fechada`; corpo `<primeiro nome> abriu a sede` / `<primeiro nome> fechou a sede` (primeiro nome = `split_part(btrim(nome), ' ', 1)`).
- Link ao tocar: perfil `membro` → `/membro/sede`; os outros → `/rh/sede` (o `/inicio` manda `rh` para `/rh`).
- Quem abriu/fechou não recebe; fechamento automático da meia-noite (`fechada_por` null) não avisa; só pessoas ativas.
- Sem segredo no Vault (teste, ambiente sem configurar), abrir e fechar a sede funcionam igual: a chamada de envio vira "não faz nada".
- Telas não importam `supabase`; versão falsa em arquivo `*-falso.ts` com `// FALSO:`.
- Nada de dado pessoal fora do Supabase além do texto cifrado que vai ao serviço de entrega do navegador.

## Review Focus

- Vault sem os segredos (testes, `horas-dev` antes de configurar) → `abrir_sede`/`fechar_sede` não dão erro (teste na Task 1).
- Mesmo navegador usado por duas contas (Ana sai, Beto entra) → o aparelho passa a ser só do Beto (teste na Task 1).
- Fechamento automático da meia-noite e abertura repetida → nenhum aviso a mais, nenhum duplicado (teste na Task 1).
- Pessoa desativada, sem aparelho ou com `todas`/`sede_aberta` desligado → não entra na fila (teste na Task 1).
- Navegador com permissão bloqueada, iPhone fora do app instalado ou `npm run dev` → o bloco explica o que fazer, sem erro (conferência na Task 3).

---

### Task 1: Banco

**Files:** Create `supabase/migrations/20261130210000_notificacoes_base.sql`, `supabase/testes/teste-notificacoes.sql`. Modify `docs/regras-de-negocio.md`, `docs/arquitetura.md` (seção 5, esboço do banco).

**Interfaces — Produces:**
- Tabelas `aparelhos_notificacao (id uuid pk, membro_id uuid → membros, endpoint text unique, p256dh text, auth text, criado_em timestamptz, usado_em timestamptz)`, `notificacoes_desligadas (membro_id uuid → membros, tipo text, pk (membro_id, tipo))`, `fila_notificacoes (id uuid pk, membro_id uuid → membros, tipo text, titulo text, corpo text, url text, chave text, criada_em timestamptz, pegada_em timestamptz, enviada_em timestamptz, tentativas int default 0, unique (membro_id, chave))`.
- Pelo site (`authenticated`): `registrar_aparelho(p_endpoint text, p_p256dh text, p_auth text) → void` (upsert pelo endpoint, o dono passa a ser quem chamou); `remover_aparelho(p_endpoint text) → void` (só o próprio); `minhas_notificacoes() → table(tipo text, ligada boolean)` (nesta parte: `todas`, `sede_aberta`, `sede_fechada`); `ligar_notificacao(p_tipo text, p_ligada boolean) → void` (tipo fora da lista de `minhas_notificacoes` → `P0002` "Tipo de notificação inválido").
- Internas: `enfileirar_notificacao(p_membro uuid, p_tipo text, p_titulo text, p_corpo text, p_url text, p_chave text) → boolean` (false = não entrou: inativo, sem aparelho, desligado ou chave repetida); `chamar_envio() → void` (lê `notificacoes_url` e `notificacoes_segredo` em `vault.decrypted_secrets`; sem os dois, retorna; senão `net.http_post` com header `x-segredo`); `chamar_envio_se_pendente() → void` (só chama se houver linha não enviada).
- Para a Edge Function (só `service_role`): `pegar_para_envio(p_limite int default 100) → table(fila_id uuid, titulo text, corpo text, url text, endpoint text, p256dh text, auth text)` (marca `pegada_em = now()` e `tentativas + 1` com `for update skip locked`; pega linhas não enviadas, com `pegada_em` nula ou de mais de 2 minutos, e `tentativas < 5`); `marcar_enviadas(p_ids uuid[]) → void`; `apagar_aparelho_vencido(p_endpoint text) → void`.
- Gatilho `aberturas_sede_avisar` (after insert or update) → avisos `sede_aberta` (chave `sede_aberta:<id da abertura>`) e `sede_fechada` (chave `sede_fechada:<id>`, só quando `fechada_em` passa de null para valor e `fechada_por` não é null), depois `chamar_envio()`.
- `pg_cron` `enviar-notificacoes`, `*/5 * * * *`, `select public.chamar_envio_se_pendente()`.
- Extensão `pg_net` (`create extension if not exists pg_net with schema extensions`).

- [ ] **Teste** `supabase/testes/teste-notificacoes.sql` no padrão zz do `teste-sede-aberta.sql` (bloco desfeito no fim, "OK: notificações passou"). Nomes `'Ana Zz'`, `'Beto Zz'`… (o primeiro nome precisa ser o de verdade para conferir o texto). Pessoas: Ana, Beto, Caio, Fabi (membros ativos), Davi (desativado), Eva (`diretor_setor`, ativa). Todos com aparelho, menos Caio. Casos:
  - Ana abre → fila tem `sede_aberta` para Beto, Fabi e Eva, com `corpo = 'Ana abriu a sede'`; nada para Ana, Caio (sem aparelho) e Davi (desativado). URL de Beto `/membro/sede`, de Eva `/rh/sede`.
  - Beto desliga `sede_fechada`; Eva desliga `todas` → Ana fecha → `sede_fechada` só para Fabi.
  - Abertura esquecida fechada pela meia-noite (`encerrar_presencas_de_ontem` com abertura de ontem inserida à mão) → nenhum `sede_fechada` dessa abertura.
  - `enfileirar_notificacao` duas vezes com a mesma chave → segunda devolve false, uma linha só.
  - Beto registra o endpoint `https://zz/1`; Ana registra o mesmo endpoint → aparelho é da Ana, Beto fica sem esse aparelho.
  - `remover_aparelho` de endpoint de outra pessoa não apaga.
  - `ligar_notificacao('podio', false)` → `'P0002:%inválido%'` (fora da lista desta parte).
  - Como `authenticated`: `select` direto nas três tabelas → erro de permissão; `pegar_para_envio` → erro de permissão.
  - Sem segredos no Vault: `abrir_sede()`/`fechar_sede()` sem erro (o teste só roda assim).
  - `pegar_para_envio` (como `postgres`) devolve uma linha por aparelho; chamar de novo logo em seguida devolve vazio (já pegas); `marcar_enviadas` grava `enviada_em`.
- [ ] Ensaio `begin; <teste>; rollback;` no `horas-dev` (`npx supabase db query --linked -f …` ou SQL Editor) → falha (tabelas não existem).
- [ ] Migração com as peças acima. Comentários no topo no padrão das outras migrações (regras, quem chama o quê).
- [ ] Ensaio `begin; <migração>; <teste-notificacoes>; <teste-sede-aberta>; <teste-presenca>; <teste>; rollback;` → todos OK.
- [ ] `regras-de-negocio.md`: seção nova **16. Notificações** (a tabela dos 10 avisos e as configurações, do desenho, com "parte 1 em construção" nos que ainda não saem); seção 7: "todo o RH" = perfil `rh` + quem dirige o RH; seções 14 e Fase 2: tirar "notificações"; seção 15: aparelhos guardados só para notificação, apagados ao sair. `arquitetura.md` seção 5: as três tabelas. `planejamento-novembro.md` linha da Fase 2: tirar "notificações".
- [ ] Commit `feat: base das notificações no banco`.

### Task 2: Função que envia

**Files:** Create `supabase/functions/enviar-notificacoes/index.ts`. Modify `supabase/config.toml` (`[functions.enviar-notificacoes]` com `verify_jwt = false`), `docs/arquitetura.md` (seção 4, ambientes: segredos).

**Interfaces — Consumes:** `pegar_para_envio`, `marcar_enviadas`, `apagar_aparelho_vencido` (Task 1). **Produces:** endpoint `POST /functions/v1/enviar-notificacoes` que exige o header `x-segredo` igual ao segredo `NOTIFICACOES_SEGREDO` (senão 401) e responde `{ enviadas: number, vencidos: number, falhas: number }`.

- [ ] Função: cliente Supabase com `SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` (fornecidos pelo Supabase); `web-push` (`npm:web-push@3.6.7`) com `VAPID_PUBLICA`, `VAPID_PRIVADA`, `VAPID_CONTATO` (`mailto:…`, definido pelo Victor). Repete `pegar_para_envio(100)` até vir vazio; payload JSON `{ titulo, corpo, url }`; `TTL` 3600. Resposta 404/410 → `apagar_aparelho_vencido`; outros erros contam como falha e a linha fica para a próxima rodada (não marca). Marca enviadas as linhas da fila em que pelo menos um aparelho recebeu ou todos estavam vencidos.
- [ ] `npx supabase functions serve` não é exigido; conferência de tipo: `deno check` se o Deno existir na máquina, senão a publicação no `horas-dev` (Task 4) acusa.
- [ ] `arquitetura.md`: segredos da função (`VAPID_PUBLICA`, `VAPID_PRIVADA`, `VAPID_CONTATO`, `NOTIFICACOES_SEGREDO`), segredos do Vault (`notificacoes_url`, `notificacoes_segredo`) e a variável do site `VITE_VAPID_PUBLICA`.
- [ ] Commit `feat: função que envia as notificações`.

### Task 3: Site

**Files:** Create `src/compartilhado/api/notificacoes.ts`, `src/compartilhado/api/notificacoes-falso.ts`, `src/compartilhado/ui/CartaoNotificacoes.tsx`. Modify `public/sw.js`, `src/membro/Configuracoes.tsx`, `src/compartilhado/api/auth.ts` (`sair`), `src/compartilhado/tipos.ts`, `src/compartilhado/tipos-banco.ts`, `src/vite-env.d.ts`, `.env.example`, `docs/arquitetura.md` (seção 6, contrato).

**Interfaces — Consumes:** `registrar_aparelho`, `remover_aparelho`, `minhas_notificacoes`, `ligar_notificacao` (Task 1). **Produces:**
- `tipos.ts`: `type TipoNotificacao = 'todas' | 'sede_aberta' | 'sede_fechada' | 'sede_vazia' | 'cronometro_ligado' | 'cronometro_limite' | 'lembrete_meta' | 'podio' | 'requerimento_respondido' | 'requerimento_novo' | 'cronometro_revisao'`; `interface PreferenciaNotificacao { tipo: TipoNotificacao; ligada: boolean }`; `type EstadoAparelho = 'sem-suporte' | 'precisa-instalar' | 'bloqueado' | 'desativado' | 'ativado'`.
- `notificacoes.ts`: `minhasNotificacoes(): Promise<PreferenciaNotificacao[]>`, `ligarNotificacao(tipo: TipoNotificacao, ligada: boolean): Promise<void>`, `estadoNesteAparelho(): Promise<EstadoAparelho>`, `ativarNesteAparelho(): Promise<void>`, `desativarNesteAparelho(): Promise<void>`.

- [ ] `sw.js`: `push` → `showNotification(titulo, { body: corpo, icon: '/icone-192.png', badge: '/icone-192.png', data: { url } })`; `notificationclick` → fecha, foca uma janela do app já aberta e navega para `url`, ou abre uma nova. Mantém o resto como está.
- [ ] `notificacoes.ts`: `estadoNesteAparelho` → `sem-suporte` fora do site publicado (`!import.meta.env.PROD`) ou sem `PushManager`; `precisa-instalar` no iPhone/iPad fora do app instalado (reusar a detecção de `instalarApp.tsx`, exportando `ehIOS` e `jaInstalado`); `bloqueado` com `Notification.permission === 'denied'`; `ativado` se `pushManager.getSubscription()` existe; senão `desativado`. `ativarNesteAparelho` pede a permissão, inscreve com `applicationServerKey` = `VITE_VAPID_PUBLICA` e `userVisibleOnly: true`, e chama `registrar_aparelho` com o endpoint e as chaves. `desativarNesteAparelho` chama `remover_aparelho` e desfaz a inscrição; erros ignorados.
- [ ] `notificacoes-falso.ts`: preferências em memória (tudo ligado), `estadoNesteAparelho` → `desativado`, `ativarNesteAparelho` lança `Error('Na demonstração as notificações não são ativadas.')`.
- [ ] `auth.ts` `sair()`: `await desativarNesteAparelho()` antes do `signOut` (em `try/catch`; sair nunca falha por causa disso).
- [ ] `CartaoNotificacoes.tsx` (Card como os outros de Configurações): linha "Ativar neste aparelho" com botão conforme `EstadoAparelho` (`sem-suporte`: "Disponível no app publicado"; `precisa-instalar`: "No iPhone, instale o app pela Tela de Início" + botão Instalar existente; `bloqueado`: "Notificações bloqueadas no navegador: libere nas configurações do site"; `ativado`: "Ativadas neste aparelho"). Abaixo, `Switch` "Receber notificações" (`todas`) e um `Switch` por tipo devolvido por `minhasNotificacoes`, desabilitados com `todas` desligado. Nomes: `sede_aberta` "Sede aberta", `sede_fechada` "Sede fechada" (os outros nomes ficam para as partes 2 e 3, no mesmo mapa). Erro → `toast.error` e volta o botão.
- [ ] `Configuracoes.tsx`: o cartão depois de "Aparência" (vale para `/membro/configuracoes` e `/rh/configuracoes`).
- [ ] `tipos-banco.ts` (gerado pelo MCP `generate_typescript_types` do `horas-dev` ou à mão), `vite-env.d.ts` (`VITE_VAPID_PUBLICA?: string`), `.env.example` (comentário "chave pública das notificações, peça ao Victor"), `arquitetura.md` seção 6 (as cinco funções de `notificacoes.ts`).
- [ ] `npm run lint` sem erro novo e `npm run build` OK; demonstração (`npm run dev`): o cartão aparece, os botões ligam e desligam, "Ativar" mostra o aviso da demonstração.
- [ ] Commit `feat: notificações em Configurações e no app`.

### Task 4: Ligar no `horas-dev` e conferir de verdade

**Files:** Modify `docs/andamento-fase-0.md`.

Passos marcados **(Victor)** dependem do acesso dele; a IA passa os comandos.

- [ ] Gerar o par VAPID: `npx web-push generate-vapid-keys` (fora do projeto, sem instalar no `package.json`). A pública vai para o site; a privada **só** para os segredos da função.
- [ ] **(Victor)** Segredos da função no `horas-dev` (painel → Edge Functions → Secrets): `VAPID_PUBLICA`, `VAPID_PRIVADA`, `VAPID_CONTATO`, `NOTIFICACOES_SEGREDO` (texto aleatório longo).
- [ ] Aplicar a migração no `horas-dev` pelo arquivo + `migration repair` (como na sede aberta); rodar as suítes `teste-notificacoes`, `teste-sede-aberta`, `teste-presenca`, `teste` → OK.
- [ ] Publicar a função no `horas-dev` (`npx supabase functions deploy enviar-notificacoes` ou MCP `deploy_edge_function`).
- [ ] Vault do `horas-dev`: `select vault.create_secret('<url da função>', 'notificacoes_url'); select vault.create_secret('<mesmo NOTIFICACOES_SEGREDO>', 'notificacoes_segredo');`
- [ ] **(Victor)** `VITE_VAPID_PUBLICA` na Vercel (ambiente do site de teste) e no `.env` local; publicar o site de teste.
- [ ] Conferência no site de teste (`astro-clock-xi.vercel.app`): duas contas em dois aparelhos (ex.: Android/Chrome e computador); ativar nos dois; conta A abre a sede → B recebe "A abriu a sede" com o app fechado, A não recebe; tocar abre a página Sede; A fecha → B recebe "fechou"; B desliga "Sede fechada" → próximo fechamento não chega; sair da conta em B → B não recebe mais. iPhone com o app instalado, se houver um à mão.
- [ ] `andamento-fase-0.md`: parte 1 feita no `horas-dev`; o que falta no `horas-prod` (sede aberta antes, depois estes mesmos passos).
- [ ] Commit `docs: notificações parte 1 no horas-dev`.
