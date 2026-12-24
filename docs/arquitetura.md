# Arquitetura — AstroClock

Como o sistema é organizado, como o login funciona, o esboço do banco e o contrato das funções de dados. Regras de negócio estão em [`regras-de-negocio.md`](regras-de-negocio.md).

## 1. Camadas

```text
┌──────────────────────────── No navegador: telas ────────────────────────────┐
│  Tela de login (src/membro)   Painel do membro (src/membro)   Painel do RH (src/rh) │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │ chamam funções, nunca o supabase
┌───────────────────────────────────▼──────────────────────────────────────────┐
│  Funções de dados (src/compartilhado/api) — ÚNICO lugar que importa supabase   │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │ supabase-js
┌───────────────────────────────────▼──────────────────────────────────────────┐
│  Supabase: login Google · tabelas e cálculos (migrações SQL) · RLS             │
└──────────────────────────────────────────────────────────────────────────────┘
```

- **Telas:** o que a pessoa vê. Chamam funções de `api/` e mostram carregando, erro, vazio ou conteúdo.
- **Funções de dados:** conversam com o Supabase, traduzem erros para mensagens em português e devolvem tipos de `tipos.ts`. No início devolvem **dados falsos**; depois são trocadas pela consulta real **sem mudar nome, parâmetros ou retorno**.
- **Supabase:** PostgreSQL na nuvem com login Google e RLS. Toda a segurança e as regras de integridade ficam aqui.

## 2. Rotas

| Rota | Tela | Acesso |
| --- | --- | --- |
| `/` | Login (botão "Entrar com Google") | Público |
| `/inicio` | Retorno do login: chama `meuPerfil()` e redireciona | Logado |
| `/membro` | Painel do membro | Perfis com meta: `membro` e `rh` |
| `/rh` | Painel do RH | `rh`, `diretor_rh`, `diretor_setor` e `presidente` |

Rotas protegidas usam um componente `RotaProtegida` que consulta `meuPerfil()`. Isso é experiência; a proteção real é o RLS.

## 3. Login

1. Botão chama `entrarComGoogle()`.
2. A função chama `supabase.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: <origem>/inicio } })`.
3. O Supabase leva ao Google; a pessoa escolhe a conta `@ejuvv.com`; o Google confirma e devolve ao Supabase, que cria a sessão.
4. A pessoa volta em `/inicio`, já logada. A tela chama `meuPerfil()`:
   - `null` → `sair()` e mostra "Acesso negado. Procure o RH."
   - `'membro'` → `/membro`
   - qualquer outro perfil (`rh`, `diretor_rh`, `diretor_setor`, `presidente`) → `/rh`

**Quem pode entrar:** o Google diz *quem* é a pessoa; a tabela `membros` diz *se* ela pode entrar e com qual perfil; o RLS garante isso dentro do banco. Uma conta Google não cadastrada consegue sessão, mas não vê nenhum dado.

**Como está no código (desde 10/11/2026):** `src/compartilhado/api/auth.ts` é real. `meuPerfil()` lê a sessão e chama a função `meu_perfil()` do banco; `meusDados()` e `meuNome()` chamam `meus_dados()`. O login pede só contas `@ejuvv.com` (`hd: 'ejuvv.com'`) e sempre deixa escolher a conta. Enquanto as outras funções de `api/` forem falsas, `meuPerfil()` grava o perfil real em `localStorage.perfilFalso`, para os dados falsos combinarem com o painel em que a pessoa entrou.

**Login de demonstração:** com `VITE_LOGIN_FALSO=true`, o `auth.ts` usa o `auth-falso.ts` (sem Google; perfil escolhido no botão de frasco). Serve só para o site de protótipo na Vercel. **Nunca no site de produção.**

## 4. Ambientes

| | `horas-dev` | `horas-prod` |
| --- | --- | --- |
| Uso | Desenvolvimento e testes | Sistema real |
| Dados | Falsos (`supabase/seed.sql`) | Reais |
| Quem mexe | Bernardo e Victor; Guilherme e Johannes a partir da semana 2 | Só o Victor (regra da equipe) |
| Organização no Supabase | "EJUVV Dev" | "EJUVV Dev" (a mesma) |
| Região | Leste dos EUA (`us-east-1`) | São Paulo (`sa-east-1`), recriado em 11/11/2026 |

**Decisão de 10/11/2026:** os dois projetos ficam na mesma organização, de propósito. Por isso, quem é convidado para a organização também **consegue** abrir a produção: não há bloqueio técnico. Aplicar migrações e mexer no `horas-prod` continua sendo só do Victor, por regra da equipe.

A mesma estrutura (migrações) é aplicada nos dois. O seed nunca vai para produção.

**Pré-requisito no `horas-prod`:** aplicar a `20261130120000_sede_aberta` antes da `20261130210000_notificacoes_base` (a das notificações para com erro se a tabela `aberturas_sede` não existir).

Variáveis de ambiente do front (`.env.local`, nunca commitado):

```bash
VITE_SUPABASE_URL=
VITE_SUPABASE_ANON_KEY=
VITE_MOSTRAR_DEMO=   # true: botão de frasco num site publicado (no npm run dev ele sempre aparece)
VITE_LOGIN_FALSO=    # true: login de demonstração, sem Google
```

Na Vercel (projeto `astro-clock`, time ejuvv), o site de protótipo usa `VITE_MOSTRAR_DEMO=true` e `VITE_LOGIN_FALSO=true` (criada em 10/11/2026). O site de produção do piloto terá as duas vazias e as chaves do `horas-prod`.

Para as notificações, o site também usa `VITE_VAPID_PUBLICA` (chave pública VAPID, a mesma que está na função; é segura para o front) e `VITE_NOTIFICACOES=true`, que mostra o bloco Notificações no login real (`temNotificacoes` em `src/compartilhado/recursos.ts`). Enquanto a `notificacoes_base` não estiver no `horas-prod`, essa variável fica só no site de teste.

**Segredos da função `enviar-notificacoes`** (definidos em cada projeto com `npx supabase secrets set`, nunca commitados; `SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` o Supabase já fornece):

| Segredo | O que é |
| --- | --- |
| `VAPID_PUBLICA` | Chave pública VAPID (par gerado uma vez por projeto) |
| `VAPID_PRIVADA` | Chave privada VAPID. Nunca vai para o front |
| `VAPID_CONTATO` | Contato do envio, no formato `mailto:email` (definido pelo Victor) |
| `NOTIFICACOES_SEGREDO` | Texto longo e aleatório; a função só atende quem manda o mesmo valor no header `x-segredo` |

**Não trocar o par VAPID** depois de gerado; se trocar, as inscrições antigas param de receber (cada pessoa precisa ativar de novo em cada aparelho).

**Segredos do Vault** (no banco de cada projeto, para o `chamar_envio` chamar a função):

| Segredo | O que é |
| --- | --- |
| `notificacoes_url` | Endereço da função: `https://<ref-do-projeto>.supabase.co/functions/v1/enviar-notificacoes` |
| `notificacoes_segredo` | O mesmo valor de `NOTIFICACOES_SEGREDO` |

## 5. Esboço do banco

Esboço inicial, refinado pelo Bernardo na semana 1. Nomes em snake_case.

| Tabela | Colunas principais | Membro vê | RH vê |
| --- | --- | --- | --- |
| `membros` | `id`, `nome`, `email` (único, @ejuvv.com), `perfil` (`membro`/`rh`/`diretor_rh`/`diretor_setor`/`presidente`), `setor_id`, `ativo`, `data_entrada`, `foto_caminho` (caminho no bucket `fotos`; só muda pela `definir_minha_foto`) | Só a própria linha | Todas (quem dirige setores sem ver tudo, só as dos setores que dirige) |
| `setores` | `id`, `nome`, `ativo`, `eh_rh` (boolean, padrão `false`, no máximo um `true`: marca o setor RH sem depender do nome), `eh_diretoria` (boolean, padrão `false`, no máximo um `true`: o setor Diretoria, só de diretores e do presidente, sem diretor e fora do ranking; criado pela migração `setor_diretoria`, 29/11) | Todos | Todos (RH edita) |
| `registros` | `id`, `membro_id`, `inicio`, `fim` (null = cronômetro ativo), `local` (`sede`/`online`), `descricao`, `origem` (`manual`/`cronometro`), `cancelado`, `precisa_revisao`, `criado_em`, `atualizado_em` | Só os próprios | Todos (quem dirige setores sem ver tudo, só os dos setores que dirige) |
| `metas` | `id`, `horas_total`, `horas_sede` (pode ser 0), `vigente_desde` (segunda-feira escolhida pelo diretor, sempre futura), `alterado_por`, `cancelada` (boolean, padrão `false`; só pela `cancelar_meta`) | Todas | Todas (só `diretor_rh` cria e cancela) |
| `ferias` | `id`, `data_inicio`, `data_fim`, `cancelada` (boolean, padrão `false`), `criado_por`, `criado_em`; dois períodos que valem não se sobrepõem | Todas | Todas (só quem dirige o RH cadastra, muda o fim e cancela, pelas funções) |
| `requerimentos` | `id`, `membro_id`, `tipo` (`so_remoto`/`ausencia_total`), `data_inicio`, `data_fim`, `motivo`, `situacao` (`pendente`/`aprovado`/`reprovado`), `anexo_caminho`, `anexo_nome`, `motivo_resposta`, `criado_em`, `respondido_por`, `respondido_em` | Os próprios (e cria) | `rh`, `diretor_rh` e `presidente` veem todos; só `diretor_rh` responde. O `diretor_setor` não vê |
| `presenca_sede` | `id`, `membro_id`, `entrada`, `saida` (null = está na sede agora) | Quem está na sede agora (só o nome); marca e desmarca só a própria | Todas |
| `aberturas_sede` | `id`, `aberta_por`, `aberta_em`, `fechada_por` (null = fechou sozinha), `fechada_em` (null = aberta) | Lida só pelas funções (`situacao_da_sede`, `abrir_sede`, `fechar_sede`); uma aberta por vez; desde 30/11 | Todas |
| `aparelhos_notificacao` | `id`, `membro_id`, `endpoint` (único, `https://`), `p256dh`, `auth` (a inscrição Web Push que o navegador gera), `criado_em`, `usado_em` | Lida só pelas funções (`registrar_aparelho`, `remover_aparelho`); um endpoint é de uma pessoa só (quem registrou por último); no máximo 10 por pessoa (sai o usado há mais tempo); apagados ao sair da conta, quando vencem e quando a pessoa é desativada; desde 30/11 | Não |
| `notificacoes_desligadas` | `membro_id`, `tipo` (chave primária nos dois; `todas` = o botão geral, ou um dos 10 tipos da seção 16). Sem linha = ligado | Lida só pelas funções (`minhas_notificacoes`, `ligar_notificacao`); desde 30/11 | Não |
| `fila_notificacoes` | `id`, `membro_id`, `tipo`, `titulo`, `corpo`, `url` (para onde o toque leva), `chave` (única por `membro_id`: o mesmo fato avisa uma vez), `criada_em`, `pegada_em`, `enviada_em` (null = não saiu), `tentativas`. Cada aviso é apagado 30 dias depois de criado (`limpar_avisos_antigos`) | Não (só as funções do banco e a função que envia) | Não |
| `historico_setor` | `id`, `membro_id`, `setor_anterior_id`, `setor_novo_id`, `alterado_em`, `alterado_por` (o banco grava sozinho quando `membros.setor_id` muda; o site só lê) | O próprio | `rh`, `diretor_rh` e `presidente` |
| `diretorias` | `setor_id` (chave primária, referência a `setores`: um diretor por setor), `membro_id`, `desde`, `registrado_por`. Uma linha = o setor tem diretor; uma pessoa pode ter várias linhas (só `diretor_setor`, `diretor_rh` e `presidente` ativos) | Não | Quem tem o painel do RH lê: quem vê tudo (`rh`, `presidente`, quem dirige o setor RH) e quem dirige algum setor (inclusive o `diretor_setor`). Só as funções do banco gravam |
| `historico_diretorias` | `id`, `setor_id`, `membro_id`, `inicio`, `fim` (null enquanto vale), `registrado_por`, `encerrado_por` (null = direto no banco; só as funções do banco gravam) | Não | Quem tem o painel do RH lê, como em `diretorias` (inclusive o `diretor_setor`) |
| `auditoria` | `id`, `tabela`, `registro_id`, `acao`, `quem`, `quando`, `motivo`, `antes`, `depois` (só as funções do banco gravam) | Não | `rh`, `diretor_rh` e `presidente` leem. O `diretor_setor` não |

**Requerimento de ausência** (seção 7 do `regras-de-negocio.md`): substitui a antiga tabela `dispensas`. Só requerimento `aprovado` muda a meta: `so_remoto` zera a exigência de sede; `ausencia_total` dispensa a semana. Vale para **todas as semanas que as datas tocam, inteiras**, da segunda de `data_inicio` à segunda de `data_fim`. Os e-mails (aviso ao RH no envio e ao membro na resposta) ficam para a parte 2 (G8): até lá, o RH vê o pedido no menu "Requerimentos" e o membro vê a resposta na tela dele. Só o `diretor_rh` responde (`responder_requerimento`). A reprovação grava `motivo_resposta`. A aprovação **apaga o anexo** do Storage e limpa `anexo_caminho` e `anexo_nome` (`anexo_apagado`; o nome do arquivo pode ter dado de saúde, decisão de 29/11). Ordem no site: responde primeiro, depois apaga o arquivo e só então chama `anexo_apagado` (a regra de apagar do Storage só deixa enquanto o pedido ainda tem `anexo_caminho`). O Storage responde sem erro e com a lista vazia quando a regra recusa: o site só chama `anexo_apagado` se a lista devolvida tiver o caminho ou, com a lista vazia, se o arquivo não existe mais (`exists`; assim um pedido cujo arquivo foi apagado mas `anexo_apagado` falhou se recupera na próxima limpeza). Arquivo que ainda existe e não foi apagado (recusa da regra) não é marcado. **Arquivo sem pedido:** se o envio do arquivo deu certo mas o pedido nunca foi gravado (aba fechada, internet caiu entre os dois passos, ou as duas tentativas de apagar falharam), o arquivo fica no bucket sem pedido. O RH não consegue apagá-lo pelo site (a regra só deixa apagar arquivo ligado a um pedido que deve sumir). Até existir a função no servidor (G8), a limpeza é manual no Dashboard do Supabase: Storage → `anexos-requerimentos`, apagar os arquivos cujo caminho não está em nenhum `requerimentos.anexo_caminho`. O insert em `requerimentos` manda só `membro_id`, `tipo`, `data_inicio`, `data_fim`, `motivo`, `anexo_caminho` e `anexo_nome` (o grant é só nessas colunas). **Limite de datas** (29/11): no pedido feito pelo site, `data_inicio` até 30 dias antes de hoje e `data_fim` até 90 dias depois (trigger `requerimentos_limite_de_datas`, horário de Brasília; os mesmos números em `src/compartilhado/regras-requerimento.ts`, que também limita o calendário). O cálculo usa duas camadas: `ajuste_da_semana_interno` (sem filtro, sem execute para ninguém; só o ranking, `horas_do_mes`, que precisa do dispensado certo de todos) e `ajuste_da_semana` (o mesmo, mas só para membro que quem chama já vê: ele mesmo, `ve_tudo` ou setor que dirige; usada por `progresso_de_membro` e `resumo_da_semana`). Ainda depende da diretora de RH ([`pauta-diretora-rh.md`](pauta-diretora-rh.md)): aviso ao membro na aprovação e dispensa direta pelo RH.

**Anexo do requerimento:** arquivo em um bucket **privado** do Supabase Storage, com regras de acesso só para quem enviou, para `rh`, `diretor_rh` e `presidente`. A tela abre o arquivo por link temporário (`linkDoAnexo`). Limite técnico inicial: PDF, JPG ou PNG, até 5 MB. **O backup diário só copia o banco, não os arquivos, e os anexos ficam fora dele** (decisão da IA aceita no desenho do requerimento, 27/11/2026): os anexos são temporários (apagados na aprovação, ou um mês depois da reprovação) e copiá-los para os artefatos do GitHub espalharia dado de saúde. Se o armazenamento perder um arquivo, o membro reenvia.

**Foto de perfil:** arquivo no bucket **privado** `fotos` (até 2 MB, JPG, PNG ou WebP), na pasta do próprio membro (`<membro_id>/<arquivo>`). Cada um sobe, troca e apaga só a própria; todo membro ativo vê a de todos (link temporário). `definir_minha_foto(p_caminho)` grava o caminho (null tira a foto) e devolve o antigo, para o site apagar do Storage. `fotos_dos_membros(p_ids)` traz várias de uma vez, só `membro_id`, `foto_caminho` e `foto_google` (a foto da conta Google, para quem não subiu a sua).

**Presença na sede** (seção 13 do `regras-de-negocio.md`): não registra horas. Índice único parcial: uma única linha com `saida is null` por membro. Como o membro só vê a própria linha de `membros`, a lista de quem está na sede precisa de uma visão ou função que exponha só o nome e o setor. O sistema desmarca sozinho quem esquecer (tarefa agendada no banco); o horário ainda depende da diretora de RH.

**Notificações** (seção 16 do `regras-de-negocio.md`; migração `notificacoes_base`, 30/11; desenho em `docs/superpowers/specs/2026-11-30-notificacoes-design.md`): o gatilho `aberturas_sede_avisar` põe na fila "Ana abriu a sede" e "Ana fechou a sede" (`enfileirar_notificacao`: só pessoa ativa, com aparelho, sem o aviso desligado e com chave nova) e chama a função do servidor pelo `pg_net` (`chamar_envio`, que lê `notificacoes_url` e `notificacoes_segredo` no Vault; sem os dois, não faz nada). A tarefa `enviar-notificacoes` do `pg_cron` (a cada 5 minutos) chama de novo se ficou aviso sem enviar. A função do servidor usa só `pegar_para_envio`, `marcar_enviadas` e `apagar_aparelho_vencido` (só `service_role`).

**Notificações do cronômetro** (avisos 4, 5 e 10 da seção 16; migração `notificacoes_cronometro`, 30/11): o limite do cronômetro (hoje 10h) é a função `limite_do_cronometro()`, usada pelo corte ao parar (`registros_ao_parar_cronometro`), pela edição de um cronômetro já parado (`registros_regras_do_site`), pela tarefa `encerrar_cronometros_esquecidos` e pelo aviso 5; o limite muda só nela. O gatilho `registros_avisar_cronometro` (depois de gravar em `registros`) põe na fila "Cronômetro ligado" quando um cronômetro liga e, quando um registro passa a `precisa_revisao`, "Cronômetro em revisão" para o dono e "Cronômetro para revisar" para quem revisa (perfil `rh`, quem dirige o RH e `presidente`, menos o dono). Os pedaços criados na meia-noite não avisam de novo (vale o registro original). A tarefa `enviar-notificacoes` passa a rodar antes `avisos_com_horario()` (interna), que põe na fila "Cronômetro ligado há 3h" e "Cronômetro perto do limite" (1h antes) dos cronômetros ligados; a chave de cada aviso não deixa repetir. Avisos 4 e 5 só para quem tem cronômetro (`membro` e `rh`). `pegar_para_envio` devolve também o `tipo` do aviso (o aparelho escolhe botões e agrupamento por ele). `minhas_notificacoes()` devolve só os avisos que a pessoa pode receber: o geral e os da sede para todos, os do cronômetro para `membro` e `rh`, e "cronômetro para revisar" para quem revisa (`ligar_notificacao` recusa os outros).

**Sede vazia, limpeza e desativados** (aviso 3 da seção 16 e seção 15; migração `notificacoes_sede_vazia`, 30/11): `avisos_com_horario()` passa a pôr na fila também "Sede vazia" / "A sede está aberta e ninguém marcou presença há Nh" para quem abriu (`aberta_por`; perfil `membro` abre `/membro/sede`, os outros `/rh/sede`). Vale para a abertura de hoje ainda aberta, sem ninguém marcado (como em `quem_esta_na_sede`: presença de hoje, pessoa ativa). A sede está vazia desde a última `saida` das presenças com `entrada` depois da abertura (ou desde a abertura, se ninguém marcou depois); com 2h ou mais, N = 2, 4, 6… A chave `sede_vazia:<abertura>:<epoch de vazia_desde>:<N>` faz o mesmo trecho vazio avisar uma vez a cada 2h; alguém entrou e saiu, a contagem recomeça. Abertura esquecida de dia anterior não avisa. `limpar_avisos_antigos()` (interna) apaga da `fila_notificacoes` os avisos criados há mais de 30 dias, enviados ou não, pela tarefa `limpar-notificacoes` do `pg_cron` (`0 6 * * *`, 03:00 em Brasília). O gatilho `membros_apagar_aparelhos` apaga os `aparelhos_notificacao` de quem é desativado (`ativo` de `true` para `false`).

**Notificações dos requerimentos, da meta e do pódio** (avisos 6 a 9 da seção 16; migrações `notificacoes_requerimentos` e `notificacoes_meta_e_podio`, 01/12): o gatilho `requerimentos_avisar` põe na fila "Novo requerimento de Bernardo" para o perfil `rh` e quem dirige o RH, ativos, menos quem pediu (nunca o motivo nem o anexo), e, quando a situação deixa de ser `pendente`, "Seu requerimento foi aprovado" / "Seu requerimento foi reprovado: <motivo da resposta, até 120 caracteres>" para quem pediu. `minhas_notificacoes()` devolve `lembrete_meta`, `podio` e `requerimento_respondido` para quem tem meta e `requerimento_novo` para quem recebe o aviso 8. `avisos_com_horario()` passa a chamar `avisos_de_meta()` e `avisos_de_podio()` (internas; recebem o "agora" como parâmetro para os testes). Lembrete de meta: na primeira rodada a partir de quinta 17h e de domingo 10h (Brasília), para quem é elegível na semana, não foi dispensado e não cumpriu (`ajuste_da_semana_interno`, porque pelo `pg_cron` não há `meu_id()`); o texto fala só do que falta, arredondado para cima em meia hora (`horas_que_faltam`); chave `lembrete_meta:<segunda>:quinta|domingo`. Pódio: das 8h às 22h e só a partir da 2ª semana do mês (segunda do dia 8 em diante), quem está no pódio do mês em `ranking_interno` (mais de 0h, não dispensado; EJ até a 5ª, setor até a 3ª) recebe uma vez por mês para cada pódio (chave `podio:<mês>:ej|setor`).

**Diretorias acumuladas** (seção 5 do `regras-de-negocio.md`; desenho em `docs/superpowers/specs/2026-11-26-diretorias-acumuladas-design.md`): a migração nova (depois da `ranking_e_podio`) cria `setores.eh_rh`, `diretorias` e `historico_diretorias`, e faz a carga inicial (cada `diretor_setor` ativo vira diretor do próprio setor; o `diretor_rh` ativo, do setor RH). Funções novas: `setores_que_dirijo()` (conjunto de `setor_id`), `minhas_diretorias()`, `situacao_dos_setores()` (os setores ativos, com o diretor atual ou vago; ajuste ao desenho, que previa `diretorias_atuais()`, para a tela mostrar também os setores vagos), `atribuir_diretoria(p_setor, p_membro_id)` e `remover_diretoria(p_setor)` (`p_setor` é o **nome** do setor, texto, sem diferenciar maiúsculas; só quem dirige o setor RH e o `presidente`; atribuir a um setor que já tem diretor troca o diretor). Mudam de significado: `eh_diretor_rh()` = dirige o setor RH; `eh_rh()` = perfil `rh` ou dirige o setor RH; `ve_tudo()` = perfil `rh` ou `presidente` ou dirige o setor RH. `setor_que_dirijo()` sai, trocada por `setores_que_dirijo()` (leitura de `membros` e `registros`, `resumo_da_semana` e `ranking_do_mes`). O índice de um `diretor_setor` ativo por setor sai (a chave de `diretorias` faz o papel); fica só o de um único `presidente`. Desativar alguém, ou mudar o perfil para `membro` ou `rh`, encerra as diretorias dele (gatilho). A migração seguinte, `encerrar_diretoria_setor_inativo` (decidido pelo líder do projeto em 26/11/2026), faz o mesmo com o setor: desativar um setor encerra a diretoria dele (sai de `diretorias`, o histórico fecha com `encerrado_por` = quem desativou, ou null direto no banco), e reativar deixa o setor vago; `setores_que_dirijo()` e `minhas_diretorias()` ignoram setor inativo.

**Banco novo (`horas-prod` e `db reset`):** os setores não nascem nas migrações, então a migração não marca o setor RH nem cria diretorias num banco vazio. Depois de criar os setores, é preciso marcar o setor RH (`eh_rh = true`, só direto no banco) e registrar a diretoria do primeiro diretor do RH (linha em `diretorias` e linha aberta em `historico_diretorias`); sem isso ninguém tem os poderes do RH. O passo está na B14 (`tarefas-semanas-2-a-4.md`) e o `seed.sql` faz o mesmo para o `horas-dev`.

**Horas de cada membro no ranking dos setores** (seção 12 do `regras-de-negocio.md`; migração `horas_dos_membros_do_setor`, 17/12): `horas_dos_membros_do_setor(p_mes, p_setor)` devolve `membro_id`, `nome`, `horas_total` e `horas_sede` de cada membro do setor que entra no ranking do mês (`ranking_interno`), **inclusive os dispensados**, sem dizer quem é dispensado e nunca o e-mail. `p_setor` é o **nome** do setor, como o `ranking_dos_setores` devolve (sem diferenciar maiúsculas); setor inativo ou que não existe não devolve nada. Ordem do ranking (horas totais, horas na sede, quem chegou primeiro, nome), sem separar os dispensados no fim. Qualquer pessoa logada e ativa chama, para qualquer setor, como o `ranking_dos_setores`; sem login ou desativado, nada. Pelo site: `horasDosMembrosDoSetor(mes, setor)` (`ranking.ts`); na tela, cada setor do `RankingSetores` abre e mostra a lista (aba Setores do membro e do RH e visão geral), 24/12. Aplicada no `horas-dev` e no `horas-prod` em 24/12.

Funções auxiliares que já existem no `horas-dev` (conferido em 10/11/2026; atualizado com as diretorias acumuladas em 26/11/2026), todas filtrando pelo e-mail de `auth.jwt()` e `ativo = true`:

| Função | O que devolve |
| --- | --- |
| `meu_id()` | O `id` do membro logado |
| `meu_perfil()` | O perfil do membro logado (usada pelo `auth.ts`) |
| `meus_dados()` | Nome, e-mail, perfil, setor, ativo e data de entrada (usada pelo `auth.ts`) |
| `eh_rh()` | Se o perfil é `rh` ou se a pessoa dirige o setor RH |
| `eh_diretor_rh()` | Se a pessoa dirige o setor RH (é o diretor do RH, inclusive o `presidente`); o perfil `diretor_rh` sozinho não basta |
| `ve_tudo()` | Se o perfil é `rh` ou `presidente`, ou se a pessoa dirige o setor RH (veem a EJ toda) |
| `setores_que_dirijo()` | Os `setor_id` dos setores ativos que o logado dirige (vazio para quem não dirige nenhum). Trocou a `setor_que_dirijo()`, que saiu |
| `meu_setor_id()` | O setor de quem está logado, qualquer perfil (criada na B7) |
| `perfil_tem_meta(perfil)` | Se o perfil tem meta (`membro` e `rh`) |
| `elegivel_na_semana(...)` | Se o membro conta na meta daquela semana |

Também existe a visão `lista_de_metas`, com a meta que vale de cada semana: a versão mais nova, sem as canceladas (`meta_da_semana` lê dela). `cancelar_meta(p_vigente_desde)`: só o `diretor_rh`, só semana que ainda não começou; cancela todas as versões da semana, não apaga nada e grava na `auditoria` (B15, 25/11/2026). A tabela `dispensas` foi removida na B7 (12/11/2026).

**Férias** (seção 1 do `regras-de-negocio.md`; migração `ferias`, 24/12, só no `horas-dev`): `meta_da_semana` devolve 5h no total e 0h na sede em toda semana que um período de `ferias` toca (`semana_de_ferias(p_semana)`); progresso, painel do RH, lembrete de meta e ranking leem dela. Só o diretor do RH: `cadastrar_ferias(p_inicio, p_fim)`, `mudar_fim_das_ferias(p_id, p_fim)` e `cancelar_ferias(p_id)` (as duas últimas gravam na `auditoria`). Igual às metas, a semana atual e as passadas não mudam: férias começam da semana seguinte em diante, e as que já começaram só trocam o fim. Na tela, é o cartão Férias em Metas (`CartaoFerias`), escondido na produção pela chave `temFerias` (`recursos.ts`).

Funções do RH criadas na B7, chamadas pelo site com `supabase.rpc(...)`. Só `rh` e `diretor_rh` (motivo obrigatório; cada chamada grava na `auditoria`): `criar_registro_de_membro`, `editar_registro_de_membro` e `cancelar_registro_de_membro`. A `revisar_cronometro(id, aprovar, motivo?)` vale para `rh`, `diretor_rh` e `presidente` (a liberação do `presidente` é uma correção pedida na revisão de 12/11/2026).

**Perfis no RLS** (seção 5 do `regras-de-negocio.md`):

| Perfil | Vê membros e registros | Altera |
| --- | --- | --- |
| `membro` | Só os próprios | Os próprios registros (prazo de 7 dias) |
| `rh` | Todos | Registros de qualquer um (com motivo), desativar membro, mudar setor |
| `diretor_rh` | Todos | Tudo do `rh` + cadastrar membro, alterar perfil, metas, responder requerimento |
| `diretor_setor` | Só os dos setores que dirige (registrados em `diretorias`) | Nada de outros membros |
| `presidente` | Todos, inclusive requerimentos e anexos | Nada de outros membros |

Só `membro` e `rh` têm registros de horas e requerimentos: os diretores e o presidente não têm meta.

Restrições previstas: exclusion constraint em `registros` contra sobreposição por `membro_id` (ignorando cancelados); índice único parcial garantindo um único registro com `fim is null` por membro; um diretor por setor garantido pela chave primária de `diretorias` (`setor_id`; desde as diretorias acumuladas, o antigo índice de um `diretor_setor` ativo por setor saiu); índice único parcial garantindo um único `presidente` ativo.

**Registro que passa da meia-noite:** vira duas linhas em `registros`, uma para cada dia. `criarRegistro()`, `editarRegistro()` e `pararCronometro()` devolvem a **primeira parte**, e a tela recarrega a lista depois de salvar. As funções falsas fazem a divisão pelo horário de Brasília (`dividirNaMeiaNoite`); cada parte vira um registro independente, editado ou cancelado sozinho.

## 6. Contrato das funções de dados

Os tipos compartilhados ficam em `src/compartilhado/tipos.ts`:

```ts
export type Perfil = 'membro' | 'rh' | 'diretor_rh' | 'diretor_setor' | 'presidente'
export type Local = 'sede' | 'online'
export type Origem = 'manual' | 'cronometro'

export interface Membro {
  id: string
  nome: string
  email: string
  perfil: Perfil
  setor: string
  ativo: boolean
  dataEntrada: string // ISO date
}

export interface Registro {
  id: string
  membroId: string
  inicio: string        // ISO datetime
  fim: string | null    // null = cronômetro ativo
  local: Local
  descricao: string
  origem: Origem
  cancelado: boolean
  precisaRevisao: boolean
}

export interface NovoRegistro {
  inicio: string
  fim: string
  local: Local
  descricao: string
}

export interface ProgressoSemana {
  semana: string        // segunda-feira, ISO date
  horasSede: number
  horasTotal: number
  metaSede: number
  metaTotal: number
  cumpriu: boolean
  dispensada: boolean
  semMeta: boolean      // a semana não conta para a pessoa (meta começa na semana seguinte à entrada); no banco, elegivel = false
}

export interface Metas {
  horasTotal: number
  horasSede: number
  vigenteDesde: string
}

export interface NovoMembro {
  nome: string
  email: string
  setor: string
  dataEntrada: string
}

export interface ResumoMembroSemana {
  membro: Membro
  horasSede: number
  horasTotal: number
  cumpriu: boolean
  dispensada: boolean
}

export type TipoRequerimento = 'so_remoto' | 'ausencia_total'
export type SituacaoRequerimento = 'pendente' | 'aprovado' | 'reprovado'

export interface Requerimento {
  id: string
  membroId: string
  nomeMembro: string
  tipo: TipoRequerimento
  inicio: string        // ISO date
  fim: string           // ISO date
  motivo: string
  situacao: SituacaoRequerimento
  criadoEm: string      // ISO datetime
  anexoNome: string | null
  motivoResposta: string | null // motivo da reprovação, que o membro vê na tela de Requerimentos
}

export interface NovoRequerimento {
  tipo: TipoRequerimento
  inicio: string
  fim: string
  motivo: string
  anexo?: File
}

export interface PresencaSede {
  membroId: string
  nome: string
  setor: string
  desde: string         // ISO datetime
}

export interface MembroAbaixoSeguido {
  membro: Membro
  semanasSeguidas: number
}

export interface LinhaRanking {
  posicao: number
  membro: Membro
  horasTotal: number
  horasSede: number
  dispensado: boolean
}

// Posição do membro logado no mês. "Faltam" = 0 no pódio; 0,5 se o pódio ainda tem vaga; senão, horas para
// alcançar o último do pódio, para cima em meia hora (mínimo 0,5). minhaPosicaoNoRanking devolve null se a
// pessoa não entra no ranking do mês.
export interface PosicaoRanking {
  posicaoEJ: number
  totalEJ: number
  posicaoSetor: number
  totalSetor: number
  horasTotal: number
  faltamParaPodioEJ: number
  faltamParaPodioSetor: number
}

// Pódio: só nome, setor e horas (o membro nunca recebe a lista completa).
export interface LinhaPodio {
  posicao: number
  membroId: string
  nome: string
  setor: string
  horasTotal: number
  horasSede: number
}

// ej: até 5 posições; setor: até 3 posições do setor de quem chama. Empate na última vaga mostra todos.
export interface PodioDoMes {
  ej: LinhaPodio[]
  setor: LinhaPodio[]
}

// Média de horas por membro do setor no mês, sem os dispensados.
export interface LinhaRankingSetor {
  posicao: number
  setor: string
  membrosContados: number
  mediaTotal: number
  mediaSede: number
}

// Médias por membro na semana. A diária divide pelos 5 dias úteis.
export interface MediasDaSemana {
  mediaTotal: number
  mediaSede: number
  mediaDiaria: number
}

export interface HorasDoDia {
  dia: string           // ISO date
  horasSede: number
  horasTotal: number
}

// Setor dirigido por quem está logado. ehRH: é o setor RH (quem o dirige tem os poderes do diretor do RH).
export interface Diretoria {
  setor: string
  ehRH: boolean
  diretorId: string
  diretorNome: string
  desde: string         // ISO datetime
}

// Um setor com o diretor atual; diretor = null quando o setor está vago.
export interface SituacaoSetor {
  setor: string
  ehRH: boolean
  diretor: { id: string; nome: string; desde: string } | null
}

// Notificações: 'todas' é o geral (desligado, nada chega). minhasNotificacoes devolve só os tipos que a pessoa pode receber.
export type TipoNotificacao =
  | 'todas' | 'sede_aberta' | 'sede_fechada' | 'sede_vazia' | 'cronometro_ligado' | 'cronometro_limite'
  | 'lembrete_meta' | 'podio' | 'requerimento_respondido' | 'requerimento_novo' | 'cronometro_revisao'

export interface PreferenciaNotificacao {
  tipo: TipoNotificacao
  ligada: boolean
}

// Situação das notificações neste aparelho.
export type EstadoAparelho = 'sem-suporte' | 'precisa-instalar' | 'bloqueado' | 'desativado' | 'ativado'
```

Semana com requerimento `so_remoto` aprovado: `metaSede` vem como 0 em `ProgressoSemana`. Semana com `ausencia_total` aprovado: `dispensada` vem como `true`.

Funções (todas `async`; em erro, lançam `Error` com mensagem em português pronta para a tela). Quem troca a versão falsa pela real, a partir de 09/11/2026: Guilherme em `registros.ts`, `cronometro.ts`, `requerimentos.ts` (lado do membro) e `presenca.ts`; Johannes em `membros.ts` e `rh.ts`; Bernardo em `auth.ts` e nos cálculos de `progresso.ts` e `rh.ts` que dependem de SQL. Tabelas e RLS continuam só com o Bernardo:

| Arquivo | Função | Retorno | Usada por | Vira real |
| --- | --- | --- | --- | --- |
| `auth.ts` | `entrarComGoogle()` | `void` | Guilherme | Semana 1 |
| `auth.ts` | `sair()` | `void` | Todos | Semana 1 |
| `auth.ts` | `meuPerfil()` | `Perfil \| null` | Guilherme, Johannes | Semana 1 |
| `auth.ts` | `meuNome()` | `string` | Guilherme, Johannes | Semana 1 |
| `auth.ts` | `meusDados()` | `Membro` | Guilherme, Johannes | Semana 1 |
| `auth.ts` | `minhaFotoDoGoogle()` | `string \| null` (foto da conta Google, lida da sessão; a foto escolhida nas Configurações fica só no aparelho) | Guilherme | Semana 4 (G12) |
| `registros.ts` | `buscarMeusRegistros(semana: string)` | `Registro[]` | Guilherme | Meio da semana 2 |
| `registros.ts` | `criarRegistro(dados: NovoRegistro)` | `Registro` | Guilherme | Meio da semana 2 |
| `registros.ts` | `editarRegistro(id: string, dados: NovoRegistro)` | `Registro` | Guilherme | Semana 2 |
| `registros.ts` | `cancelarRegistro(id: string)` | `void` | Guilherme | Semana 2 |
| `cronometro.ts` | `cronometroAtivo()` | `Registro \| null` | Guilherme | Semana 2 |
| `cronometro.ts` | `iniciarCronometro(local: Local, descricao: string)` | `Registro` | Guilherme | Semana 2 |
| `cronometro.ts` | `pararCronometro()` | `Registro` | Guilherme | Semana 2 |
| `progresso.ts` | `progressoDaSemana(semana: string)` | `ProgressoSemana` | Guilherme | Começo da semana 3 |
| `progresso.ts` | `progressoDoMes(mes: string)` | `ProgressoSemana[]` | Guilherme | Semana 3 |
| `progresso.ts` | `horasPorDia(semana: string)` | `HorasDoDia[]` | Guilherme | Real desde 27/11 (G11, com a função `horas_por_dia` da B12) |
| `ranking.ts` | `minhaPosicaoNoRanking(mes: string)` | `PosicaoRanking` ou `null` | Guilherme | Ranking com pódio (24/11); o `progresso.ts` reexporta |
| `ranking.ts` | `podioDoMes(mes: string)` | `PodioDoMes` | Guilherme | Ranking com pódio (24/11) |
| `ranking.ts` | `rankingDosSetores(mes: string)` | `LinhaRankingSetor[]` | Guilherme, Johannes | Ranking com pódio (24/11) |
| `ranking.ts` | `horasDosMembrosDoSetor(mes: string, setor: string)` | `MembroDoSetor[]` | Guilherme, Johannes | Real desde 24/12 (`horas_dos_membros_do_setor`) |
| `selos.ts` | `selosDosMembros()` | `Record<string, SeloDoMembro>` | Guilherme | Real no `horas-dev` desde 24/12 (`selos_dos_membros`); escondida na produção pela chave `temSelos` (`recursos.ts`). `horasTotal` vem `null` para quem não pode ver os registros da pessoa |
| `membros.ts` | `listarMembros()` | `Membro[]` | Johannes | Semana 2 |
| `membros.ts` | `cadastrarMembro(dados: NovoMembro)` | `Membro` | Johannes | Semana 2. Desde 29/11, `NovoMembro.perfil` (opcional, padrão `membro`) vai no próprio cadastro: o setor Diretoria só aceita diretores e o presidente |
| `membros.ts` | `desativarMembro(id: string)` | `void` | Johannes | Semana 2 |
| `membros.ts` | `alterarPerfil(id: string, perfil: Perfil)` | `void` | Johannes | Semana 2 |
| `membros.ts` | `listarSetores()` | `string[]` | Johannes | Semana 2. Sem o setor Diretoria (29/11) |
| `membros.ts` | `setorDaDiretoria()` | `string` ou `null` | Johannes | Novo em 29/11: o nome do setor Diretoria, para o cadastro de diretores e o filtro da lista de membros |
| `fotos.ts` | `fotosDosMembros()` | `Record<string, FotoDoMembro>` (`url`, `escolhida`) | Victor | Novo em 29/11 (G14, com o banco da B16): a foto de cada membro ativo, por id (a escolhida, por link temporário de 1 hora, senão a da conta Google) |
| `fotos.ts` | `trocarMinhaFoto(arquivo: File)` | `void` | Victor | Novo em 29/11 (G14): reduz para 256 px em JPG, envia ao bucket `fotos` e chama `definir_minha_foto`; apaga a foto antiga |
| `fotos.ts` | `voltarParaFotoDoGoogle()` | `void` | Victor | Novo em 29/11 (G14) |
| `membros.ts` | `alterarSetor(id: string, setor: string)` | `void` | Johannes | Semana 2 |
| `rh.ts` | `registrarDispensa(dados: NovaDispensa)` | `void` | — | **Sai do contrato** (09/11/2026): o RH não dispensa direto, o caminho é o requerimento. A tabela `dispensas` do `horas-dev` também sai |
| `rh.ts` | `metasAtuais()` | `Metas` | Johannes, Guilherme | Semana 2 |
| `rh.ts` | `listarMetas()` | `Metas[]` | Johannes | Semana 2 |
| `rh.ts` | `alterarMetas(horasTotal: number, horasSede: number, vigenteDesde: string)` | `void` | Johannes | Semana 2 |
| `rh.ts` | `cancelarMeta(vigenteDesde: string)` | `void` | Johannes | Depois da B15 (decidido em 25/11/2026) |
| `ferias.ts` | `listarFerias()` | `Ferias[]` | Johannes | Novo em 24/12 (J13), só no `horas-dev` |
| `ferias.ts` | `cadastrarFerias(inicio: string, fim: string)` | `void` | Johannes | Novo em 24/12 (J13), só no `horas-dev` |
| `ferias.ts` | `mudarFimDasFerias(id: string, fim: string)` | `void` | Johannes | Novo em 24/12 (J13), só no `horas-dev` |
| `ferias.ts` | `cancelarFerias(id: string)` | `void` | Johannes | Novo em 24/12 (J13), só no `horas-dev` |
| `rh.ts` | `percentualDaSemana(semana: string, setor?: string)` | `number` (0 a 100) | Johannes | Real desde 27/11 (J10) |
| `rh.ts` | `resumoDaSemana(semana: string, setor?: string)` | `ResumoMembroSemana[]` | Johannes | Real desde 27/11 (J10) |
| `rh.ts` | `abaixoDaMeta(semana: string, setor?: string)` | `ResumoMembroSemana[]` | Johannes | Real desde 27/11 (J10) |
| `rh.ts` | `mediasDaSemana(semana: string, setor?: string)` | `MediasDaSemana` | Johannes | Real desde 27/11 (J10) |
| `rh.ts` | `progressoDeMembro(membroId: string, semana: string)` | `ProgressoSemana` | Johannes | Real desde 27/11 (J10: `progresso_de_membro`; `semMeta` = `not elegivel`) |
| `rh.ts` | `semanasSeguidasAbaixo(semana: string)` | `MembroAbaixoSeguido[]` | Johannes | Real desde 27/11 (J10) |
| `rh.ts` | `cronometrosEmRevisao()` | `Registro[]` | Johannes | Semana 3 |
| `rh.ts` | `revisarCronometro(id: string, aprovar: boolean)` | `void` | Johannes | Semana 3 |
| `rh.ts` | `rankingDoMes(mes: string)` | `LinhaRanking[]` | Johannes | Real desde 27/11 (J10, `ranking_do_mes`) |
| `rh.ts` | `buscarRegistrosDoMembro(membroId: string, semana: string)` | `Registro[]` | Johannes | A definir |
| `rh.ts` | `criarRegistroDeMembro(membroId: string, dados: NovoRegistro, motivo: string)` | `Registro` | Johannes | A definir |
| `rh.ts` | `editarRegistroDeMembro(id: string, dados: NovoRegistro, motivo: string)` | `Registro` | Johannes | A definir |
| `rh.ts` | `cancelarRegistroDeMembro(id: string, motivo: string)` | `void` | Johannes | A definir |
| `requerimentos.ts` | `enviarRequerimento(dados: NovoRequerimento)` | `Requerimento` | Guilherme | Real desde 27/11 (B8 e G7: envia o anexo para `<meu id>/<uuid>.<ext>` e depois grava o pedido; se a gravação falhar, apaga o arquivo) |
| `requerimentos.ts` | `meusRequerimentos()` | `Requerimento[]` | Guilherme | Real desde 27/11 (B8 e G7; `anexoNome` vem null quando o arquivo já foi apagado) |
| `requerimentos.ts` | `linkDoAnexo(id: string)` | `string` | Guilherme, Johannes | Real desde 27/11 (J6: link temporário de 1 minuto) |
| `rh.ts` | `listarRequerimentos(situacao?: SituacaoRequerimento)` | `Requerimento[]` | Johannes | Real desde 27/11 (J7; antes de listar, apaga os anexos vencidos com `anexos_para_apagar` e `anexo_apagado`, sem travar a lista se falhar) |
| `rh.ts` | `responderRequerimento(id: string, aprovar: boolean, motivo?: string)` | `void` | Johannes | Real desde 27/11 (J7: `responder_requerimento`; na aprovação, apaga o arquivo e chama `anexo_apagado`) |
| `diretorias.ts` | `minhasDiretorias()` | `Diretoria[]` (setores que o logado dirige; vazio para quem não dirige) | Todos (sessão) | Diretorias acumuladas |
| `diretorias.ts` | `situacaoDosSetores()` | `SituacaoSetor[]` (todos os setores, com diretor ou vago; lida por quem tem painel do RH) | Johannes | Diretorias acumuladas |
| `diretorias.ts` | `atribuirDiretoria(setor: string, membroId: string)` | `void` (só quem dirige o RH e o `presidente`; troca o diretor se o setor já tem um) | Johannes | Diretorias acumuladas |
| `diretorias.ts` | `removerDiretoria(setor: string)` | `void` (só quem dirige o RH e o `presidente`) | Johannes | Diretorias acumuladas |
| `presenca.ts` | `quemEstaNaSede()` | `PresencaSede[]` | Guilherme, Johannes | Real desde 27/11 (B13 e G9) |
| `presenca.ts` | `estouNaSede()` | `boolean` | Guilherme | Real desde 27/11 (B13 e G9) |
| `presenca.ts` | `marcarNaSede()` | `void` | Guilherme | Real desde 27/11 (B13 e G9) |
| `presenca.ts` | `desmarcarNaSede()` | `boolean` (true = era a última pessoa; a tela pergunta se trancou) | Guilherme | Real desde 27/11; retorno desde 30/11 (sede aberta) |
| `presenca.ts` | `situacaoDaSede()` | `SituacaoSede` | Guilherme | 30/11 (sede aberta) |
| `presenca.ts` | `abrirSede()` | `void` | Guilherme | 30/11 (sede aberta) |
| `presenca.ts` | `fecharSede()` | `void` | Guilherme | 30/11 (sede aberta) |
| `notificacoes.ts` | `minhasNotificacoes()` | `PreferenciaNotificacao[]` (`todas` e os avisos que a pessoa pode receber; tudo começa ligado) | Victor | Notificações, parte 1 (30/11) |
| `notificacoes.ts` | `ligarNotificacao(tipo: TipoNotificacao, ligada: boolean)` | `void` (a escolha vale para a pessoa, em todos os aparelhos) | Victor | Notificações, parte 1 (30/11) |
| `notificacoes.ts` | `estadoNesteAparelho()` | `EstadoAparelho` (`sem-suporte` fora do site publicado ou sem a chave `VITE_VAPID_PUBLICA`; `precisa-instalar` no iPhone fora do app instalado; `bloqueado`; `desativado`; `ativado`). Na demonstração, sempre `desativado` | Victor | Notificações, parte 1 (30/11) |
| `notificacoes.ts` | `ativarNesteAparelho()` | `void` (pede a permissão do navegador, inscreve o aparelho e chama `registrar_aparelho`). Na demonstração, lança o aviso de que não ativa | Victor | Notificações, parte 1 (30/11) |
| `notificacoes.ts` | `confirmarNesteAparelho()` | `void` (com o aparelho já `ativado`, chama `registrar_aparelho` de novo com a mesma inscrição, que passa a ser de quem está logado; erros ignorados). Chamada ao entrar no painel (`useConfirmarAparelho` no `LayoutPainel`, uma vez por carregamento do site). Na demonstração, não faz nada | Victor | Notificações, partes 1 e 2 (30/11) |
| `notificacoes.ts` | `fecharAvisosDoCronometro()` | `void` (fecha neste aparelho as notificações com a tag `cronometro` que ainda estão na tela; erros ignorados). Chamada quando o cronômetro para, pelo botão ou pela notificação. Na demonstração, não faz nada | Victor | Notificações, parte 2 (01/12) |
| `notificacoes.ts` | `desativarNesteAparelho()` | `void` (chama `remover_aparelho` e desfaz a inscrição; erros ignorados). Usada pelo `sair()` | Victor | Notificações, parte 1 (30/11) |

**Botões das notificações:** o `public/sw.js` abre a página do aviso com `?acao=parar-cronometro` (botão **Parar** do "Cronômetro ligado", em `/membro`) ou `?acao=fechar-sede` (botão **Fechei** da "Sede vazia", em `/membro/sede` ou `/rh/sede`); **Continua aberta** só fecha a notificação. A página executa a ação uma vez com `useAcaoDaNotificacao` (`src/compartilhado/ui/`), tira o parâmetro da URL e confere a situação no banco antes, porque o aviso pode ser antigo ("Nenhum cronômetro ligado", "A sede já está fechada").

Sem `setor`, as funções do painel do RH consideram a EJ toda. Para o `diretor_setor`, elas sempre ficam no setor dele, mesmo que a tela peça outro. `motivo` em `responderRequerimento` é obrigatório na reprovação.

Semanas e meses são passados como strings ISO: semana = data da segunda-feira (`'2026-11-02'`), mês = `'2026-11'`.

**Novas funções:** quem precisar de uma função que não existe pede no grupo. Ela é criada primeiro com dados falsos (marcada `// FALSO`), acrescentada a esta tabela, e depois trocada pela real.
