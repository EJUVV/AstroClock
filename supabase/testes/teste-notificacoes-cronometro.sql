-- =============================================================================
-- AstroClock · teste das notificações, parte 2: cronômetro (avisos 4, 5 e 10)
-- (seção 16 do regras-de-negocio.md; migração notificacoes_cronometro)
-- =============================================================================
-- Rode DEPOIS da migração notificacoes_cronometro, no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-notificacoes-cronometro.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: notificações do cronômetro passou" = passou.
-- Roda sem os segredos das notificações no Vault: aí chamar a função que envia
-- não faz nada.
-- Pessoas: Caio (membro, com aparelho), Rita (rh, com aparelho), Dora (dirige o
-- RH, com aparelho), Pedro (presidente, com aparelho) e Beto (membro, sem
-- aparelho). O presidente e o diretor do RH reais ficam desativados e o setor RH
-- real desmarcado só durante o teste (só pode haver um presidente ativo e um
-- setor RH): o zz Setor RH faz o papel.
-- As contas olham só os avisos dos zz: pessoas reais do banco de teste também
-- podem receber o aviso 10 dos cronômetros zz (tudo desfeito no fim).
-- =============================================================================

do $$
declare
  c_setor    constant uuid := 'f0000000-0000-4000-8000-000000000001';
  c_setor_rh constant uuid := 'f0000000-0000-4000-8000-000000000002';
  c_caio     constant uuid := 'f0000000-0000-4000-8000-0000000000a1';
  c_rita     constant uuid := 'f0000000-0000-4000-8000-0000000000a2';
  c_dora     constant uuid := 'f0000000-0000-4000-8000-0000000000a3';
  c_pedro    constant uuid := 'f0000000-0000-4000-8000-0000000000a4';
  c_beto     constant uuid := 'f0000000-0000-4000-8000-0000000000a5';
  hoje       date := (now() at time zone 'America/Sao_Paulo')::date;
  todos      uuid[];
  r          public.registros;
  v_id       uuid;
  v_desde    text;
  n          int;
  ok         boolean;
  msg        text;
  v_lista    text;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  todos := array[c_caio, c_rita, c_dora, c_pedro, c_beto];

  update public.membros set ativo = false where ativo and perfil in ('diretor_rh', 'presidente');
  update public.setores set eh_rh = false where eh_rh;

  insert into public.setores (id, nome, eh_rh) values
    (c_setor,    'zz Cronômetro',    false),
    (c_setor_rh, 'zz Cronômetro RH', true);
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_caio,  'Caio Zz',  'zz.cron.caio@ejuvv.com',  'membro',     c_setor,    true, '2020-01-01'),
    (c_rita,  'Rita Zz',  'zz.cron.rita@ejuvv.com',  'rh',         c_setor_rh, true, '2020-01-01'),
    (c_dora,  'Dora Zz',  'zz.cron.dora@ejuvv.com',  'diretor_rh', c_setor_rh, true, '2020-01-01'),
    (c_pedro, 'Pedro Zz', 'zz.cron.pedro@ejuvv.com', 'presidente', c_setor,    true, '2020-01-01'),
    (c_beto,  'Beto Zz',  'zz.cron.beto@ejuvv.com',  'membro',     c_setor,    true, '2020-01-01');

  -- Dora dirige o setor RH (é o que dá os poderes do diretor do RH).
  insert into public.diretorias (setor_id, membro_id) values (c_setor_rh, c_dora);
  insert into public.historico_diretorias (setor_id, membro_id, inicio) values (c_setor_rh, c_dora, now());

  -- Todos com aparelho, menos o Beto.
  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth) values
    (c_caio,  'https://zz/cron-caio',  'p', 'a'),
    (c_rita,  'https://zz/cron-rita',  'p', 'a'),
    (c_dora,  'https://zz/cron-dora',  'p', 'a'),
    (c_pedro, 'https://zz/cron-pedro', 'p', 'a');

  ---------------------------------------------------------------------------
  -- 1. O limite do cronômetro é uma função do banco: 10h
  ---------------------------------------------------------------------------
  assert public.limite_do_cronometro() = interval '10 hours',
    format('o limite do cronômetro deveria ser 10h (%s)', public.limite_do_cronometro());

  -- O limite muda só lá: nenhuma outra função do banco tem as 10h escritas.
  select string_agg(p.proname, ', ' order by p.proname) into v_lista
    from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.prokind = 'f'
     and p.proname <> 'limite_do_cronometro'
     and pg_get_functiondef(p.oid) like '%''10 hours''%';
  assert v_lista is null,
    format('estas funções ainda têm as 10h escritas em vez de limite_do_cronometro(): %s', v_lista);

  ---------------------------------------------------------------------------
  -- 2. Caio liga o cronômetro pelo site: aviso 4 "ao ligar" para ele
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.caio@ejuvv.com"}', true);
  insert into public.registros (inicio, local, descricao, origem)
    values (now(), 'online', 'zz cronômetro do Caio', 'cronometro')
    returning * into r;

  perform set_config('role', 'postgres', true);
  v_desde := 'Desde ' || to_char(r.inicio at time zone 'America/Sao_Paulo', 'HH24:MI');
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.tipo = 'cronometro_ligado'
     and f.titulo = 'Cronômetro ligado' and f.corpo = v_desde
     and f.url = '/membro' and f.chave = 'cronometro_ligado:' || r.id || ':inicio';
  assert n = 1, format('ligar o cronômetro deveria pôr "Cronômetro ligado" / "%s" na fila do Caio (%s)', v_desde, n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.membro_id <> c_caio and f.chave like '%' || r.id::text || '%';
  assert n = 0, format('o aviso de cronômetro ligado deveria ir só para o dono (%s a mais)', n);

  -- Cronômetro recém-ligado não gera aviso de 3h nem de 1h antes.
  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes f where f.chave like '%' || r.id::text || '%';
  assert n = 1, format('cronômetro recém-ligado não deveria gerar outros avisos (%s na fila)', n);

  update public.registros set cancelado = true where id = r.id;

  ---------------------------------------------------------------------------
  -- 3. Ligado há 3h05: aviso de 3h, uma vez só
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, local, descricao, origem)
    values (c_caio, now() - interval '3 hours 5 minutes', 'online', 'zz 3h', 'cronometro')
    returning * into r;
  perform public.avisos_com_horario();

  v_desde := 'Desde ' || to_char(r.inicio at time zone 'America/Sao_Paulo', 'HH24:MI');
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.tipo = 'cronometro_ligado'
     and f.titulo = 'Cronômetro ligado há 3h' and f.corpo = v_desde
     and f.url = '/membro' and f.chave = 'cronometro_ligado:' || r.id || ':3h';
  assert n = 1, format('cronômetro ligado há 3h05 deveria gerar o aviso de 3h (%s)', n);
  select count(*) into n from public.fila_notificacoes f where f.chave = 'cronometro_limite:' || r.id || ':1h';
  assert n = 0, 'cronômetro ligado há 3h05 não deveria gerar o aviso de 1h antes do limite';

  perform public.avisos_com_horario();   -- a tarefa roda de novo 5 minutos depois
  select count(*) into n from public.fila_notificacoes f where f.chave like '%' || r.id::text || '%';
  assert n = 2, format('rodar de novo não deveria repetir avisos (%s na fila: ao ligar + 3h)', n);

  update public.registros set cancelado = true where id = r.id;

  ---------------------------------------------------------------------------
  -- 4. Ligado há 9h05: aviso de 1h antes do limite (e o de 3h, que não havia)
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, local, descricao, origem)
    values (c_caio, now() - interval '9 hours 5 minutes', 'online', 'zz 9h', 'cronometro')
    returning * into r;
  perform public.avisos_com_horario();
  perform public.avisos_com_horario();

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.tipo = 'cronometro_limite'
     and f.titulo = 'Cronômetro perto do limite' and f.corpo = 'Seu cronômetro para sozinho em 1h'
     and f.url = '/membro' and f.chave = 'cronometro_limite:' || r.id || ':1h';
  assert n = 1, format('cronômetro ligado há 9h05 deveria gerar o aviso de 1h antes, uma vez (%s)', n);
  select count(*) into n from public.fila_notificacoes f where f.chave = 'cronometro_ligado:' || r.id || ':3h';
  assert n = 1, format('cronômetro ligado há 9h05 deveria gerar também o aviso de 3h (%s)', n);

  update public.registros set cancelado = true where id = r.id;

  ---------------------------------------------------------------------------
  -- 5. Parado com 2h, ou cancelado: nenhum aviso de 3h nem de 1h antes
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, fim, local, descricao, origem)
    values (c_caio, now() - interval '5 hours', now() - interval '3 hours', 'online', 'zz parado com 2h', 'cronometro')
    returning id into v_id;
  insert into public.registros (membro_id, inicio, local, descricao, origem, cancelado)
    values (c_caio, now() - interval '9 hours 30 minutes', 'online', 'zz cancelado', 'cronometro', true)
    returning * into r;
  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes f
   where f.chave like '%' || v_id::text || '%' or f.chave like '%' || r.id::text || '%';
  assert n = 0, format('cronômetro parado ou cancelado não deveria gerar aviso (%s)', n);

  update public.registros set cancelado = true where id = v_id;

  ---------------------------------------------------------------------------
  -- 6. Caio para um cronômetro de 12h que atravessa a meia-noite: vai para
  --    revisão. Aviso 5 para ele; aviso 10 para Rita, Dora e Pedro; nada
  --    para o Beto. Uma linha por pessoa, não uma por pedaço.
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, local, descricao, origem)
    values (c_caio, ((hoje - 2) + time '20:00') at time zone 'America/Sao_Paulo', 'online', 'zz 12h', 'cronometro')
    returning * into r;
  update public.registros set fim = r.inicio + interval '12 hours' where id = r.id;

  select count(*), bool_and(x.precisa_revisao) into n, ok from public.registros x
   where x.membro_id = c_caio and x.descricao = 'zz 12h';
  assert n = 2 and ok, format('o cronômetro de 12h deveria virar 2 partes em revisão (%s partes)', n);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.tipo = 'cronometro_limite'
     and f.titulo = 'Cronômetro em revisão' and f.corpo = 'Seu cronômetro parou sozinho e foi para revisão'
     and f.url = '/membro/registros' and f.chave = 'cronometro_limite:' || r.id || ':revisao';
  assert n = 1, format('o Caio deveria receber "Cronômetro em revisão" uma vez (%s)', n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.chave like 'cronometro_limite:%:revisao';
  assert n = 1, format('os pedaços da meia-noite não deveriam gerar outro aviso de revisão (%s)', n);

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.tipo = 'cronometro_revisao';
  assert v_lista = 'Dora Zz, Pedro Zz, Rita Zz',
    format('"Cronômetro para revisar" deveria ir para Dora, Pedro e Rita, uma vez cada (foi para %s)', v_lista);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.tipo = 'cronometro_revisao'
     and f.titulo = 'Cronômetro para revisar'
     and f.corpo = 'Cronômetro de Caio parou sozinho e espera revisão'
     and f.url = '/rh/cronometros' and f.chave = 'cronometro_revisao:' || r.id;
  assert n = 3, format('os 3 avisos para revisar deveriam ter título, texto, link e chave certos (%s certos)', n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_beto;
  assert n = 0, format('o Beto (membro, sem aparelho) não deveria receber nada (%s)', n);

  -- Aprovar e mexer de novo no registro não repete os avisos.
  update public.registros set precisa_revisao = false where id = r.id;
  update public.registros set precisa_revisao = true where id = r.id;
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos)
     and f.chave in ('cronometro_limite:' || r.id || ':revisao', 'cronometro_revisao:' || r.id);
  assert n = 4, format('o mesmo registro não deveria avisar duas vezes (%s na fila)', n);

  ---------------------------------------------------------------------------
  -- 7. Rita (rh) com cronômetro em revisão: aviso 10 para Dora e Pedro, não
  --    para a própria Rita (ela recebe o aviso 5)
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, local, descricao, origem)
    values (c_rita, ((hoje - 3) + time '08:00') at time zone 'America/Sao_Paulo', 'sede', 'zz Rita', 'cronometro')
    returning * into r;
  update public.registros set fim = r.inicio + interval '11 hours' where id = r.id;

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.chave = 'cronometro_revisao:' || r.id;
  assert v_lista = 'Dora Zz, Pedro Zz',
    format('o cronômetro da Rita deveria ir para revisão de Dora e Pedro, não dela (foi para %s)', v_lista);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.chave = 'cronometro_revisao:' || r.id
     and f.corpo = 'Cronômetro de Rita parou sozinho e espera revisão';
  assert n = 2, format('o texto deveria ter o primeiro nome da Rita (%s certos)', n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_rita and f.chave = 'cronometro_limite:' || r.id || ':revisao';
  assert n = 1, 'a Rita deveria receber "Cronômetro em revisão"';

  ---------------------------------------------------------------------------
  -- 8. A tarefa que encerra os esquecidos: cronômetro de 10h05 vai para
  --    revisão e os avisos 5 e 10 saem
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, local, descricao, origem)
    values (c_caio, now() - interval '10 hours 5 minutes', 'online', 'zz esquecido', 'cronometro')
    returning * into r;
  perform public.encerrar_cronometros_esquecidos();

  select x.* into r from public.registros x where x.id = r.id;
  assert r.fim is not null and r.precisa_revisao,
    'encerrar_cronometros_esquecidos: o cronômetro de 10h05 deveria parar e ir para revisão';
  select sum(x.fim - x.inicio)::text into msg from public.registros x
   where x.membro_id = c_caio and x.descricao = 'zz esquecido' and not x.cancelado;
  assert msg = '10:00:00', format('o corte deveria continuar em 10h (somou %s)', msg);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.chave = 'cronometro_limite:' || r.id || ':revisao';
  assert n = 1, 'o Caio deveria receber "Cronômetro em revisão" do cronômetro esquecido';
  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.chave = 'cronometro_revisao:' || r.id;
  assert v_lista = 'Dora Zz, Pedro Zz, Rita Zz',
    format('o cronômetro esquecido deveria ir para revisão de Dora, Pedro e Rita (foi para %s)', v_lista);

  ---------------------------------------------------------------------------
  -- 8b. Caio edita pelo site um cronômetro já parado para 12h: fica com o
  --     limite (limite_do_cronometro) e vai para revisão; os avisos 5 e 10 saem
  ---------------------------------------------------------------------------
  insert into public.registros (membro_id, inicio, fim, local, descricao, origem)
    values (c_caio, ((hoje - 5) + time '08:00') at time zone 'America/Sao_Paulo',
            ((hoje - 5) + time '10:00') at time zone 'America/Sao_Paulo', 'online', 'zz editado', 'cronometro')
    returning * into r;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.caio@ejuvv.com"}', true);
  update public.registros set fim = r.inicio + interval '12 hours' where id = r.id;
  perform set_config('role', 'postgres', true);

  select x.* into r from public.registros x where x.id = r.id;
  assert r.fim = r.inicio + public.limite_do_cronometro() and r.precisa_revisao,
    format('editar um cronômetro parado para 12h deveria ficar com o limite e ir para revisão (%s)', r.fim - r.inicio);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.chave = 'cronometro_limite:' || r.id || ':revisao';
  assert n = 1, 'a edição que passa do limite deveria avisar o Caio';
  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.chave = 'cronometro_revisao:' || r.id;
  assert v_lista = 'Dora Zz, Pedro Zz, Rita Zz',
    format('a edição que passa do limite deveria ir para revisão de Dora, Pedro e Rita (foi para %s)', v_lista);

  ---------------------------------------------------------------------------
  -- 9. Configurações: cada um vê só os avisos que pode receber
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.caio@ejuvv.com"}', true);
  select string_agg(x.tipo, ', ') into v_lista from public.minhas_notificacoes() x where x.tipo not in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo'); -- os da parte 3: teste-notificacoes-requerimentos
  assert v_lista = 'todas, sede_aberta, sede_fechada, sede_vazia, cronometro_ligado, cronometro_limite',
    format('o membro deveria ver os avisos da sede e do próprio cronômetro (%s)', v_lista);
  begin
    perform public.ligar_notificacao('cronometro_revisao', false);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%inválido%', format('o membro não deveria desligar um aviso que não recebe (%s)', msg);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.rita@ejuvv.com"}', true);
  select string_agg(x.tipo, ', ') into v_lista from public.minhas_notificacoes() x where x.tipo not in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'todas, sede_aberta, sede_fechada, sede_vazia, cronometro_ligado, cronometro_limite, cronometro_revisao',
    format('a rh deveria ver também o aviso para revisar (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.dora@ejuvv.com"}', true);
  select string_agg(x.tipo, ', ') into v_lista from public.minhas_notificacoes() x where x.tipo not in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'todas, sede_aberta, sede_fechada, sede_vazia, cronometro_revisao',
    format('quem dirige o RH deveria ver o aviso para revisar e não os do cronômetro (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.pedro@ejuvv.com"}', true);
  select string_agg(x.tipo, ', ') into v_lista from public.minhas_notificacoes() x where x.tipo not in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'todas, sede_aberta, sede_fechada, sede_vazia, cronometro_revisao',
    format('o presidente deveria ver o aviso para revisar e não os do cronômetro (%s)', v_lista);

  -- Pedro desliga "Cronômetro para revisar": o próximo não chega para ele.
  perform public.ligar_notificacao('cronometro_revisao', false);
  perform set_config('role', 'postgres', true);
  -- (cronômetro já parado que vai para revisão, como na edição que passa do limite)
  insert into public.registros (membro_id, inicio, fim, local, descricao, origem)
    values (c_caio, ((hoje - 4) + time '08:00') at time zone 'America/Sao_Paulo',
            ((hoje - 4) + time '10:00') at time zone 'America/Sao_Paulo', 'online', 'zz desligado', 'cronometro')
    returning * into r;
  update public.registros set precisa_revisao = true where id = r.id;
  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.chave = 'cronometro_revisao:' || r.id;
  assert v_lista = 'Dora Zz, Rita Zz',
    format('com o aviso desligado, o Pedro não deveria receber (foi para %s)', v_lista);

  ---------------------------------------------------------------------------
  -- 10. O site não chama a função dos avisos com horário
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.cron.caio@ejuvv.com"}', true);
  begin perform public.avisos_com_horario(); raise exception 'FALHOU: o site chamou avisos_com_horario'; exception when insufficient_privilege then null; end;
  begin perform * from public.pegar_para_envio(); raise exception 'FALHOU: o site pegou a fila de envio'; exception when insufficient_privilege then null; end;

  ---------------------------------------------------------------------------
  -- 11. A função que envia recebe o tipo de cada aviso
  ---------------------------------------------------------------------------
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
  select string_agg(distinct p.tipo, ', ' order by p.tipo) into v_lista
    from public.pegar_para_envio(1000) p
    join public.fila_notificacoes f on f.id = p.fila_id
   where f.membro_id = c_caio and f.tipo like 'cronometro%';   -- (o pódio da parte 3 também pode avisar o Caio)
  assert v_lista = 'cronometro_ligado, cronometro_limite',
    format('pegar_para_envio deveria devolver o tipo de cada aviso (%s)', v_lista);

  -- A tarefa do pg_cron roda os avisos com horário e depois o envio (num banco
  -- sem pg_cron, pula).
  if to_regclass('cron.job') is not null then
    select count(*) into n from cron.job
     where jobname = 'enviar-notificacoes' and schedule = '*/5 * * * *'
       and command = 'select public.avisos_com_horario(); select public.chamar_envio_se_pendente();';
    assert n = 1, 'a tarefa enviar-notificacoes deveria rodar avisos_com_horario e chamar_envio_se_pendente';
  end if;

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: notificações do cronômetro passou' as resultado;
