-- =============================================================================
-- AstroClock · notificações, parte 1: base + sede aberta e fechada
-- (seção 16 do regras-de-negocio.md; decidido pelo líder do projeto em 30/11/2026;
-- desenho em docs/superpowers/specs/2026-11-30-notificacoes-design.md)
-- =============================================================================
-- Migração nova, depois da sede_aberta. Guarda os aparelhos de cada pessoa, o que
-- cada uma desligou e uma fila de avisos. Um gatilho em aberturas_sede põe na fila
-- "Ana abriu a sede" e "Ana fechou a sede" e chama, pelo pg_net, a função do
-- servidor (Edge Function) que envia. Uma tarefa do pg_cron, a cada 5 minutos,
-- chama de novo se ficou aviso sem enviar.
--
-- Regras:
--   - Os avisos da sede vão para todas as pessoas ativas com aparelho, menos quem
--     abriu ou fechou. O fechamento automático da meia-noite (fechada_por null)
--     não avisa.
--   - Tudo começa ligado. Cada pessoa desliga um tipo de aviso ou todos ('todas').
--     A escolha vale para a pessoa, em todos os aparelhos.
--   - A chave de cada aviso é única por pessoa: o mesmo fato avisa uma vez.
--   - Um aparelho (endpoint) é de uma pessoa só: quem registrou por último. Sair
--     da conta apaga o aparelho; o que o serviço de entrega recusa como vencido
--     também é apagado.
--   - Sem os segredos no Vault (testes, banco ainda sem configurar), chamar o
--     envio não faz nada: abrir e fechar a sede funcionam igual.
--   - As tabelas não são lidas direto: tudo pelas funções.
-- Erros das regras com errcode P0002 (o site mostra a mensagem).
-- Pelo site (notificacoes.ts): registrar_aparelho, remover_aparelho,
-- minhas_notificacoes, ligar_notificacao.
-- Pela função que envia (service_role): pegar_para_envio, marcar_enviadas,
-- apagar_aparelho_vencido.
-- Depende da 20261130120000_sede_aberta (tabela aberturas_sede): aplique antes.
-- Internas: enfileirar_notificacao, chamar_envio, chamar_envio_se_pendente e o
-- gatilho aberturas_sede_avisar.
-- No Vault (o Victor guarda, uma vez por projeto): notificacoes_url (endereço da
-- função) e notificacoes_segredo (vai no header x-segredo).
-- =============================================================================


-- 0. Guarda: sem a sede_aberta, para aqui com erro claro --------------------------------

do $$
begin
  if to_regclass('public.aberturas_sede') is null then
    raise exception 'Aplique antes a 20261130120000_sede_aberta (falta a tabela public.aberturas_sede).';
  end if;
end
$$;


-- 1. Tabelas -------------------------------------------------------------------------

create table public.aparelhos_notificacao (
  id         uuid primary key default gen_random_uuid(),
  membro_id  uuid not null references public.membros (id),
  endpoint   text not null unique,   -- endereço de entrega que o navegador gera
  p256dh     text not null,          -- as duas chaves da inscrição
  auth       text not null,
  criado_em  timestamptz not null default now(),
  usado_em   timestamptz not null default now(),   -- último registro
  constraint aparelhos_notificacao_https check (endpoint ~ '^https://')
);

comment on table public.aparelhos_notificacao is
  'Inscrição de cada aparelho para receber notificações (Web Push). Um endpoint é de uma pessoa só. Lida só pelas funções.';

create index aparelhos_notificacao_membro on public.aparelhos_notificacao (membro_id);

-- Os tipos de aviso das 3 partes (seção 16) valem nas duas tabelas abaixo.
-- 'todas' é o botão geral (só em notificacoes_desligadas).
create table public.notificacoes_desligadas (
  membro_id uuid not null references public.membros (id),
  tipo      text not null,
  primary key (membro_id, tipo),
  constraint notificacoes_desligadas_tipo check (tipo in (
    'todas',
    'sede_aberta', 'sede_fechada', 'sede_vazia', 'cronometro_ligado', 'cronometro_limite',
    'lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo', 'cronometro_revisao'))
);

comment on table public.notificacoes_desligadas is
  'O que cada pessoa desligou. Sem linha = ligado. ''todas'' = o botão geral. Lida só pelas funções.';

create table public.fila_notificacoes (
  id         uuid primary key default gen_random_uuid(),
  membro_id  uuid not null references public.membros (id),
  tipo       text not null,
  titulo     text not null,
  corpo      text not null,
  url        text not null,          -- para onde o toque leva
  chave      text not null,          -- o mesmo fato tem a mesma chave: avisa uma vez
  criada_em  timestamptz not null default now(),
  pegada_em  timestamptz,            -- quando a função que envia pegou
  enviada_em timestamptz,            -- null = ainda não saiu
  tentativas int not null default 0,
  constraint fila_notificacoes_chave unique (membro_id, chave),
  constraint fila_notificacoes_tipo check (tipo in (
    'sede_aberta', 'sede_fechada', 'sede_vazia', 'cronometro_ligado', 'cronometro_limite',
    'lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo', 'cronometro_revisao'))
);

comment on table public.fila_notificacoes is
  'Avisos a enviar e já enviados (enviada_em). Nada é apagado aqui. Lida só pelas funções.';

-- O que ainda falta enviar.
create index fila_notificacoes_pendentes on public.fila_notificacoes (criada_em) where enviada_em is null;

alter table public.aparelhos_notificacao   enable row level security;
alter table public.notificacoes_desligadas enable row level security;
alter table public.fila_notificacoes       enable row level security;
revoke all on table
  public.aparelhos_notificacao,
  public.notificacoes_desligadas,
  public.fila_notificacoes
from public, anon, authenticated;


-- 2. pg_net: o banco chama a função que envia sem esperar a resposta -----------------

create extension if not exists pg_net with schema extensions;

-- Atenção: o schema net e o que tem nele são do supabase_admin, que libera tudo
-- para public. O postgres (quem roda as migrações) não consegue tirar esse acesso
-- (o revoke não faz nada; conferido no horas-dev em 30/11/2026). Quem protege é a
-- API: o site só alcança os schemas expostos (public e graphql_public, em
-- config.toml e no painel do Supabase). Nunca expor o schema net na API.


-- 3. Aparelhos (pelo site) -----------------------------------------------------------

-- Registra o aparelho de quem chama. O mesmo navegador usado por outra conta passa
-- a ser de quem registrou por último. Guarda no máximo 10 aparelhos por pessoa.
create or replace function public.registrar_aparelho(p_endpoint text, p_p256dh text, p_auth text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth)
  values (eu, p_endpoint, p_p256dh, p_auth)
  on conflict (endpoint) do update
     set membro_id = excluded.membro_id,
         p256dh    = excluded.p256dh,
         auth      = excluded.auth,
         usado_em  = now();

  -- No máximo 10 aparelhos por pessoa: passou disso, sai o usado há mais tempo.
  delete from public.aparelhos_notificacao a
   where a.membro_id = eu
     and a.endpoint <> p_endpoint
     and a.id not in (
       select x.id from public.aparelhos_notificacao x
        where x.membro_id = eu
        order by (x.endpoint = p_endpoint) desc, x.usado_em desc, x.criado_em desc
        limit 10
     );
end;
$$;

-- Remove o aparelho, se for de quem chama (ao sair da conta ou desativar).
create or replace function public.remover_aparelho(p_endpoint text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.aparelhos_notificacao
   where endpoint = p_endpoint
     and membro_id = public.meu_id()
$$;


-- 4. Configurações (pelo site) -------------------------------------------------------

-- Os avisos que a pessoa pode ligar e desligar e se estão ligados.
-- Nesta parte: o geral e os dois da sede (os outros entram nas partes 2 e 3).
create or replace function public.minhas_notificacoes()
returns table (tipo text, ligada boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select t.tipo,
         not exists (select 1 from public.notificacoes_desligadas d
                      where d.membro_id = public.meu_id() and d.tipo = t.tipo)
  from (values (1, 'todas'), (2, 'sede_aberta'), (3, 'sede_fechada')) as t (ordem, tipo)
  where public.meu_id() is not null
  order by t.ordem
$$;

create or replace function public.ligar_notificacao(p_tipo text, p_ligada boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  if not exists (select 1 from public.minhas_notificacoes() x where x.tipo = p_tipo) then
    raise exception 'Tipo de notificação inválido' using errcode = 'P0002';
  end if;

  if p_ligada then
    delete from public.notificacoes_desligadas where membro_id = eu and tipo = p_tipo;
  else
    insert into public.notificacoes_desligadas (membro_id, tipo) values (eu, p_tipo)
    on conflict do nothing;
  end if;
end;
$$;


-- 5. Pôr na fila e chamar o envio (internas) ----------------------------------------

-- Põe o aviso na fila. false = não entrou: pessoa desativada, sem aparelho, com o
-- aviso (ou todos) desligado, ou chave repetida.
create or replace function public.enfileirar_notificacao(
  p_membro uuid, p_tipo text, p_titulo text, p_corpo text, p_url text, p_chave text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.membros m where m.id = p_membro and m.ativo)
     or not exists (select 1 from public.aparelhos_notificacao a where a.membro_id = p_membro)
     or exists (select 1 from public.notificacoes_desligadas d
                 where d.membro_id = p_membro and d.tipo in ('todas', p_tipo)) then
    return false;
  end if;

  insert into public.fila_notificacoes (membro_id, tipo, titulo, corpo, url, chave)
  values (p_membro, p_tipo, p_titulo, p_corpo, p_url, p_chave)
  on conflict (membro_id, chave) do nothing;
  return found;
end;
$$;

-- Chama a função que envia, pelo pg_net (não espera a resposta; o pedido só sai
-- quando a transação termina). Sem os segredos no Vault, não faz nada. Nunca dá
-- erro: se a chamada falhar (endereço errado, problema no pg_net), só avisa no log.
create or replace function public.chamar_envio()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url     text;
  v_segredo text;
begin
  select s.decrypted_secret into v_url     from vault.decrypted_secrets s where s.name = 'notificacoes_url';
  select s.decrypted_secret into v_segredo from vault.decrypted_secrets s where s.name = 'notificacoes_segredo';
  if v_url is null or v_segredo is null then
    return;
  end if;

  perform net.http_post(
    url     := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-segredo', v_segredo),
    body    := '{}'::jsonb
  );
exception when others then
  -- Nunca derruba quem chamou (abrir e fechar a sede): o aviso fica na fila e a
  -- tarefa enviar-notificacoes tenta de novo.
  raise warning 'Notificações: não deu para chamar a função que envia (%). O aviso fica na fila.', sqlerrm;
end;
$$;

-- Para a tarefa do pg_cron: só chama se houver aviso esperando envio (não enviado,
-- não pego há pouco e com menos de 5 tentativas, o mesmo que pegar_para_envio pega).
create or replace function public.chamar_envio_se_pendente()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.fila_notificacoes f
     where f.enviada_em is null
       and f.tentativas < 5
       and (f.pegada_em is null or f.pegada_em < now() - interval '10 minutes')
  ) then
    perform public.chamar_envio();
  end if;
end;
$$;


-- 6. Para a função que envia (só service_role) ---------------------------------------

-- Pega até p_limite avisos esperando envio e devolve uma linha por aparelho da
-- pessoa. Marca como pegos (pegada_em, tentativas + 1): duas execuções ao mesmo
-- tempo não pegam o mesmo aviso. Aviso pego e não marcado como enviado volta a
-- ser pego depois de 10 minutos, até 5 tentativas. Aviso de quem não tem mais
-- aparelho é marcado como enviado (não há para onde mandar) e não volta.
create or replace function public.pegar_para_envio(p_limite int default 100)
returns table (fila_id uuid, titulo text, corpo text, url text, endpoint text, p256dh text, auth text)
language sql
security definer
set search_path = ''
as $$
  with pegos as (
    update public.fila_notificacoes f
       set pegada_em  = now(),
           tentativas = f.tentativas + 1,
           enviada_em = case
             when exists (select 1 from public.aparelhos_notificacao a where a.membro_id = f.membro_id)
             then null else now() end
     where f.id in (
       select x.id from public.fila_notificacoes x
        where x.enviada_em is null
          and x.tentativas < 5
          and (x.pegada_em is null or x.pegada_em < now() - interval '10 minutes')
        order by x.criada_em
        limit p_limite
        for update skip locked
     )
    returning f.id, f.membro_id, f.titulo, f.corpo, f.url
  )
  select p.id, p.titulo, p.corpo, p.url, a.endpoint, a.p256dh, a.auth
  from pegos p
  join public.aparelhos_notificacao a on a.membro_id = p.membro_id
$$;

create or replace function public.marcar_enviadas(p_ids uuid[])
returns void
language sql
security definer
set search_path = ''
as $$
  update public.fila_notificacoes
     set enviada_em = now()
   where id = any (p_ids)
     and enviada_em is null
$$;

-- O serviço de entrega recusou o endpoint como vencido (404/410): apaga.
create or replace function public.apagar_aparelho_vencido(p_endpoint text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.aparelhos_notificacao where endpoint = p_endpoint
$$;


-- 7. Avisos da sede: gatilho em aberturas_sede ---------------------------------------
-- Abriu: "Ana abriu a sede". Fechou (por alguém): "Ana fechou a sede". Para todas
-- as pessoas ativas menos quem fez; perfil membro abre /membro/sede, os outros
-- /rh/sede. Abertura inserida já fechada ou de dia anterior (à mão, pelo SQL
-- Editor) não avisa.

create or replace function public.aberturas_sede_avisar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_quem   uuid;
  v_tipo   text;
  v_titulo text;
  v_acao   text;
  v_nome   text;
  v_algum  boolean := false;
  m        record;
begin
  if tg_op = 'INSERT' then
    if new.fechada_em is not null or new.aberta_em < public.inicio_de_hoje() then
      return null;
    end if;
    v_quem := new.aberta_por;
    v_tipo := 'sede_aberta';
    v_titulo := 'Sede aberta';
    v_acao := 'abriu a sede';
  elsif old.fechada_em is null and new.fechada_em is not null and new.fechada_por is not null then
    v_quem := new.fechada_por;
    v_tipo := 'sede_fechada';
    v_titulo := 'Sede fechada';
    v_acao := 'fechou a sede';
  else
    return null;
  end if;

  select split_part(btrim(x.nome), ' ', 1) into v_nome from public.membros x where x.id = v_quem;

  for m in
    select x.id, x.perfil from public.membros x where x.ativo and x.id <> v_quem
  loop
    if public.enfileirar_notificacao(
         m.id, v_tipo, v_titulo, v_nome || ' ' || v_acao,
         case when m.perfil = 'membro' then '/membro/sede' else '/rh/sede' end,
         v_tipo || ':' || new.id) then
      v_algum := true;
    end if;
  end loop;

  -- Só chama a função que envia se algum aviso entrou na fila.
  if v_algum then
    perform public.chamar_envio();
  end if;
  return null;
end;
$$;

create or replace trigger aberturas_sede_avisar
  after insert or update on public.aberturas_sede
  for each row execute function public.aberturas_sede_avisar();


-- 8. Tarefa do pg_cron: reenvia o que ficou na fila ----------------------------------

-- mesmo nome = atualiza a tarefa (rodar de novo não duplica); pg_cron já ligado na B10
select cron.schedule(
  'enviar-notificacoes',
  '*/5 * * * *',
  'select public.chamar_envio_se_pendente()'
);


-- 9. Quem chama ----------------------------------------------------------------------

revoke execute on function
  public.enfileirar_notificacao(uuid, text, text, text, text, text),
  public.chamar_envio(),
  public.chamar_envio_se_pendente(),
  public.aberturas_sede_avisar(),
  public.pegar_para_envio(int),
  public.marcar_enviadas(uuid[]),
  public.apagar_aparelho_vencido(text)
from public, anon, authenticated;

grant execute on function
  public.pegar_para_envio(int),
  public.marcar_enviadas(uuid[]),
  public.apagar_aparelho_vencido(text)
to service_role;

revoke execute on function
  public.registrar_aparelho(text, text, text),
  public.remover_aparelho(text),
  public.minhas_notificacoes(),
  public.ligar_notificacao(text, boolean)
from public, anon;

grant execute on function
  public.registrar_aparelho(text, text, text),
  public.remover_aparelho(text),
  public.minhas_notificacoes(),
  public.ligar_notificacao(text, boolean)
to authenticated;

comment on function public.registrar_aparelho(text, text, text) is
  'Registra o aparelho (inscrição Web Push) de quem chama. O endpoint passa a ser de quem registrou por último. No máximo 10 por pessoa (sai o usado há mais tempo).';
comment on function public.remover_aparelho(text) is 'Remove o aparelho de quem chama (ao sair da conta).';
comment on function public.minhas_notificacoes() is
  'Os avisos que quem chama pode ligar e desligar, e se estão ligados. ''todas'' = o botão geral.';
comment on function public.ligar_notificacao(text, boolean) is
  'Liga ou desliga um aviso (ou ''todas'') para quem chama. Tipo fora de minhas_notificacoes() dá erro.';
comment on function public.enfileirar_notificacao(uuid, text, text, text, text, text) is
  'Interna. Põe o aviso na fila; false se a pessoa está desativada, sem aparelho, com o aviso desligado ou a chave já existe.';
comment on function public.chamar_envio() is
  'Interna. Chama a função que envia pelo pg_net (segredos notificacoes_url e notificacoes_segredo no Vault); sem eles, não faz nada. Nunca dá erro.';
comment on function public.chamar_envio_se_pendente() is
  'Interna. Chama o envio se houver aviso esperando. Roda pelo pg_cron a cada 5 minutos.';
comment on function public.pegar_para_envio(int) is
  'Para a função que envia (service_role). Pega avisos esperando envio, uma linha por aparelho, e os marca como pegos. Aviso de quem não tem aparelho vira enviado.';
comment on function public.marcar_enviadas(uuid[]) is 'Para a função que envia (service_role). Grava enviada_em.';
comment on function public.apagar_aparelho_vencido(text) is
  'Para a função que envia (service_role). Apaga o aparelho que o serviço de entrega recusou como vencido.';
