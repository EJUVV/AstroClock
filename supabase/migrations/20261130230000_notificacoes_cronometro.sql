-- =============================================================================
-- AstroClock · notificações, parte 2: avisos do cronômetro (4, 5 e 10)
-- (seção 16 do regras-de-negocio.md; decidido pelo líder do projeto em 30/11/2026;
-- desenho em docs/superpowers/specs/2026-11-30-notificacoes-design.md, inclusive
-- "Parte 2: decisões de 30/11")
-- =============================================================================
-- Migração nova, depois da notificacoes_base (não muda a base, só acrescenta).
--
--   1. O limite do cronômetro (hoje 10h) vira a função limite_do_cronometro(),
--      usada pelo corte ao parar, pela edição de um cronômetro já parado
--      (registros_regras_do_site), pela tarefa que encerra os esquecidos e pelo
--      aviso 5. O corte continua igual.
--   2. Gatilho registros_avisar_cronometro em registros:
--        - cronômetro ligado (origem cronometro, sem fim, não cancelado):
--          aviso 4 "Cronômetro ligado" para o dono;
--        - registro que passa a precisar de revisão: aviso 5 "Cronômetro em
--          revisão" para o dono e aviso 10 "Cronômetro para revisar" para quem
--          revisa (perfil rh, quem dirige o RH e presidente, ativos, menos o dono).
--          Os pedaços dos dias seguintes (cronômetro que passou da meia-noite)
--          nascem por insert, já com fim: não avisam de novo.
--   3. avisos_com_horario(): a tarefa enviar-notificacoes (a cada 5 minutos)
--      põe na fila o aviso 4 "ligado há 3h" e o aviso 5 "1h antes do limite"
--      dos cronômetros ligados. A chave de cada aviso não deixa repetir.
--   4. pegar_para_envio devolve também o tipo (o aparelho escolhe botões e
--      agrupamento por ele).
--   5. minhas_notificacoes: sede vazia para todos; cronômetro ligado e perto do
--      limite para quem tem cronômetro (membro e rh); cronômetro para revisar
--      para quem revisa. ligar_notificacao já valida por ela.
-- Avisos 4 e 5 só para quem tem cronômetro (perfil_tem_meta: membro e rh).
-- Internas: limite_do_cronometro (também roda nos gatilhos do corte e das regras
-- do site, que rodam como quem mexe pelo site, por isso o authenticated executa),
-- avisos_com_horario e o gatilho registros_avisar_cronometro.
-- Depende da 20261130210000_notificacoes_base: aplique antes.
-- =============================================================================


-- 0. Guarda: sem a notificacoes_base, para aqui com erro claro ----------------------

do $$
begin
  if to_regclass('public.fila_notificacoes') is null then
    raise exception 'Aplique antes a 20261130210000_notificacoes_base (falta a tabela public.fila_notificacoes).';
  end if;
end
$$;


-- 1. O limite do cronômetro ---------------------------------------------------------

-- [PENDENTE na seção 4] o limite de 10h será reavaliado no piloto: muda só aqui.
create or replace function public.limite_do_cronometro()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '10 hours'
$$;

comment on function public.limite_do_cronometro() is
  'O limite do cronômetro (hoje 10h): o corte ao parar, a edição de um cronômetro já parado, a tarefa que encerra os esquecidos e o aviso 5 usam esta função.';

-- Os gatilhos do corte (registros_ao_parar_cronometro) e das regras do site
-- (registros_regras_do_site) rodam como quem mexe pelo site: o authenticated
-- precisa executar.
revoke execute on function public.limite_do_cronometro() from public, anon;
grant execute on function public.limite_do_cronometro() to authenticated;

-- 1.1 Parar o cronômetro: a mesma da 20261119111000_cronometro_encerra_sozinho,
--     só com o limite vindo de limite_do_cronometro().
create or replace function public.registros_ao_parar_cronometro()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_fim_real   timestamptz;
  v_meia_noite timestamptz;
begin
  if not (new.origem = 'cronometro' and old.fim is null and new.fim is not null and not new.cancelado) then
    return new;
  end if;

  -- pelo site, vale a hora do servidor
  if current_user = 'authenticated' then
    new.fim := now();
  end if;

  v_fim_real := new.fim;

  -- passou do limite (hoje 10h): fica com o limite e vai para a revisão do RH
  if v_fim_real - new.inicio > public.limite_do_cronometro() then
    v_fim_real := new.inicio + public.limite_do_cronometro();
    new.precisa_revisao := true;
  end if;

  -- passou da meia-noite: este registro fica só com o primeiro dia, e o gatilho
  -- de depois do update cria o resto (o fim de verdade fica guardado até lá)
  v_meia_noite := (((new.inicio at time zone 'America/Sao_Paulo')::date + 1)::timestamp)
                  at time zone 'America/Sao_Paulo';
  if v_fim_real > v_meia_noite then
    new.fim := v_meia_noite;
    perform set_config('astroclock.fim_real_' || replace(new.id::text, '-', '_'), v_fim_real::text, true);
  else
    new.fim := v_fim_real;
  end if;

  return new;
end;
$$;

revoke all on function public.registros_ao_parar_cronometro() from public, anon, authenticated;

-- 1.2 Tarefa que encerra os esquecidos: a mesma da 20261119111000, com o limite
--     vindo de limite_do_cronometro().
create or replace function public.encerrar_cronometros_esquecidos()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
begin
  -- o gatilho 1.1 corta no limite, manda para revisão e divide na meia-noite
  update public.registros
     set fim = now()
   where origem = 'cronometro'
     and fim is null
     and not cancelado
     and inicio <= now() - public.limite_do_cronometro();
  get diagnostics n = row_count;
  return n;
end;
$$;

comment on function public.encerrar_cronometros_esquecidos() is
  'Encerra os cronômetros ligados há mais que o limite (limite_do_cronometro, hoje 10h): ficam com o limite e em revisão. Roda pelo pg_cron a cada 5 minutos.';

revoke all on function public.encerrar_cronometros_esquecidos() from public, anon, authenticated;

-- 1.3 Regras do site: a mesma da 20261119111000, só com o limite vindo de
--     limite_do_cronometro() (editar um cronômetro já parado para mais que o
--     limite). O gatilho registros_regras_do_site continua o mesmo.
create or replace function public.registros_regras_do_site()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  hoje    constant date := (now() at time zone 'America/Sao_Paulo')::date;
  parando boolean;
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.cancelado or new.precisa_revisao then
      raise exception 'Registro novo não pode nascer cancelado ou em revisão.'
        using errcode = '23514';
    end if;
    if new.origem = 'cronometro'
       and (new.fim is not null
            or new.inicio not between now() - interval '5 minutes' and now() + interval '1 minute')
    then
      raise exception 'O cronômetro começa agora e sem fim.' using errcode = '23514';
    end if;
    if new.origem = 'cronometro' and new.descricao !~ '\S' then
      raise exception 'A descrição é obrigatória.' using errcode = '23514';
    end if;
    if new.fim > now() + interval '1 minute' then
      raise exception 'O fim não pode ser no futuro.' using errcode = '23514';
    end if;
    if (new.inicio at time zone 'America/Sao_Paulo')::date not between hoje - 7 and hoje then
      raise exception 'Só dá para lançar horas de hoje até 7 dias atrás. Para outras datas, peça ao RH.'
        using errcode = '23514';
    end if;
    return new;
  end if;

  -- UPDATE
  if old.cancelado then
    raise exception 'Registro cancelado não pode mais ser alterado.' using errcode = '23514';
  end if;
  if old.fim is not null and new.fim is null then
    raise exception 'Registro encerrado não volta a ficar ligado.' using errcode = '23514';
  end if;
  if old.precisa_revisao and not new.precisa_revisao then
    raise exception 'Só o RH tira um cronômetro da revisão.' using errcode = '42501';
  end if;

  parando := new.origem = 'cronometro' and old.fim is null and new.fim is not null;

  if parando then
    -- o fim (hora do servidor), o teto do limite e a meia-noite são do gatilho 1.1
    if new.inicio is distinct from old.inicio then
      raise exception 'Ao parar o cronômetro, o início não muda.' using errcode = '23514';
    end if;
  else
    if old.criado_em < now() - interval '7 days' then
      raise exception 'Só dá para alterar ou cancelar até 7 dias depois de lançar. Depois disso, peça ao RH.'
        using errcode = '23514';
    end if;
    if new.inicio is distinct from old.inicio
       and (new.inicio at time zone 'America/Sao_Paulo')::date not between hoje - 7 and hoje
    then
      raise exception 'Só dá para lançar horas de hoje até 7 dias atrás. Para outras datas, peça ao RH.'
        using errcode = '23514';
    end if;
    if new.fim is distinct from old.fim and new.fim > now() + interval '1 minute' then
      raise exception 'O fim não pode ser no futuro.' using errcode = '23514';
    end if;
    -- editar um cronômetro já parado para mais que o limite: fica com o limite e vai para revisão
    if new.origem = 'cronometro' and new.fim is not null
       and new.fim - new.inicio > public.limite_do_cronometro()
    then
      new.fim := new.inicio + public.limite_do_cronometro();
      new.precisa_revisao := true;
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.registros_regras_do_site() from public, anon, authenticated;


-- 2. Avisos na hora: gatilho em registros -------------------------------------------
-- Ligou o cronômetro: aviso 4 para o dono. Passou a precisar de revisão (parou no
-- limite, pelo site, pela tarefa ou pelo SQL Editor): aviso 5 para o dono e
-- aviso 10 para quem revisa, menos o dono.

create or replace function public.registros_avisar_cronometro()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_nome   text;
  v_perfil public.perfil;
  v_algum  boolean := false;
  m        record;
begin
  if tg_op = 'INSERT' then
    if new.origem <> 'cronometro' or new.fim is not null or new.cancelado then
      return null;
    end if;
  elsif old.precisa_revisao or not new.precisa_revisao or new.cancelado then
    return null;
  end if;

  select split_part(btrim(x.nome), ' ', 1), x.perfil into v_nome, v_perfil
    from public.membros x where x.id = new.membro_id;

  if tg_op = 'INSERT' then
    if not public.perfil_tem_meta(v_perfil) then
      return null;
    end if;
    v_algum := public.enfileirar_notificacao(
      new.membro_id, 'cronometro_ligado', 'Cronômetro ligado',
      'Desde ' || to_char(new.inicio at time zone 'America/Sao_Paulo', 'HH24:MI'),
      '/membro', 'cronometro_ligado:' || new.id || ':inicio');

  else   -- passou a precisar de revisão
    if public.perfil_tem_meta(v_perfil) then
      v_algum := public.enfileirar_notificacao(
        new.membro_id, 'cronometro_limite', 'Cronômetro em revisão',
        'Seu cronômetro parou sozinho e foi para revisão',
        '/membro/registros', 'cronometro_limite:' || new.id || ':revisao');
    end if;

    for m in
      select x.id from public.membros x
       where x.ativo
         and x.id <> new.membro_id
         and (x.perfil in ('rh', 'presidente') or public.dirige_rh(x.id))
    loop
      if public.enfileirar_notificacao(
           m.id, 'cronometro_revisao', 'Cronômetro para revisar',
           'Cronômetro de ' || v_nome || ' parou sozinho e espera revisão',
           '/rh/cronometros', 'cronometro_revisao:' || new.id) then
        v_algum := true;
      end if;
    end loop;
  end if;

  -- Só chama a função que envia se algum aviso entrou na fila.
  if v_algum then
    perform public.chamar_envio();
  end if;
  return null;
end;
$$;

-- Sem "update of precisa_revisao": a revisão é marcada pelo gatilho do corte
-- (before update), e o "update of" só olha as colunas do comando.
create or replace trigger registros_avisar_cronometro
  after insert or update on public.registros
  for each row execute function public.registros_avisar_cronometro();


-- 3. Avisos com horário (pela tarefa enviar-notificacoes) ---------------------------
-- Cronômetros ligados (sem fim, não cancelados) de quem tem cronômetro:
--   - ligado há 3h ou mais: aviso 4 "Cronômetro ligado há 3h";
--   - a 1h do limite ou menos: aviso 5 "Cronômetro perto do limite".
-- A chave de cada aviso não deixa repetir a cada 5 minutos.

create or replace function public.avisos_com_horario()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in
    select g.id, g.membro_id, g.inicio
      from public.registros g
      join public.membros m on m.id = g.membro_id
     where g.origem = 'cronometro'
       and g.fim is null
       and not g.cancelado
       and g.inicio <= now() - interval '3 hours'
       and public.perfil_tem_meta(m.perfil)
  loop
    perform public.enfileirar_notificacao(
      r.membro_id, 'cronometro_ligado', 'Cronômetro ligado há 3h',
      'Desde ' || to_char(r.inicio at time zone 'America/Sao_Paulo', 'HH24:MI'),
      '/membro', 'cronometro_ligado:' || r.id || ':3h');

    if r.inicio <= now() - (public.limite_do_cronometro() - interval '1 hour') then
      perform public.enfileirar_notificacao(
        r.membro_id, 'cronometro_limite', 'Cronômetro perto do limite',
        'Seu cronômetro para sozinho em 1h',
        '/membro', 'cronometro_limite:' || r.id || ':1h');
    end if;
  end loop;
  -- Não chama o envio: a tarefa roda chamar_envio_se_pendente logo depois.
end;
$$;

comment on function public.avisos_com_horario() is
  'Interna. Põe na fila os avisos com horário (cronômetro ligado há 3h; 1h antes do limite). Roda pela tarefa enviar-notificacoes a cada 5 minutos.';


-- 4. pegar_para_envio devolve também o tipo -----------------------------------------
-- Mudar as colunas devolvidas exige drop + create (o replace não deixa).

drop function public.pegar_para_envio(int);

create function public.pegar_para_envio(p_limite int default 100)
returns table (fila_id uuid, titulo text, corpo text, url text, endpoint text, p256dh text, auth text, tipo text)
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
    returning f.id, f.membro_id, f.titulo, f.corpo, f.url, f.tipo
  )
  select p.id, p.titulo, p.corpo, p.url, a.endpoint, a.p256dh, a.auth, p.tipo
  from pegos p
  join public.aparelhos_notificacao a on a.membro_id = p.membro_id
$$;

comment on function public.pegar_para_envio(int) is
  'Para a função que envia (service_role). Pega avisos esperando envio, uma linha por aparelho, com o tipo, e os marca como pegos. Aviso de quem não tem aparelho vira enviado.';


-- 5. Configurações: cada um vê só os avisos que pode receber ------------------------
-- Todos: o geral e os da sede. Quem tem cronômetro (membro e rh): cronômetro
-- ligado e perto do limite. Quem revisa (rh, quem dirige o RH e presidente):
-- cronômetro para revisar. Os da parte 3 entram depois (ordem 7 a 10).

create or replace function public.minhas_notificacoes()
returns table (tipo text, ligada boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with eu as (
    select m.id, m.perfil,
           public.perfil_tem_meta(m.perfil) as tem_cronometro,
           (m.perfil in ('rh', 'presidente') or public.dirige_rh(m.id)) as revisa
      from public.membros m
     where m.id = public.meu_id()
  )
  select t.tipo,
         not exists (select 1 from public.notificacoes_desligadas d
                      where d.membro_id = eu.id and d.tipo = t.tipo)
  from eu
  cross join (values
    (1,  'todas',              true),
    (2,  'sede_aberta',        true),
    (3,  'sede_fechada',       true),
    (4,  'sede_vazia',         true),
    (5,  'cronometro_ligado',  false),
    (6,  'cronometro_limite',  false),
    (11, 'cronometro_revisao', false)
  ) as t (ordem, tipo, todos)
  where t.todos
     or (t.tipo in ('cronometro_ligado', 'cronometro_limite') and eu.tem_cronometro)
     or (t.tipo = 'cronometro_revisao' and eu.revisa)
  order by t.ordem
$$;

comment on function public.minhas_notificacoes() is
  'Os avisos que quem chama pode receber (e ligar e desligar), e se estão ligados. ''todas'' = o botão geral.';


-- 6. Tarefa do pg_cron: avisos com horário e depois o envio -------------------------

-- mesmo nome = atualiza a tarefa da notificacoes_base (não duplica)
select cron.schedule(
  'enviar-notificacoes',
  '*/5 * * * *',
  'select public.avisos_com_horario(); select public.chamar_envio_se_pendente();'
);


-- 7. Quem chama ----------------------------------------------------------------------

revoke execute on function
  public.registros_avisar_cronometro(),
  public.avisos_com_horario(),
  public.pegar_para_envio(int)
from public, anon, authenticated;

grant execute on function public.pegar_para_envio(int) to service_role;
