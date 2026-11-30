# Sede aberta ou fechada — desenho curto

Data: 30/11/2026 · Pedido e aprovação: Victor (líder do projeto) · Escrito com a IA.

## Por que

Hoje o app só sabe quem marcou "Estou na sede"; a sede parece aberta enquanto alguém está marcado. Na vida real, quem tem a chave abre e tranca a sede (varia quem), e a sede pode estar aberta sem ninguém lá (ex.: quem abriu foi almoçar). O Victor quer separar **o estado da sede** (aberta/fechada) **das pessoas** (quem está lá agora). É também a base da notificação "Bernardo abriu a sede", que vem depois.

## Regras (decididas pelo Victor em 30/11; entram na seção 13 do `regras-de-negocio.md`)

- **"Abri a sede"**: qualquer pessoa cadastrada e ativa. Quem abre já fica presente. Só uma abertura por vez; tentar abrir aberta mostra quem abriu e quando.
- **"Fechei a sede"**: qualquer pessoa cadastrada e ativa, mesmo sem estar marcada. Fechar tira da presença todos que estavam marcados.
- **"Estou na sede" / "Saí da sede"**: como hoje, mas só com a sede aberta. Com a sede fechada, o app pergunta "Foi você que abriu?" (sim = abrir).
- **A última pessoa que sai** é perguntada "Você trancou a sede?" (sim = fechar; não = a sede fica aberta e vazia).
- Sede esquecida aberta **fecha sozinha à meia-noite** (Brasília).
- Todos veem o estado: aberta ou fechada, por quem e a que horas.
- Nada é apagado: as aberturas ficam no histórico.

## Fora do escopo

- Notificações (próxima etapa), inclusive o lembrete "sede aberta e vazia há 2h".
- Relatório de quem abriu/fechou.

## Caminhos considerados

- **Tabela de aberturas (escolhido).** Uma linha por abertura (`aberta_por`, `aberta_em`, `fechada_por`, `fechada_em`), uma aberta por vez; funções `security definer` como as da presença. Guarda o histórico e dá o "quem/quando" que a tela e a notificação precisam.
- Deduzir o estado das presenças: não resolve o caso do almoço. Descartado.
- Um único registro "estado atual" sobrescrito: perde o histórico. Descartado.

## Como vai ser feito

### Banco (migração nova)

- Tabela `aberturas_sede (id, aberta_por → membros, aberta_em default now(), fechada_por → membros null, fechada_em null)`; índice único parcial "uma aberta" (`where fechada_em is null`); RLS ligado, sem leitura direta (tudo por funções).
- `situacao_da_sede()` → `aberta boolean, aberta_por_nome text, aberta_em timestamptz, fechada_por_nome text, fechada_em timestamptz` (a última abertura; se aberta, os dados da abertura; se fechada, também quem fechou e quando; `fechada_por_nome` null quando fechou sozinha). Para qualquer pessoa logada e ativa.
- `abrir_sede()`: abre (erro P0002 "A sede já está aberta (por X às HH:MM)" se aberta) e marca quem abriu como presente. Antes, fecha qualquer abertura de dia anterior esquecida.
- `fechar_sede()`: fecha a abertura atual (erro P0002 "A sede já está fechada" se não houver) e fecha as presenças abertas.
- `marcar_na_sede()` passa a exigir sede aberta (erro P0002 "A sede está fechada"). `desmarcar_na_sede()` passa a devolver `boolean` = era a última pessoa (o site usa para perguntar). Como muda o retorno, é recriada (drop + create, com os mesmos grants).
- `encerrar_presencas_de_ontem()` também fecha aberturas de dias anteriores, na meia-noite seguinte à abertura (`fechada_por` null).
- Erros com `errcode P0002`. Teste novo `supabase/testes/teste-sede-aberta.sql`; o `teste-presenca.sql` passa a abrir a sede antes de marcar.

### Site

- `presenca.ts`: `situacaoDaSede()`, `abrirSede()`, `fecharSede()`; `desmarcarNaSede()` passa a devolver `Promise<boolean>` (era a última). Versão falsa acompanha.
- `usePresenca`: guarda também a situação da sede; "Estou na sede" com a sede fechada abre o diálogo "Foi você que abriu?"; "Saí da sede" da última pessoa abre "Você trancou a sede?".
- Página Sede e cartão do Início: 🟢 aberta / 🔴 fechada, por quem e quando, botões "Abri a sede" / "Fechei a sede". Corrigir o texto "desmarca sozinho às 23h" (é meia-noite).
- Contrato (`arquitetura.md`) e regras (seção 13).

## Decisões da IA (aprovadas no desenho)

- Qualquer pessoa ativa abre e fecha (inclusive diretores e presidente).
- Fechar sem estar marcado é permitido.
- Abrir já aberta mostra quem abriu e quando.

## O que fica para quem constrói

- Nomes internos, índices e detalhes de SQL; visual seguindo a página Sede atual.
