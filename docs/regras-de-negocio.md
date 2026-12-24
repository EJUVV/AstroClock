# Regras de negócio — AstroClock (EJUVV)

Fonte única das regras do sistema. Código, banco e telas seguem este documento. Se uma regra não está aqui, ela não foi decidida: pergunte antes de implementar.

Itens marcados com **[PENDENTE]** ainda não foram decididos. Itens marcados com **[FASE 2]** são regras decididas, mas que só serão implementadas depois do piloto (ver seção 14).

Última revisão: 24/12/2026 (líder do projeto: nomes dos selos, seção 12, e semanas que as férias podem mudar, seção 1). Antes, 30/11/2026 (líder do projeto: notificações, seção 16, e quem é "todo o RH", seção 7). Antes, 29/11/2026 (líder do projeto: setor Diretoria, seção 6; limite de datas do requerimento e nome do anexo apagado, seção 7). Antes, 12/11/2026 (líder do projeto, na revisão da B7: quem revisa cronômetro, quem lê a auditoria, fim do cronômetro e do registro manual). Antes, 09/11/2026 (respostas do líder do projeto sobre férias, ranking, selos, presença e retenção) e 07/11/2026, com as regras da conversa com a diretora de RH (perfis de diretor e presidente, requerimento e anexo). As respostas anteriores dela são de 27/10/2026.

## 1. Meta semanal

- A semana vai de **segunda 00:00 a domingo 23:59**, no horário de Brasília (`America/Sao_Paulo`).
- **Só os perfis `membro` e `rh` têm meta.** Os diretores (`diretor_rh`, `diretor_setor`) e o `presidente` não registram horas e ficam fora do cálculo semanal, do ranking e das médias.
- Cada membro com meta precisa, na semana:
  - de pelo menos **10h no total** (sede + online), **E**
  - de pelo menos **5h na sede**.
- As duas condições são obrigatórias. **Horas online não compensam horas faltantes na sede.**
- A presença na sede é **autodeclarada**: o membro escolhe `sede` ou `online` em cada registro.
- As metas (10h e 5h) são editáveis **somente pelo diretor do RH**, com histórico. O diretor **escolhe a semana** em que a nova meta começa: pode ser a semana seguinte ou uma mais adiante, nunca a atual nem uma passada. A meta vale até a próxima alteração programada. **Cada semana usa a meta vigente naquela semana** (a meta não é aplicada retroativamente).
- O diretor do RH pode **cancelar uma meta programada** (lançada por engano), **só de semanas que ainda não começaram**. A meta cancelada fica guardada no histórico, mas some da lista e deixa de valer; volta a valer a meta anterior. Nada é apagado. Decidido pelo líder do projeto em 25/11/2026.
- A meta é igual para todos os setores.
- **Feriados não mudam a meta**: a semana com feriado continua com 10h no total e 5h na sede.

### Férias

- **Só o diretor do RH** cadastra no sistema as datas de início e fim de cada período de férias.
- Durante as férias, a meta é de **5h no total**, e **não há exigência de horas na sede** (as horas contam como remotas).
- **Semana parcialmente em férias** (ex.: as férias começam numa quarta): vale a **meta de férias** na semana inteira. Respondido pelo líder do projeto em 09/11/2026.
- **A semana atual e as passadas não mudam** (igual às metas): as férias só podem começar da semana seguinte em diante. Férias que ainda não começaram podem ser canceladas; as que já começaram só trocam a data do fim, a partir da semana atual. Decidido pelo líder do projeto em 24/12/2026.

### Férias durante o piloto

Decidido pelo líder do projeto em 28/10/2026 e confirmado em 01/11/2026, enquanto a regra de férias não existia no sistema (ela existe desde 24/12/2026: agora as férias são cadastradas pelas datas, como acima):

- O **diretor do RH especifica, semana a semana, qual é a meta**: **5h no total e 0h na sede** a partir da semana em que as férias começam e, depois, 10h e 5h a partir da semana da volta. As duas mudanças podem ser programadas de uma vez, com antecedência.
- Como toda alteração de meta, vale **para todos**.
- Por isso, a meta de sede pode ser **0**.
- Férias deste fim de ano: **dezembro e janeiro**, por padrão. As datas podem ser ajustadas pelo diretor do RH.

## 2. Registros de horas

- Duas formas de registrar:
  - **Manual:** sempre com **horário de início e de fim** (não existe registro só pela duração). O fim **não pode ser no futuro**. Decidido pelo líder do projeto em 12/11/2026.
  - **Cronômetro:** iniciar e parar. O fim é sempre **o horário em que a pessoa clica em parar** (hora do servidor): não dá para escolher outro horário ao parar. Decidido pelo líder do projeto em 12/11/2026.
- Cada registro tem: início, fim, local (`sede` ou `online`), **descrição obrigatória**, origem (`manual` ou `cronometro`).
- Não há categorias nem duração mínima.
- O formulário mostra o aviso fixo: **"Não registre reuniões e eventos."** É uma regra por acordo; o sistema não bloqueia.
- **Sobreposição bloqueada:** dois registros do mesmo membro não podem se sobrepor no tempo. Garantido no banco (exclusion constraint).
- **Virada da meia-noite:** um registro que passa da meia-noite é dividido em dois, um para cada dia.
- **Nada é apagado:** registros são cancelados, nunca excluídos.

## 3. Prazos de edição

- O membro pode **editar e cancelar** um registro até **7 dias depois de criá-lo** (a contagem começa no momento em que o registro foi feito).
- O membro só pode **lançar** horas de até **7 dias atrás** (ex.: em 26/10, de 19/10 em diante). Para datas anteriores, procura o RH. Confirmado pela diretoria de RH em 27/10/2026.
- Depois de 7 dias, **só o RH** pode alterar.
- Quando o RH altera ou cancela um registro de outra pessoa, **o motivo é obrigatório**. O membro **não é avisado** (confirmado em 09/11/2026).
- O RH também pode **lançar horas para outro membro**, inclusive de mais de 7 dias atrás, com **motivo obrigatório**.
- "RH" aqui são os perfis `rh` e `diretor_rh`. O `presidente` e o `diretor_setor` não lançam, alteram nem cancelam registros de outras pessoas.
- Cada correção do RH (e cada revisão de cronômetro) fica guardada num **histórico (auditoria)**: quem fez, quando, o motivo, como estava antes e como ficou. Leem esse histórico: `rh`, `diretor_rh` e `presidente`. O membro e o `diretor_setor` não leem. Decidido pelo líder do projeto em 12/11/2026.
- Garantido no banco, não só na tela.

## 4. Cronômetro

- O horário de início fica guardado **no servidor** (o cronômetro continua correto se a pessoa fechar a página ou trocar de aparelho).
- Um cronômetro ativo é um registro **sem horário de fim**.
- **Só um cronômetro ativo por membro.**
- Encerra **sozinho após 10h** e o registro fica **sinalizado para revisão**.
- Enquanto está em revisão, o registro **não conta na meta**.
- Quem do RH pode revisar: `rh`, `diretor_rh` e `presidente`:
  - **aprovado** (o trabalho foi realmente feito): o registro passa a contar na meta;
  - **reprovado**: o registro é **cancelado**.
- [PENDENTE] O limite de 10h será reavaliado no piloto.
- O `diretor_setor` **não revisa** cronômetros. Decidido pelo líder do projeto em 12/11/2026 (em 09/11 ele revisaria os do próprio setor; isso foi retirado).

## 5. Perfis e acesso

Definido com a diretora de RH em 07/11/2026.

| Perfil | Tem meta | Pode |
| --- | --- | --- |
| `membro` | Sim | Registrar e ver as próprias horas e o próprio progresso |
| `rh` | Sim | Tudo do membro + painel do RH: ver todos os membros, desativar membros e mudar de setor, ver requerimentos e anexos, revisar cronômetros, lançar, alterar e cancelar registros de outros membros (com motivo) |
| `diretor_rh` | Não | Painel do RH com tudo do `rh` + **cadastrar membros**, **alterar perfis**, **alterar as metas**, **cadastrar as férias** e **responder requerimentos** |
| `diretor_setor` | Não | Painel do RH **só com os membros dos setores que dirige** (um ou vários; ver "Diretorias acumuladas" abaixo): acompanhar horas, metas e quem ficou abaixo. Não vê requerimentos nem anexos, não corrige registros e não revisa cronômetros |
| `presidente` | Não | Painel do RH com **todos os membros**, inclusive requerimentos e anexos. Revisa cronômetros e lê a auditoria. Não corrige registros |

- Acessam o painel do RH: `rh`, `diretor_rh`, `diretor_setor` e `presidente`. Só o `membro` não acessa.
- O painel do membro (registrar horas) é de quem tem meta: `membro` e `rh`.
- **Diretorias acumuladas.** Decidido pelo líder do projeto em 26/11/2026:
  - **Cada setor tem no máximo um diretor, mas uma pessoa pode dirigir vários setores** (por exemplo, quando uma diretoria fica vaga e outra pessoa assume até chegar o titular). Quem acumula tem, em cada setor, os mesmos poderes do titular.
  - **Diretor do RH = quem dirige o setor RH**, inclusive o `presidente`. Os poderes de diretor do RH vêm da diretoria registrada, não do perfil `diretor_rh` sozinho.
  - Só podem dirigir setores os perfis `diretor_setor`, `diretor_rh` e `presidente`. O `membro` e o `rh` não.
  - **Registram e tiram diretorias** quem dirige o setor RH e o `presidente`. Se o RH estiver vago, o presidente registra (inclusive a si mesmo). Atribuir um setor que já tem diretor troca o diretor.
  - Quem dirige vários setores vê, no painel do RH, os membros, as horas e o ranking de todos eles.
  - Quem é desativado, ou deixa de ter perfil de diretor ou de presidente, **perde as diretorias automaticamente**.
  - **Desativar um setor encerra a diretoria dele** automaticamente (o histórico fica). Reativar o setor não devolve o diretor: o setor volta vago, até alguém ser atribuído. Decidido pelo líder do projeto em 26/11/2026.
  - Fica guardado **quem dirigiu cada setor e quando** (histórico).
  - O cargo aparece completo na tela, por exemplo "Diretor de Projetos e Comercial" ou "Presidente · diretor do RH".
- A EJ inteira tem **um único `presidente`**. Confirmado pelo líder do projeto em 09/11/2026.
- **Login apenas com Google**, com contas `@ejuvv.com` (Google Workspace). Não há senha própria nem recuperação de senha. O login **fica salvo** no aparelho, para a pessoa não precisar entrar toda vez.
- Só entra quem está **cadastrado e ativo** na tabela `membros`. Quem não está cadastrado vê "Acesso negado, procure o RH".
- **Só o diretor do RH altera o perfil** de alguém.
- **Só o diretor do RH** cadastra membros. Desativar e mudar de setor: `rh` e `diretor_rh`.
  - **Exceção, só na carga inicial do piloto:** o líder do projeto cadastra de uma vez, direto no banco, os membros da lista do RH (logo depois da B14). Daqui em diante, cadastrar e desativar é com o diretor do RH, pelo site. Decidido pelo líder do projeto em 29/11/2026.
- O primeiro diretor do RH é cadastrado diretamente no banco pelo líder do projeto: além do cadastro, ele marca o setor RH e registra a diretoria do RH dessa pessoa (sem a diretoria, o perfil `diretor_rh` sozinho não dá os poderes do RH). Passo a passo na B14 (`tarefas-semanas-2-a-4.md`).
- Quem tem perfil `rh` também registra horas e **está sujeito à meta**. O `diretor_rh` não.

## 6. Membros e setores

- Setores iniciais: **Projetos, Comercial, RH, Marketing, Gestão e Qualidade** (tabela editável pelo diretor do RH e pelo presidente, como no protótipo; confirmado em 09/11/2026).
- Cada membro pertence a **um setor**. Mudanças de setor ficam em histórico.
- Diretores e o presidente podem **dirigir vários setores** (seção 5), mas, como todo membro, **pertencem a um só**. Decidido pelo líder do projeto em 26/11/2026.
- **Setor Diretoria:** o presidente e os diretores que só ocupam cargos (por exemplo, quem acumula diretorias vagas) pertencem ao setor **Diretoria**. Só os perfis `diretor_setor`, `diretor_rh` e `presidente` ficam nele. **Ninguém dirige** a Diretoria (ela nunca aparece como vaga) e ela fica **fora do ranking dos setores, dos gráficos e dos filtros por setor**. O cargo continua vindo do perfil e das diretorias: presidência e diretoria são cargos diferentes, e a pessoa aparece como, por exemplo, "Presidente · diretora do RH, Marketing e Gestão e Qualidade". Para rebaixar alguém que está na Diretoria a `membro` ou `rh`, muda-se o setor antes. Decidido pelo líder do projeto em 29/11/2026.
- **Membro novo:** a meta começa a valer na **semana seguinte** ao cadastro.
- **Membro desativado** (saiu da EJUVV):
  - não consegue mais entrar no sistema;
  - **não conta** na semana em que foi desativado nem nas seguintes;
  - mantém todo o histórico, que **só o RH** consegue ver.
- O histórico de quem saiu **fica no sistema**, a menos que comece a pesar no desempenho. Respondido pelo líder do projeto em 09/11/2026.

## 7. Requerimento de ausência

Substitui a antiga "dispensa de semana inteira registrada pelo RH".

- O membro abre um **requerimento** no sistema: escolhe as datas num calendário e escreve o **motivo** (o que vai ter na semana que o impede de ir à sede ou de trabalhar).
- Só quem tem meta abre requerimento (`membro` e `rh`).
- O requerimento pode ter um **anexo** (atestado ou comprovante). Só quem enviou, o RH (`rh` e `diretor_rh`) e o `presidente` conseguem abrir o arquivo. O `diretor_setor` não. Como pode conter dado de saúde, o arquivo nunca fica público.
- Não há prazo de antecedência.
- **Limite de datas:** o início pode ser **até 30 dias antes** do dia do pedido (atestado que chega depois) e o fim **até 90 dias depois**. Uma ausência maior pede um novo requerimento depois. Decidido pelo líder do projeto em 29/11/2026.
- **Pode cobrir várias semanas** de uma vez.
- **Vale para a semana inteira**, mesmo se pegar só parte dela (ex.: de quarta a sexta).
- Dois tipos:
  - **Só remoto** (não consegue ir à sede, mas consegue trabalhar): a exigência de sede some e a meta da semana passa a ser **só remota**, com o total normal (10h fora das férias).
  - **Ausência total** (não consegue trabalhar): a meta da semana é **totalmente dispensada**.
- Ao enviar, **todo o RH** recebe uma notificação por e-mail. "Todo o RH" = perfil `rh` + **quem dirige o RH** (seção 5: os poderes de diretor do RH vêm da diretoria, inclusive para o `presidente`). Ajustado em 30/11/2026, com o desenho das notificações: lido ao pé da letra (perfis `rh` e `diretor_rh`), deixaria de fora quem dirige o RH sem ter o perfil `diretor_rh`.
- **Só o diretor do RH aprova ou reprova** no sistema. Só requerimento aprovado muda a meta.
- **Ninguém aprova o próprio requerimento.** Quem tem perfil `rh` abre requerimento como qualquer membro, e ele é respondido pelo diretor do RH.
- A **reprovação exige um motivo**, que vai **por e-mail para o membro**.
- Na **aprovação**, o membro **também é avisado** por e-mail. Respondido pelo líder do projeto em 09/11/2026.
- **Na aprovação, o anexo é apagado** (pode ter dado de saúde). Na reprovação, ele fica guardado por **um mês** e depois é apagado. Respondido pelo líder do projeto em 09/11/2026. Quando o arquivo é apagado, **o nome original do arquivo também é apagado** (o nome pode ter dado de saúde); o pedido continua no histórico. Decidido pelo líder do projeto em 29/11/2026.
- O anexo é **obrigatório em casos de saúde** ou parecidos (atestado, comprovante). O sistema não sabe sozinho o tipo do motivo: o formulário avisa, e o diretor do RH confere antes de aprovar. Respondido pelo líder do projeto em 09/11/2026.
- O membro continua registrando horas normalmente.
- A semana com ausência total aprovada **fica fora do cálculo do percentual** e **não conta como descumprimento**.
- O caminho para ser dispensado continua sendo **o requerimento**: o RH não registra dispensa direta. Respondido pelo líder do projeto em 09/11/2026.

## 8. Cálculos

- **Cumpriu a semana** = horas totais ≥ meta total **E** horas na sede ≥ meta sede (metas vigentes na semana, já ajustadas por férias e requerimentos aprovados), e a semana não está totalmente dispensada.
- Só contam registros não cancelados e que não estão em revisão.
- **Percentual de presença** = membros que cumpriram ÷ (membros elegíveis − dispensados). É **por membros, não por horas**.
- Membros elegíveis em uma semana: ativos, com perfil `membro` ou `rh`, e cuja meta já começou a valer (cadastrados antes daquela semana).
- **Médias por membro na semana** (painel do RH): média de horas totais, média de horas na sede e média diária (horas totais ÷ 5 dias úteis). Não contam quem teve a semana dispensada.
- O painel do RH pode **filtrar por setor**. O `diretor_setor` vê sempre só os setores que dirige.
- Horas acima de 10 valem só para a própria semana (não acumulam para a seguinte), mas **entram nos totais** de mês, trimestre e ano.
- **Semana entre dois meses** conta para o mês da **segunda-feira**. Trimestre e ano seguem o calendário normal.
- Os totais **nunca são armazenados**: sempre calculados a partir dos registros.

## 9. Ano e histórico [FASE 2]

- O ano é o **ano civil** (janeiro a dezembro).
- As métricas do membro (totais, ranking, progresso) são **por ano**: na virada do ano começam do zero, e as horas do ano anterior não interferem no ano atual.
- Nada é apagado na virada do ano: o membro vê o próprio **histórico separado por ano**.
- Os **selos não se perdem** na virada do ano (seção 11).

## 10. Advertência e destaques

- O sistema **só sinaliza** quem ficou abaixo da meta.
- O RH vê em destaque quem ficou **abaixo da meta 2 semanas seguidas ou mais**.
- A decisão sobre advertência é do RH ou da diretoria, **fora do sistema**.

## 11. Painel do membro: indicadores

- A situação da semana fica explícita:
  - semana encerrada **sem a meta**: **vermelho**;
  - semana em andamento ainda sem a meta: um indicador de que **ainda não cumpriu**;
  - semana em que a pessoa ainda não tinha meta (a meta começa na semana seguinte à entrada, seção 8): **"Sem meta"**, neutro, nunca vermelho (27/11/2026, na revisão da G11).
- Barras de **quanto do tempo já passou**: do dia, da semana, do mês e do ano (em %), para o membro comparar com as próprias horas.
- **Gráfico de barras** com as horas feitas por dia. [PENDENTE] Outros gráficos e o conteúdo dos relatórios: há proposta em [`pauta-diretora-rh.md`](pauta-diretora-rh.md), a definir depois.
- No "% que bateu a meta de sede", quem está com requerimento "só remoto" aprovado **fica fora da conta**.

## 12. Ranking e selos

### Ranking

- Objetivo: motivar os membros a registrar mais horas. Ninguém vê quem está no fim, só o RH, a presidência e o diretor do setor (lista completa). Exceção: ao abrir um setor no ranking dos setores, todos veem as horas de cada membro dele (abaixo, 17/12/2026).
- Período: **mês**. A semana conta no mês da segunda-feira.
- Entra no ranking do mês quem é elegível (seção 8) em pelo menos uma semana do mês que já tenha meta. Diretores e presidência ficam de fora.
- Ordem: **horas totais**; desempate por **horas na sede**; depois, **quem chegou primeiro** (quem terminou antes, no mês, o último registro que conta); dispensados no fim.
- **Ninguém divide posição:** cada pessoa tem a sua (1º, 2º, 3º...), também no pódio. Se empatar em tudo, vale a ordem alfabética do nome. Decidido pelo líder do projeto em 27/11/2026 (antes, o empate nas horas totais e na sede dividia a posição).
- No ranking do mês, "dispensado" é quem teve **todas as semanas do mês** dispensadas.
- **O RH** (`rh`, `diretor_rh`) e o `presidente` veem o ranking completo.
- O `diretor_setor` vê o ranking dos **setores que dirige** (a posição dentro de cada setor). Respondido pelo líder do projeto em 09/11/2026 (era o próprio setor; com as diretorias acumuladas, de 26/11/2026, vale para cada setor que dirige).
- **O membro** (e o `rh`, no próprio painel de membro) vê o **pódio da EJ (5 primeiros)** e o **pódio do setor (3 primeiros)**, com **nome, setor e horas**, e a própria posição na EJ e no setor, com quantas horas faltam para entrar no pódio. O pódio mostra só quem tem horas no mês, no máximo 5 na EJ e 3 no setor. Decidido pelo líder do projeto em 24/11/2026 (pódio sem posição repetida: 27/11/2026).

### Ranking dos setores

- Todos os setores ativos, ordenados pela **média de horas totais por membro no mês**; desempate pela média de horas na sede e, se ainda empatar, pelo nome do setor. Sem posição repetida (27/11/2026).
- A média conta os membros que entram no ranking do setor, **sem os dispensados**. Setor sem ninguém que conte não aparece. **Setores pequenos aparecem normalmente**, por menos membros que tenham (decidido pelo líder do projeto em 27/11/2026).
- **Todos veem** (membros, diretores, RH e presidência), num gráfico de barras e numa lista. Decidido pelo líder do projeto em 24/11/2026.
- **Ao abrir um setor**, aparecem as horas que cada membro dele somou no mês (total e na sede), para valorizar a contribuição de cada um em setores grandes, onde a média quase não muda. Entram todos os que entram no ranking do setor, **inclusive os dispensados**. Mostra **só o nome e as horas**: não mostra quanto cada um pesou na média nem quem foi dispensado. **Qualquer pessoa logada pode abrir qualquer setor.** Respondido pelo líder do projeto em 17/12/2026 (pedido de 04/12/2026).

### Selos

- O membro ganha selos ao atingir **50, 100, 200 e 400 horas**: **Cadete** (50 h), **Astronauta** (100 h), **Comandante** (200 h) e **Lenda Estelar** (400 h). Nomes confirmados pelo líder do projeto em 24/12/2026.
- As horas contam **desde a entrada na EJUVV** (não zeram na virada do ano). Os selos são de **horas totais** (sede + online).
- Os selos aparecem junto da foto de perfil e são **visíveis para todos**.
- A foto é a da conta Google, e **a pessoa pode trocá-la no sistema**.
- Os outros membros veem os selos **no perfil** da pessoa e numa marca junto ao nome, no ranking e na lista de quem está na sede. Respondido pelo líder do projeto em 09/11/2026.

## 13. Presença na sede em tempo real

- Botão para o membro **avisar que está na sede** agora. Ele **não** registra horas: só informa a presença.
- O membro **desmarca** quando sai. Se esquecer, **o sistema desmarca sozinho**.
- **Todos os membros** veem quem está na sede no momento, com nome e setor.
- Lembrete: se a pessoa lançar horas e ainda estiver marcada como "na sede", o sistema lembra de desmarcar.
- O sistema desmarca sozinho **à meia-noite** (horário de Brasília).

### Sede aberta ou fechada (decidido pelo líder do projeto em 30/11/2026)

- A sede tem estado próprio, separado da presença: **aberta** ou **fechada**, com quem abriu e quando, e quem fechou e quando. Todos veem.
- Quem tem a chave abre e tranca, e isso varia: **qualquer pessoa cadastrada e ativa** aperta "Abri a sede" ou "Fechei a sede" (inclusive diretores e presidente). Quem abre já fica presente. Dá para fechar sem estar marcado.
- **Fechar a sede tira da presença** todos que estavam marcados.
- "Estou na sede" só com a sede aberta; com ela fechada, o sistema pergunta se foi a pessoa que abriu.
- Quando **a última pessoa sai**, o sistema pergunta se ela trancou: se sim, a sede fecha; se não, a sede **continua aberta e vazia** (ex.: quem abriu foi almoçar).
- Sede esquecida aberta **fecha sozinha à meia-noite** (Brasília).

## 14. Escopo do piloto

O piloto deve funcionar por **pelo menos 1 mês**, com testes durante o uso (fim de ano, então o aproveitamento será menor).

Escopo decidido pelo líder do projeto em 27/10/2026. Prioridades e cronograma em [`planejamento-novembro.md`](planejamento-novembro.md).

**Entra no piloto:**
- Login, perfis, setores, metas com histórico.
- Registro manual e cronômetro, prazos, sobreposição, revisão de cronômetro.
- Requerimento de ausência (o membro envia, o RH aprova ou reprova), com anexo e e-mail para o RH.
- Cálculo semanal.
- Painel do membro: barras sede x/5h e total x/10h, indicador de meta (vermelho / ainda não cumpriu), barras de tempo (dia, semana, mês, ano), gráfico de horas por dia, resumo, grade de semanas do mês, histórico.
- Painel do RH: visão geral com % de cumprimento, lista de quem ficou abaixo, destaque de quem ficou 2+ semanas seguidas abaixo, detalhe por membro, cadastro, ranking mensal completo.
- Ranking mensal: o membro vê a própria posição na EJ e no setor.
- Presença na sede em tempo real.
- PWA básico instalável, sem publicar em lojas de aplicativos.

**Fase 2 (depois do piloto):** histórico e métricas por ano, relatórios CSV mensais e anuais (primeiro item; está no projeto, mas não é prioridade), outros gráficos, comparativo e abas por setor, seletor de trimestre e ano, PDF, PWA offline, arquivamento de gestões. As notificações saíram da Fase 2 em 30/11/2026 (seção 16); as férias e os selos, em 24/12/2026.

**Backlog (sugestões da reunião de 30/10/2026, sem decisão de entrar):** relatório semanal automático com nota; cadastro de períodos de férias, feriado e sede fechada.

## 15. Dados e LGPD

- O **RH** é o responsável pelos dados.
- Na troca de gestão, os dados são **arquivados**.
- Os dados de anos anteriores ficam guardados para análise, sem pesar nas métricas do ano atual. A ideia é poder exportar os dados de cada ano.
- Anexos de requerimento podem conter dados de saúde. Ficam em armazenamento privado, com acesso só de quem enviou, do RH e do presidente, e **são apagados quando o requerimento é aprovado**.
- Prazo de retenção: **1 ano e 6 meses, contados a partir do primeiro registro**. Depois disso, os dados ficam **escondidos** no sistema, com a possibilidade de exportar e retirar. Respondido pelo líder do projeto em 09/11/2026.
- [PENDENTE] Os detalhes de como esconder, exportar e retirar os dados depois do prazo.
- **Aparelhos das notificações** (seção 16): o banco guarda a inscrição de cada aparelho (o endereço de entrega e as chaves que o navegador gera) **só para mandar as notificações**. A inscrição é **apagada quando a pessoa sai da conta** naquele aparelho, quando o serviço de entrega avisa que ela venceu e **quando a pessoa é desativada** (todos os aparelhos dela, na hora). O aviso passa cifrado pelo serviço de entrega do próprio navegador (Google, Apple, Mozilla); nenhum outro serviço de fora recebe os dados.
- **Avisos guardados por 30 dias** (seção 16): cada aviso que o sistema manda (quem recebeu, o texto e quando) fica guardado **30 dias** depois de criado, enviado ou não, e depois é apagado. Serve só para investigar um "não recebi". Não mexe no histórico da sede, nas horas nem nas notificações que já estão nos aparelhos. Decidido pelo líder do projeto em 30/11/2026.

## 16. Notificações

Decidido pelo líder do projeto em 30/11/2026. Desenho em [`superpowers/specs/2026-11-30-notificacoes-design.md`](superpowers/specs/2026-11-30-notificacoes-design.md).

- Os avisos chegam no celular ou no computador **com o app fechado** (notificação da web).
- **Tudo começa ligado.** Em **Configurações**, cada pessoa desliga avisos específicos ou todos.
- **O mesmo fato avisa uma vez** (nada repetido).
- Só recebem **pessoas ativas**.
- O texto do aviso aparece na tela bloqueada: **nunca leva o motivo do requerimento de ausência nem o anexo** (pode ser dado de saúde, seção 7). O motivo da **reprovação** (escrito pelo RH) pode ir.
- **iPhone:** só recebe quem instalou o app na Tela de Início (iOS 16.4 ou mais novo), e as notificações chegam sem botões (tocar abre a página certa).
- Feito em 3 partes. A situação de cada aviso está na tabela.

| # | Aviso | Quem recebe | Quando | Situação |
| --- | --- | --- | --- | --- |
| 1 | "Bernardo abriu a sede" | todas as pessoas ativas, menos quem abriu | na hora | no ar desde 30/11 |
| 2 | "Ana fechou a sede" | todas as pessoas ativas, menos quem fechou | na hora; o fechamento automático da meia-noite não avisa | no ar desde 30/11 |
| 3 | "A sede está aberta e ninguém marcou presença há 2h", botões **Fechei** e **Continua aberta** | quem abriu | sede aberta e vazia há 2h; repete a cada 2h enquanto continuar vazia | no ar desde 01/12 |
| 4 | "Cronômetro ligado desde 14:05", botão **Parar** | a própria pessoa | ao ligar e com 3h ligado | no ar desde 01/12 |
| 5 | "Seu cronômetro para sozinho em 1h"; depois "Seu cronômetro parou sozinho e foi para revisão" | a própria pessoa | 1h antes do limite (hoje 10h); quando vai para revisão | no ar desde 01/12 |
| 6 | "Faltam 3h no total e 2h na sede para a meta da semana" | quem tem meta (`membro`, `rh`) e ainda não cumpriu | quinta 17h e domingo 10h (Brasília) | no ar desde 01/12 |
| 7 | "Você entrou no pódio do setor (2º)" / "...no pódio da EJ (4º)" | a própria pessoa | ao entrar num pódio, **a partir da 2ª semana do mês**; no máximo uma vez por mês para cada pódio | no ar desde 01/12 |
| 8 | "Novo requerimento de Bernardo" | todo o RH (perfil `rh` + quem dirige o RH, seção 7) | na hora | no ar desde 01/12 |
| 9 | "Seu requerimento foi aprovado" / "Seu requerimento foi reprovado: motivo" | quem pediu | na hora | no ar desde 01/12 |
| 10 | "Cronômetro do Caio parou sozinho e espera revisão" | quem revisa: `rh`, quem dirige o RH e `presidente` | na hora | no ar desde 01/12 |

Detalhes:

- **1 e 2:** quem abriu ou fechou não recebe o próprio aviso. "Todas as pessoas ativas" inclui diretores e o presidente. O texto usa o primeiro nome. Tocar abre a página Sede.
- **3:** **Fechei** abre o app, que fecha a sede e mostra a confirmação. **Continua aberta** só fecha a notificação; se a sede seguir vazia, o aviso volta 2h depois. A sede esquecida fecha sozinha à meia-noite (seção 13), então o aviso não se repete para sempre.
- **4:** **Parar** abre o app, que para o cronômetro e mostra a confirmação. O aviso "ao ligar" chega também no aparelho em que a pessoa ligou (serve para o cronômetro ficar visível na barra de notificações).
- **5:** usa o limite do cronômetro do banco, não um horário fixo (o limite de 10h ainda pode mudar, seção 4). O "foi para revisão" também sai quando a própria pessoa para um cronômetro com mais de 10h.
- **6:** usa a meta da semana (meta vigente, férias, requerimento aprovado). Ninguém em semana sem meta, ninguém dispensado, ninguém que já cumpriu.
- **7:** só a partir da **2ª semana do mês** (a semana conta no mês da segunda-feira, seção 12): na 1ª semana o pódio muda com qualquer hora registrada. Nessa hora, quem já estiver no pódio recebe o aviso; quem entrar depois recebe quando entrar. Não avisa ao subir ou descer dentro do pódio, nem ao sair.
- **10:** quem pode revisar pela seção 4 (inclui o presidente).
- Os avisos com horário podem sair até 5 minutos depois (ex.: lembrete de meta entre 17h e 17h05).

### Configurações

Bloco **Notificações** na tela de Configurações (membro e RH):

- **Ativar neste aparelho**: pede a permissão do navegador. Vale por aparelho (celular, computador). No iPhone fora do app instalado, o bloco explica que é preciso instalar pela Tela de Início.
- **Receber notificações** (o botão geral): desligado, nada chega.
- Um botão por aviso: Sede aberta, Sede fechada, Sede vazia há 2h, Cronômetro ligado, Cronômetro perto do limite, Lembrete de meta, Entrada no pódio e Requerimento respondido (esses três só para quem tem meta), Novo requerimento (só RH) e Cronômetro para revisar (só quem revisa). Cada pessoa vê só os avisos que pode receber.
- **A escolha vale para a pessoa**, em todos os aparelhos.
- Sem horário silencioso: quem se incomodar desliga.
- Sair da conta no aparelho faz ele parar de receber os avisos daquela pessoa.

## Pendências gerais

- [PENDENTE] Nome definitivo: AstroClock por enquanto; AstroTracker em avaliação.
- [PENDENTE] Identidade visual: ainda não há referência definida; será alinhada aos poucos.
