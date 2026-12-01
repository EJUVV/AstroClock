-- =============================================================================
-- AstroClock · teste das notificações, parte 2: sede vazia (aviso 3), limpeza
-- dos avisos de 30 dias e aparelhos de quem é desativado
-- (seções 15 e 16 do regras-de-negocio.md; migração notificacoes_sede_vazia)
-- =============================================================================
-- Rode DEPOIS das migrações notificacoes_cronometro e notificacoes_sede_vazia, no
-- SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-notificacoes-sede-vazia.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: notificações da sede vazia passou" = passou.
-- Roda sem os segredos das notificações no Vault: aí chamar a função que envia
-- não faz nada.
-- Precisa de 5h do dia em Brasília (as aberturas do teste são de hoje, até 5h
-- atrás): rode depois das 05:00.
-- A sede real é fechada e as presenças reais de ontem e de hoje saem só durante
-- o teste (tudo desfeito no fim).
-- Pessoas: Ana (membro, com aparelho), Beto (membro, com aparelho), Caio (rh,
-- com aparelho) e Davi (membro, desativado).
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'f1000000-0000-4000-8000-000000000001';
  c_ana   constant uuid := 'f1000000-0000-4000-8000-0000000000a1';
  c_beto  constant uuid := 'f1000000-0000-4000-8000-0000000000a2';
  c_caio  constant uuid := 'f1000000-0000-4000-8000-0000000000a3';
  c_davi  constant uuid := 'f1000000-0000-4000-8000-0000000000a4';
  hoje    date := (now() at time zone 'America/Sao_Paulo')::date;
  v_ab    uuid;
  v_ontem uuid;
  v_pres  uuid;
  v_beto  uuid;
  v_velho uuid;
  v_novo  uuid;
  n       int;
  msg     text;
  f       record;
begin
  assert now() - interval '5 hours' >= public.inicio_de_hoje(),
    'este teste precisa de 5h do dia em Brasília: rode depois das 05:00';

  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  -- Começa com a sede fechada e sem presenças de ontem e de hoje (o real volta no fim).
  update public.aberturas_sede set fechada_em = now() where fechada_em is null;
  delete from public.presenca_sede where entrada >= public.inicio_de_hoje() - interval '1 day';

  insert into public.setores (id, nome) values (c_setor, 'zz Sede vazia');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'Ana Zz',  'zz.vazia.ana@ejuvv.com',  'membro', c_setor, true,  '2020-01-01'),
    (c_beto, 'Beto Zz', 'zz.vazia.beto@ejuvv.com', 'membro', c_setor, true,  '2020-01-01'),
    (c_caio, 'Caio Zz', 'zz.vazia.caio@ejuvv.com', 'rh',     c_setor, true,  '2020-01-01'),
    (c_davi, 'Davi Zz', 'zz.vazia.davi@ejuvv.com', 'membro', c_setor, false, '2020-01-01');

  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth) values
    (c_ana,  'https://zz/vazia-ana-1', 'p', 'a'),
    (c_ana,  'https://zz/vazia-ana-2', 'p', 'a'),
    (c_beto, 'https://zz/vazia-beto',  'p', 'a'),
    (c_caio, 'https://zz/vazia-caio',  'p', 'a');

  ---------------------------------------------------------------------------
  -- 1. Ana abriu há 3h e saiu há 2h10: aviso "há 2h" para ela, uma vez só
  ---------------------------------------------------------------------------
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_ana, now() - interval '3 hours') returning id into v_ab;
  insert into public.presenca_sede (membro_id, entrada, saida)
    values (c_ana, now() - interval '3 hours', now() - interval '2 hours 10 minutes')
    returning id into v_pres;

  perform public.avisos_com_horario();

  select count(*) into n from public.fila_notificacoes x
   where x.membro_id = c_ana and x.tipo = 'sede_vazia'
     and x.titulo = 'Sede vazia'
     and x.corpo = 'A sede está aberta e ninguém marcou presença há 2h'
     and x.url = '/membro/sede'
     and x.chave = 'sede_vazia:' || v_ab || ':'
                   || extract(epoch from now() - interval '2 hours 10 minutes')::bigint || ':2';
  assert n = 1, format('a sede vazia há 2h10 deveria pôr "Sede vazia" / "...há 2h" na fila da Ana (%s)', n);
  select count(*) into n from public.fila_notificacoes x
   where x.tipo = 'sede_vazia' and x.chave like 'sede_vazia:' || v_ab || ':%' and x.membro_id <> c_ana;
  assert n = 0, format('o aviso de sede vazia deveria ir só para quem abriu (%s a mais)', n);

  perform public.avisos_com_horario();   -- a tarefa roda de novo 5 minutos depois
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 1, format('rodar de novo não deveria repetir o aviso (%s na fila)', n);

  ---------------------------------------------------------------------------
  -- 2. Vazia há 4h10: novo aviso "há 4h" (N = 4 na chave)
  ---------------------------------------------------------------------------
  update public.aberturas_sede set aberta_em = now() - interval '5 hours' where id = v_ab;
  update public.presenca_sede
     set entrada = now() - interval '5 hours', saida = now() - interval '4 hours 10 minutes'
   where id = v_pres;

  perform public.avisos_com_horario();

  select count(*) into n from public.fila_notificacoes x
   where x.membro_id = c_ana and x.tipo = 'sede_vazia'
     and x.corpo = 'A sede está aberta e ninguém marcou presença há 4h'
     and x.chave = 'sede_vazia:' || v_ab || ':'
                   || extract(epoch from now() - interval '4 hours 10 minutes')::bigint || ':4';
  assert n = 1, format('a sede vazia há 4h10 deveria gerar o aviso "...há 4h" com N = 4 (%s)', n);
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 2, format('deveria haver 2 avisos de sede vazia para a Ana (%s)', n);

  ---------------------------------------------------------------------------
  -- 3. Beto entra e sai há 30 minutos: a contagem recomeça, nada sai; passadas
  --    2h dessa saída, sai um aviso com chave nova (outro vazia_desde)
  ---------------------------------------------------------------------------
  insert into public.presenca_sede (membro_id, entrada, saida)
    values (c_beto, now() - interval '1 hour', now() - interval '30 minutes')
    returning id into v_beto;

  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 2, format('a sede vazia há só 30 minutos não deveria avisar (%s na fila)', n);

  update public.presenca_sede
     set entrada = now() - interval '2 hours 30 minutes', saida = now() - interval '2 hours 5 minutes'
   where id = v_beto;

  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x
   where x.membro_id = c_ana and x.tipo = 'sede_vazia'
     and x.corpo = 'A sede está aberta e ninguém marcou presença há 2h'
     and x.chave = 'sede_vazia:' || v_ab || ':'
                   || extract(epoch from now() - interval '2 hours 5 minutes')::bigint || ':2';
  assert n = 1, format('2h depois da saída do Beto deveria sair um aviso com chave nova (%s)', n);
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 3, format('deveria haver 3 avisos de sede vazia para a Ana (%s)', n);

  ---------------------------------------------------------------------------
  -- 4. Alguém presente: nada. Quem está desativado e ficou marcado não conta
  --    (ninguém vê na lista de quem está na sede).
  ---------------------------------------------------------------------------
  delete from public.fila_notificacoes where membro_id = c_ana and tipo = 'sede_vazia';

  insert into public.presenca_sede (membro_id, entrada)
    values (c_caio, now() - interval '10 minutes') returning id into v_pres;
  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 0, format('com alguém na sede, nada deveria sair (%s)', n);
  delete from public.presenca_sede where id = v_pres;

  insert into public.presenca_sede (membro_id, entrada)
    values (c_davi, now() - interval '10 minutes') returning id into v_pres;
  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 1, format('quem está desativado e ficou marcado não deveria segurar o aviso (%s)', n);
  delete from public.presenca_sede where id = v_pres;

  ---------------------------------------------------------------------------
  -- 5. Ana desativada: nenhum aviso, e os aparelhos dela somem. Os dos outros
  --    ficam; mexer em outra coluna não apaga nada.
  ---------------------------------------------------------------------------
  delete from public.fila_notificacoes where membro_id = c_ana and tipo = 'sede_vazia';

  update public.membros set nome = 'Beto Zz Novo' where id = c_beto;
  update public.membros set ativo = true where id = c_beto;
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id = c_beto;
  assert n = 1, format('mexer em quem continua ativo não deveria apagar o aparelho (%s)', n);

  update public.membros set ativo = false where id = c_ana;
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id = c_ana;
  assert n = 0, format('desativar a Ana deveria apagar os aparelhos dela (%s sobraram)', n);
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id in (c_beto, c_caio);
  assert n = 2, format('os aparelhos dos outros deveriam ficar (%s)', n);

  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 0, format('quem abriu e foi desativado não deveria receber o aviso (%s)', n);

  ---------------------------------------------------------------------------
  -- 6. Sede fechada: nada
  ---------------------------------------------------------------------------
  update public.membros set ativo = true where id = c_ana;
  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth)
    values (c_ana, 'https://zz/vazia-ana-1', 'p', 'a');
  update public.aberturas_sede set fechada_em = now(), fechada_por = c_beto where id = v_ab;

  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 0, format('com a sede fechada, nada deveria sair (%s)', n);

  ---------------------------------------------------------------------------
  -- 7. Abertura de ontem esquecida (fecha sozinha na meia-noite): nada
  ---------------------------------------------------------------------------
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_ana, ((hoje - 1) + time '10:00') at time zone 'America/Sao_Paulo')
    returning id into v_ontem;

  perform public.avisos_com_horario();
  select count(*) into n from public.fila_notificacoes x where x.membro_id = c_ana and x.tipo = 'sede_vazia';
  assert n = 0, format('a abertura esquecida de ontem não deveria avisar (%s)', n);

  update public.aberturas_sede set fechada_em = public.inicio_de_hoje() where id = v_ontem;

  ---------------------------------------------------------------------------
  -- 8. Caio (rh) abriu há 2h20 e ninguém marcou presença depois: vazia desde a
  --    abertura; o link é o da sede do RH
  ---------------------------------------------------------------------------
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_caio, now() - interval '2 hours 20 minutes') returning id into v_ab;

  perform public.avisos_com_horario();
  select x.* into f from public.fila_notificacoes x where x.membro_id = c_caio and x.tipo = 'sede_vazia';
  assert f.chave = 'sede_vazia:' || v_ab || ':' || extract(epoch from now() - interval '2 hours 20 minutes')::bigint || ':2'
     and f.url = '/rh/sede'
     and f.corpo = 'A sede está aberta e ninguém marcou presença há 2h',
    format('sem presença depois da abertura, a sede está vazia desde a abertura; link /rh/sede (%s)', to_jsonb(f));

  ---------------------------------------------------------------------------
  -- 9. Limpeza: aviso criado há 31 dias sai, o de 29 dias fica
  ---------------------------------------------------------------------------
  insert into public.fila_notificacoes (membro_id, tipo, titulo, corpo, url, chave, criada_em, enviada_em)
    values (c_beto, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:31', now() - interval '31 days', now() - interval '31 days')
    returning id into v_velho;
  insert into public.fila_notificacoes (membro_id, tipo, titulo, corpo, url, chave, criada_em)
    values (c_beto, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:29', now() - interval '29 days')
    returning id into v_novo;

  n := public.limpar_avisos_antigos();
  assert n >= 1, format('limpar_avisos_antigos deveria apagar pelo menos o aviso de 31 dias (%s)', n);
  assert not exists (select 1 from public.fila_notificacoes x where x.id = v_velho),
    'o aviso criado há 31 dias deveria ter sido apagado';
  assert exists (select 1 from public.fila_notificacoes x where x.id = v_novo),
    'o aviso criado há 29 dias (nem enviado) deveria ficar';

  ---------------------------------------------------------------------------
  -- 10. O site não chama a limpeza
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.vazia.beto@ejuvv.com"}', true);
  begin
    perform public.limpar_avisos_antigos();
    msg := null;
  exception when insufficient_privilege then
    msg := 'barrado';
  end;
  assert msg = 'barrado', 'o site não deveria chamar limpar_avisos_antigos';
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);

  ---------------------------------------------------------------------------
  -- 11. As tarefas do pg_cron (num banco sem pg_cron, pula)
  ---------------------------------------------------------------------------
  if to_regclass('cron.job') is not null then
    select count(*) into n from cron.job
     where jobname = 'enviar-notificacoes' and schedule = '*/5 * * * *'
       and command = 'select public.avisos_com_horario(); select public.chamar_envio_se_pendente();';
    assert n = 1, 'a tarefa enviar-notificacoes deveria rodar avisos_com_horario e chamar_envio_se_pendente a cada 5 minutos';
    select count(*) into n from cron.job
     where jobname = 'limpar-notificacoes' and schedule = '0 6 * * *'
       and command = 'select public.limpar_avisos_antigos()';
    assert n = 1, 'a tarefa limpar-notificacoes deveria rodar limpar_avisos_antigos às 06:00 UTC (03:00 em Brasília)';
  end if;

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: notificações da sede vazia passou' as resultado;
