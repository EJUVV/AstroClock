# Notificações — desenho

Data: 30/11/2026 · Pedido e aprovação: Victor (líder do projeto) · Escrito com a IA.

## Por que

A sede agora tem estado próprio (aberta ou fechada, por quem). O Victor quer que as pessoas **fiquem sabendo sem abrir o app**: "Bernardo abriu a sede" é o aviso principal. Além da sede, os avisos servem para não perder o cronômetro ligado, lembrar da meta antes do fim da semana e fazer os requerimentos e as revisões andarem sem alguém precisar ficar olhando o painel.

**O sucesso:** quem quer saber fica sabendo na hora, com o app fechado, e ninguém se sente bombardeado.

## Objetivos

- Os 10 avisos da lista abaixo chegam no celular ou no computador, **com o app fechado**.
- Tudo ligado por padrão; em **Configurações** cada pessoa desliga avisos específicos ou todos.
- Nenhum aviso repetido (o mesmo fato avisa uma vez).

## Fora do escopo

- **E-mail** do requerimento (G8, regra da seção 7). Usa a mesma base depois, mas é outra entrega.
- Avisos para quem não instalou o app no iPhone (limite do iPhone, ver Restrições).
- Relógio contando dentro da notificação (não existe na web).
- Painel para o RH mandar avisos livres.
- Funcionar sem internet (o resto da Fase 2 do PWA).

## O que não pode acontecer (anti-objetivos)

- **Sobrecarga:** gente bloqueando as notificações do site por excesso. Por isso: nos avisos sobre a sede (1 e 2), quem fez a ação não recebe; o pódio avisa só na entrada; e tudo pode ser desligado. Os avisos do próprio cronômetro (4 e 5) vão para a própria pessoa de propósito: servem de lembrete de que ele está ligado.
- **Dado sensível no aviso:** o texto da notificação aparece na tela bloqueada. Nunca levar motivo de requerimento de ausência nem o anexo (pode ser dado de saúde, seção 7). O motivo da **reprovação** (escrito pelo RH) pode ir, como o Victor pediu.
- **Serviço de fora vendo os dados:** nada de OneSignal ou Firebase; só os serviços de entrega do próprio navegador (Google, Apple, Mozilla), que recebem a mensagem já cifrada.

## Os avisos (decididos pelo Victor em 30/11)

| # | Aviso | Quem recebe | Quando |
|---|---|---|---|
| 1 | "Bernardo abriu a sede" | todas as pessoas ativas, menos quem abriu | na hora |
| 2 | "Ana fechou a sede" | todas as pessoas ativas, menos quem fechou | na hora |
| 3 | "A sede está aberta e ninguém marcou presença há 2h", botões **Fechei** e **Continua aberta** | quem abriu | sede aberta e vazia há 2h; repete a cada 2h enquanto continuar vazia |
| 4 | "Cronômetro ligado desde 14:05", botão **Parar** | a própria pessoa | ao ligar e com 3h ligado |
| 5 | "Seu cronômetro para sozinho em 1h"; depois "Seu cronômetro parou sozinho e foi para revisão" | a própria pessoa | 1h antes do limite (hoje 10h); quando vai para revisão |
| 6 | "Faltam 3h no total e 2h na sede para a meta da semana" | quem tem meta (`membro`, `rh`) e ainda não cumpriu | quinta 17h e domingo 10h (Brasília) |
| 7 | "Você entrou no pódio do setor (2º)" / "...no pódio da EJ (4º)" | a própria pessoa | ao entrar num pódio, **a partir da 2ª semana do mês**; no máximo uma vez por mês para cada pódio |
| 8 | "Novo requerimento de Bernardo" | todo o RH | na hora |
| 9 | "Seu requerimento foi aprovado" / "Seu requerimento foi reprovado: motivo" | quem pediu | na hora |
| 10 | "Cronômetro do Caio parou sozinho e espera revisão" | quem revisa: `rh`, quem dirige o RH e `presidente` | na hora |

Detalhes decididos:

- **3:** **Fechei** abre o app, que fecha a sede e mostra a confirmação. **Continua aberta** só fecha a notificação; se a sede seguir vazia, o aviso volta 2h depois. A sede esquecida já fecha sozinha à meia-noite (seção 13), então o aviso não se repete para sempre. No iPhone não há botões: tocar abre a página Sede.
- **4:** **Parar** abre o app, que para o cronômetro e mostra a confirmação. A notificação sozinha não consegue entrar na conta com segurança.
- **5:** usa o limite do banco, não um "9h" fixo, porque o limite de 10h ainda pode mudar no piloto (seção 4, pendente).
- **6:** usa a meta da semana (meta vigente, férias, requerimento aprovado) e o cálculo que já existe (`progresso_de_membro`). Ninguém em semana "Sem meta", ninguém dispensado, ninguém que já cumpriu.
- **7:** só a partir da **2ª semana do mês** (decidido pelo Victor em 30/11): na 1ª semana o pódio muda com qualquer hora registrada e o aviso não diria nada. As semanas do mês seguem a regra do ranking (a semana conta no mês da segunda-feira, seção 12), então a 2ª semana começa na 2ª segunda-feira do mês. Nessa hora, quem já estiver no pódio recebe o aviso; quem entrar depois recebe quando entrar. Não avisa ao subir ou descer dentro do pódio, nem ao sair.
- **8:** "todo o RH" como a seção 7 já diz.
- **10:** quem pode revisar pela seção 4 (inclui o presidente).

## Configurações (decidido pelo Victor em 30/11)

Bloco **Notificações** na tela de Configurações que já existe (membro e RH):

```
Notificações
  Ativar neste aparelho            [Ativar]   ← pede a permissão do navegador
  Receber notificações             [ligado]   ← desligado: nada chega
    Sede aberta                    [ligado]
    Sede fechada                   [ligado]
    Sede vazia há 2h               [ligado]
    Cronômetro ligado              [ligado]
    Cronômetro perto do limite     [ligado]
    Lembrete de meta               [ligado]   ← só para quem tem meta
    Entrada no pódio               [ligado]   ← só para quem tem meta
    Requerimento respondido        [ligado]   ← só para quem tem meta
    Novo requerimento              [ligado]   ← só RH
    Cronômetro para revisar        [ligado]   ← só quem revisa
```

- Tudo começa ligado. Cada pessoa vê só os avisos que pode receber.
- **A escolha vale para a pessoa**, em todos os aparelhos.
- "Ativar neste aparelho" é por aparelho (celular, computador). No iPhone fora do app instalado, o bloco explica que é preciso instalar pela Tela de Início (o botão "Instalar app" já existe).
- Sem horário silencioso (decisão do Victor: quem se incomodar desliga).

## Restrições

- **iPhone:** só recebe quem instalou o app na Tela de Início (iOS 16.4 ou mais novo), e as notificações chegam **sem botões**.
- **Plano gratuito do Supabase**, nos dois projetos (`horas-dev` e `horas-prod`, mesma organização). Cota de 500 mil chamadas de função por mês para a organização; a estimativa é de poucos milhares. O plano gratuito não cobra se passar.
- O `pg_cron` **já roda** nos dois projetos (`encerrar-cronometros-esquecidos`, a cada 5 minutos). O `pg_net` ainda não está ligado.
- O `public/sw.js` só é registrado no site publicado (`registrarServiceWorker`, `import.meta.env.PROD`). Teste de verdade: no site de teste (`astro-clock-xi.vercel.app`, `horas-dev`), não no `npm run dev`.
- `db push` não roda no `horas-dev` enquanto as migrações da B15 e da B16 não estiverem no GitHub: aplicar pelo arquivo + `migration repair`, como na sede aberta.
- A sede aberta ainda **não está no `horas-prod`**: os avisos 1 a 3 dependem dela lá.
- Funções e telas atrás das chaves `temSede` e `temRequerimentos` (`src/compartilhado/recursos.ts`) seguem essas chaves.

## Caminhos considerados

- **A. Tudo no Supabase, com a notificação padrão da web (escolhido pelo Victor em 30/11).** Aparelhos guardados numa tabela; uma função no servidor do Supabase (Edge Function) envia, assinada com uma chave nossa (VAPID). Avisos na hora disparados pelo banco; avisos com horário pelo `pg_cron`. Sem conta nova, sem serviço de fora, e é a mesma peça que depois manda o e-mail do requerimento (G8). Contra: a entrega mais trabalhosa até agora, e uma chave secreta guardada no Supabase.
- **B. Serviço pronto (OneSignal ou Firebase).** Envio e painel prontos, mas é mais uma conta, os nomes passam por fora e o banco ainda precisa avisar o serviço. Descartado.
- **C. Só com o app aberto.** Não precisa de servidor, mas quem está com o app fechado não recebe "Bernardo abriu a sede", que é o principal. Descartado.

## Como vai ser feito

### Peças

1. **Aparelhos.** Tabela com a inscrição de cada aparelho (o endereço de entrega e as duas chaves que o navegador gera), de quem é e quando foi usada. A pessoa só vê, cria e apaga as próprias. Inscrição que o serviço de entrega recusa como vencida (404/410) é apagada no envio.
2. **Preferências.** Por pessoa: o botão geral e um por tipo de aviso. Sem linha = ligado. Só a própria pessoa lê e muda.
3. **Fila de avisos.** Cada aviso a mandar vira uma linha: destinatário, tipo, texto, para onde o toque leva, e uma **chave de repetição** única (ex.: `pódio:2026-12:setor`, `cronômetro-3h:<id do registro>`, `sede-vazia:<id da abertura>:<n>`). A chave única é o que garante "não manda duas vezes". A linha guarda também quando foi enviada. Nada é apagado na hora (dá para conferir o que saiu); limpeza dos enviados antigos fica com quem constrói.
4. **Função que envia** (Edge Function, primeira do projeto). Pega o que está na fila e não foi enviado, manda para cada aparelho da pessoa e marca como enviado. As preferências, se a pessoa está ativa e se tem aparelho são conferidos quando o aviso entra na fila (`enfileirar_notificacao`); a função só envia o que está na fila. A chave privada VAPID fica como segredo da função.
5. **Disparo.**
   - **Na hora (1, 2, 4 ao ligar, 5 ao ir para revisão, 8, 9, 10):** gatilhos nas tabelas que já existem põem o aviso na fila e chamam a função pelo `pg_net`, sem esperar a resposta (o botão do site não fica mais lento).
   - **Com horário (3, 4 com 3h, 5 com 1h antes, 6, 7):** uma tarefa nova do `pg_cron`, **a cada 5 minutos**, põe na fila o que venceu e chama a função. A mesma tarefa também reenvia o que ficou na fila por falha.
6. **No aparelho (`public/sw.js`).** Recebe e mostra a notificação; trata o toque e os botões abrindo o app na página certa (ex.: a página Sede; o Início com a ação de parar o cronômetro). O app executa a ação já logado e mostra a confirmação.
7. **No site.** Bloco Notificações em Configurações; funções de dados novas em `src/compartilhado/api/` com versão falsa na demonstração (na demonstração o botão "Ativar neste aparelho" não inscreve nada).

### Onde cada aviso nasce

| # | Origem |
|---|---|
| 1, 2 | gatilho em `aberturas_sede` (abrir; fechar por alguém). Fechamento automático à meia-noite não avisa |
| 3 | `pg_cron`: sede aberta, sem ninguém presente, e a última presença (ou a abertura) terminou há 2h ou mais; uma chave por abertura e por rodada de 2h |
| 4 | gatilho ao ligar o cronômetro (`registros`, origem `cronometro`, sem fim); `pg_cron` com 3h |
| 5 | `pg_cron` 1h antes do limite; gatilho quando o registro passa a `precisa_revisao` |
| 6 | `pg_cron` às quintas 17h e domingos 10h (Brasília; o `pg_cron` usa UTC: 20h e 13h) |
| 7 | `pg_cron` olha o ranking do mês corrente (`ranking_interno`) |
| 8 | gatilho ao criar um requerimento |
| 9 | gatilho quando `responder_requerimento` muda a situação |
| 10 | o mesmo gatilho do 5 (passou a `precisa_revisao`) |

### Configuração que o Victor faz (uma vez por projeto)

- Gerar o par de chaves VAPID (a IA passa o comando).
- Guardar a chave privada como segredo da função e a pública no site (variável `VITE_…` na Vercel e no `.env`).
- Publicar a função (`supabase functions deploy`).
- Guardar no Vault do Supabase o endereço da função e o segredo que o `pg_net` usa para chamá-la.
- Aplicar as migrações no `horas-prod`, como hoje.

### Entrega em 3 partes (cada uma com seu plano, na ordem)

1. **Base + sede:** aparelhos, preferências, fila, função, `sw.js`, bloco em Configurações, `pg_net`, tarefa do `pg_cron`, avisos **1 e 2**.
2. **Com horário:** avisos **3, 4, 5 e 10**, botões **Fechei**, **Continua aberta** e **Parar**. Junto, os ajustes que a revisão da parte 1 deixou para antes dos avisos pessoais (ver "Parte 2: decisões de 30/11").
3. **Resto:** avisos **6, 7, 8 e 9**.

### Testes

- Suíte SQL nova em `supabase/testes/` para cada parte: quem entra na fila, quem não entra (quem fez, desligado, inativo, sem meta), chave de repetição barrando o segundo aviso, horários do `pg_cron` com hora simulada. As suítes existentes continuam passando.
- A entrega real (função + aparelho) é conferida à mão no site de teste: Android/Chrome, computador e iPhone com o app instalado.

### Documentos

- `regras-de-negocio.md`: seção nova "Notificações" (a lista, quem recebe e as configurações) e tirar "notificações" da Fase 2 (seções 14 e a linha da Fase 2).
- `planejamento-novembro.md`: tirar "notificações" da Fase 2.
- `arquitetura.md`: tabelas novas, a função do servidor, os segredos e as funções de dados novas no contrato.
- `andamento-fase-0.md`: o que foi feito e o que falta aplicar no `horas-prod`.

## Decisões da IA (para o Victor conferir)

- Quem abriu ou fechou a sede não recebe o próprio aviso (1 e 2).
- O aviso 4 "ao ligar" chega também no aparelho em que a pessoa acabou de ligar (decidido pelo Victor na lista; serve para o cronômetro ficar visível na barra de notificações).
- "Todas as pessoas ativas" nos avisos 1 e 2 inclui diretores e o presidente (qualquer pessoa ativa abre a sede).
- "Todo o RH" no aviso 8 = perfil `rh` + **quem dirige o RH** (seção 5: os poderes de diretor do RH vêm da diretoria, inclusive para o presidente). Ler a seção 7 ao pé da letra (perfis `rh` e `diretor_rh`) deixaria de fora a presidente, que hoje dirige o RH e é quem responde os pedidos. O texto da seção 7 é ajustado para dizer isso.
- Sair da conta no aparelho apaga a inscrição dele (o aparelho para de receber os avisos daquela pessoa).
- Duas execuções da função ao mesmo tempo não mandam o mesmo aviso duas vezes (cada execução trava as linhas que pega).
- Cronômetro dividido na meia-noite gera um aviso só (vale o registro original).
- **Continua aberta** não chama o servidor: o aviso volta sozinho em 2h se a sede seguir vazia.
- O fechamento automático da meia-noite não gera o aviso 2.
- O aviso 5 "foi para revisão" também sai quando a própria pessoa para um cronômetro com mais de 10h (vai para revisão do mesmo jeito).
- Primeiro nome nos textos ("Bernardo abriu a sede").
- Tarefa do `pg_cron` a cada 5 minutos: os avisos com horário podem sair até 5 minutos depois (ex.: lembrete de meta entre 17h e 17h05).

## Parte 2: decisões de 30/11

- **Avisos guardados por 30 dias** (decidido pelo Victor): cada linha da fila (quem recebeu, texto, quando) é apagada 30 dias depois de criada, enviada ou não. Só serve para investigar "não recebi". Não mexe no histórico da sede, nas horas nem nas notificações que já estão nos celulares.
- Decisões da IA:
  - O aparelho é confirmado para quem está logado **ao entrar no app** (não só ao abrir Configurações): fecha o caso do navegador compartilhado antes dos avisos pessoais.
  - **Quem é desativado tem os aparelhos apagados na hora.**
  - Ao **parar o cronômetro no app**, o aviso "Cronômetro ligado" some daquele aparelho. Nos outros, tocar em **Parar** num aviso antigo só mostra "nenhum cronômetro ligado".
  - O aviso de 3h substitui o "ao ligar" na tela (mesmo grupo de notificação), para não empilhar.
  - No iPhone (sem botões): tocar no aviso 3 abre a página Sede; no aviso 4, o Início (onde fica o cronômetro).
  - O aviso 3 diz há quanto tempo a sede está vazia ("há 2h", "há 4h"...).
  - O limite do cronômetro (hoje 10h) vira uma função do banco usada pelo corte, pela tarefa que encerra e pelo aviso 5, para não ficar repetido em três lugares.

## O que fica para quem constrói

- Nomes de tabelas, colunas e funções; índices; RLS seguindo o padrão (sem leitura direta onde não precisa; funções `security definer` com `search_path = ''`; erros com `P0002`).
- A biblioteca de envio na Edge Function (ex.: `npm:web-push`) e o formato exato da mensagem.
- Como o `pg_net` se autentica na função (segredo no Vault).
- Textos de ajuda do bloco Notificações, seguindo o visual de Configurações.

## Parte 3: decisões de 01/12

Avisos 6 (lembrete de meta), 7 (entrada no pódio), 8 (novo requerimento) e 9 (requerimento respondido).

- **Pódio só entre 8h e 22h** (decidido pelo Victor): o aviso 7 é conferido na rodada de 5 minutos, mas só sai das 8h às 22h (Brasília). Fora disso, espera até as 8h. Na 2ª segunda-feira do mês, quem já está no pódio recebe às 8h. Os outros avisos seguem sem horário silencioso.
- **Caminho** (o mesmo da parte 2; o Victor aprovou em 01/12): 8 e 9 por um gatilho em `requerimentos`; 6 e 7 dentro de `avisos_com_horario()`. Tarefas separadas no horário exato foram descartadas (uma execução que falha perde o lembrete do dia); avisar o pódio a cada lançamento de horas também (recalcularia o ranking a cada Iniciar/Parar e não respeitaria a janela de 8h a 22h).
- Decisões da IA:
  - **6:** sai na primeira rodada a partir de quinta 17h e de domingo 10h (chave por semana e por dia: `lembrete_meta:<segunda>:quinta` / `:domingo`), então uma rodada que falha é coberta pela seguinte e ninguém recebe duas vezes. O texto fala só do que falta: "Faltam 3h no total e 2h na sede para a meta da semana"; "Faltam 2h na sede…" quando o total já foi cumprido; "Faltam 3h no total…" quando a sede já foi cumprida ou a semana é só remoto. Horas arredondadas para cima em meia hora ("1h30"). Só pessoas com `elegivel`, não dispensadas e que não cumpriram. Toque abre `/membro`.
  - **7:** compara o ranking do mês corrente (`ranking_interno`, com as mesmas condições do `podio_do_mes`: mais de 0h e não dispensado) com quem já foi avisado; EJ até a 5ª posição, setor até a 3ª. Chave `podio:<mês>:ej` / `podio:<mês>:setor`: uma vez por mês para cada pódio. Quem entra nos dois pódios ao mesmo tempo recebe dois avisos. Texto: "Você entrou no pódio do setor (2º)" / "Você entrou no pódio da EJ (4º)". Toque abre `/membro/ranking`.
  - **8:** "Novo requerimento de Bernardo" (primeiro nome) para o perfil `rh` e quem dirige o RH, ativos, **menos quem pediu** (quem é `rh` e abre o próprio pedido não recebe). Nunca leva o motivo nem o anexo. Toque abre `/rh/requerimentos`.
  - **9:** "Seu requerimento foi aprovado" / "Seu requerimento foi reprovado: <motivo da resposta>" (o motivo cortado em 120 caracteres). Sai quando a situação deixa de ser `pendente`. Toque abre `/membro/requerimentos`.
  - Em Configurações: Lembrete de meta, Entrada no pódio e Requerimento respondido para quem tem meta (`membro` e `rh`); Novo requerimento para quem recebe o aviso 8.
  - Corrigir a tabela da seção 16 do `regras-de-negocio.md`: avisos 3, 4, 5 e 10 "no ar desde 01/12".
