-- =============================================================================
-- AstroClock · teste das notificações, parte 1: base + sede aberta e fechada
-- (seção 16 do regras-de-negocio.md; migração notificacoes_base)
-- =============================================================================
-- Rode DEPOIS das migrações notificacoes_base e notificacoes_cronometro (a lista
-- de minhas_notificacoes e a tarefa do pg_cron já são as da parte 2), no SQL
-- Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-notificacoes.sql).
-- Cria dados de teste (prefixo zz), confere pelos dois lados e desfaz tudo no
-- final: não suja o banco. Terminou com "OK: notificações passou" = passou.
-- Quase tudo roda sem os segredos das notificações no Vault: aí a chamada da
-- função de envio não faz nada. No fim, o teste grava no Vault um endereço errado
-- ('not a url') e confere que abrir e fechar a sede continuam funcionando. Os
-- segredos e os pedidos ao pg_net são desfeitos junto com o resto.
-- Os nomes têm o primeiro nome de verdade na frente ('Ana Zz'), para conferir o
-- texto do aviso ("Ana abriu a sede").
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'e0000000-0000-4000-8000-000000000001';
  c_ana   constant uuid := 'e0000000-0000-4000-8000-0000000000a1';
  c_beto  constant uuid := 'e0000000-0000-4000-8000-0000000000a2';
  c_caio  constant uuid := 'e0000000-0000-4000-8000-0000000000a3';
  c_davi  constant uuid := 'e0000000-0000-4000-8000-0000000000a4';
  c_eva   constant uuid := 'e0000000-0000-4000-8000-0000000000a5';
  c_fabi  constant uuid := 'e0000000-0000-4000-8000-0000000000a6';
  hoje    date := (now() at time zone 'America/Sao_Paulo')::date;
  todos   uuid[];
  v_ab    uuid;
  v_ontem uuid;
  v_dono  uuid;
  v_segredo uuid;
  v_ids   uuid[];
  n       int;
  ok      boolean;
  msg     text;
  v_lista text;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  todos := array[c_ana, c_beto, c_caio, c_davi, c_eva, c_fabi];

  -- Começa com a sede fechada e ninguém marcado (o real volta no fim).
  -- Fechamento sem fechada_por: não avisa ninguém.
  update public.aberturas_sede set fechada_em = now() where fechada_em is null;
  update public.presenca_sede set saida = now() where saida is null;

  insert into public.setores (id, nome) values (c_setor, 'zz Notificações');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'Ana Zz',  'zz.notif.ana@ejuvv.com',  'membro',        c_setor, true,  '2020-01-01'),
    (c_beto, 'Beto Zz', 'zz.notif.beto@ejuvv.com', 'membro',        c_setor, true,  '2020-01-01'),
    (c_caio, 'Caio Zz', 'zz.notif.caio@ejuvv.com', 'membro',        c_setor, true,  '2020-01-01'),
    (c_davi, 'Davi Zz', 'zz.notif.davi@ejuvv.com', 'membro',        c_setor, false, '2020-01-01'),
    (c_eva,  'Eva Zz',  'zz.notif.eva@ejuvv.com',  'diretor_setor', c_setor, true,  '2020-01-01'),
    (c_fabi, 'Fabi Zz', 'zz.notif.fabi@ejuvv.com', 'membro',        c_setor, true,  '2020-01-01');

  -- Todos com aparelho, menos o Caio. Fabi tem dois (celular e computador).
  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth) values
    (c_ana,  'https://zz/ana',    'p', 'a'),
    (c_beto, 'https://zz/beto',   'p', 'a'),
    (c_davi, 'https://zz/davi',   'p', 'a'),
    (c_eva,  'https://zz/eva',    'p', 'a'),
    (c_fabi, 'https://zz/fabi-1', 'p', 'a'),
    (c_fabi, 'https://zz/fabi-2', 'p', 'a');

  perform set_config('role', 'authenticated', true);

  ---------------------------------------------------------------------------
  -- 1. Ana abre a sede: avisa Beto, Fabi e Eva; não avisa Ana (quem abriu),
  --    Caio (sem aparelho) nem Davi (desativado). Abrir não dá erro sem os
  --    segredos no Vault.
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.ana@ejuvv.com"}', true);
  perform public.abrir_sede();

  perform set_config('role', 'postgres', true);
  select a.id into v_ab from public.aberturas_sede a where a.fechada_em is null;

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.tipo = 'sede_aberta';
  assert v_lista = 'Beto Zz, Eva Zz, Fabi Zz',
    format('"sede aberta" deveria ir para Beto, Eva e Fabi (foi para %s)', v_lista);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.tipo = 'sede_aberta'
     and f.titulo = 'Sede aberta' and f.corpo = 'Ana abriu a sede'
     and f.chave = 'sede_aberta:' || v_ab and f.enviada_em is null;
  assert n = 3, format('os 3 avisos deveriam ter título, texto e chave certos (%s certos)', n);

  select f.url into msg from public.fila_notificacoes f where f.membro_id = c_beto and f.tipo = 'sede_aberta';
  assert msg = '/membro/sede', format('o toque do membro deveria abrir /membro/sede (%s)', msg);
  select f.url into msg from public.fila_notificacoes f where f.membro_id = c_eva and f.tipo = 'sede_aberta';
  assert msg = '/rh/sede', format('o toque da diretora deveria abrir /rh/sede (%s)', msg);

  ---------------------------------------------------------------------------
  -- 2. Configurações: Beto desliga "sede fechada"; Eva desliga todas.
  --    Ana fecha: só Fabi recebe.
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.beto@ejuvv.com"}', true);
  select string_agg(x.tipo || '=' || x.ligada, ', ' order by x.tipo) into v_lista from public.minhas_notificacoes() x;
  -- (desde a parte 2, o membro vê também sede vazia e os avisos do cronômetro; desde a parte 3, meta, pódio e resposta)
  assert v_lista = 'cronometro_ligado=true, cronometro_limite=true, lembrete_meta=true, podio=true, requerimento_respondido=true, sede_aberta=true, sede_fechada=true, sede_vazia=true, todas=true',
    format('tudo deveria começar ligado (%s)', v_lista);
  perform public.ligar_notificacao('sede_fechada', false);
  select x.ligada into ok from public.minhas_notificacoes() x where x.tipo = 'sede_fechada';
  assert not ok, 'Beto deveria ver "sede fechada" desligado';

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.eva@ejuvv.com"}', true);
  perform public.ligar_notificacao('todas', false);
  perform public.ligar_notificacao('todas', false);   -- de novo não dá erro
  select string_agg(x.tipo || '=' || x.ligada, ', ' order by x.tipo) into v_lista from public.minhas_notificacoes() x;
  assert v_lista = 'sede_aberta=true, sede_fechada=true, sede_vazia=true, todas=false',
    format('Eva deveria ver só o geral desligado (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.ana@ejuvv.com"}', true);
  perform public.fechar_sede();

  perform set_config('role', 'postgres', true);
  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.tipo = 'sede_fechada';
  assert v_lista = 'Fabi Zz', format('"sede fechada" deveria ir só para a Fabi (foi para %s)', v_lista);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_fabi and f.tipo = 'sede_fechada'
     and f.titulo = 'Sede fechada' and f.corpo = 'Ana fechou a sede'
     and f.chave = 'sede_fechada:' || v_ab and f.url = '/membro/sede';
  assert n = 1, 'o aviso de sede fechada deveria ter título, texto, chave e link certos';

  -- Religar volta a valer.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.beto@ejuvv.com"}', true);
  perform public.ligar_notificacao('sede_fechada', true);
  select x.ligada into ok from public.minhas_notificacoes() x where x.tipo = 'sede_fechada';
  assert ok, 'Beto deveria ver "sede fechada" ligado de novo';

  -- Tipo que o membro não recebe (só o RH recebe novo requerimento): erro.
  begin
    perform public.ligar_notificacao('requerimento_novo', false);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%inválido%', format('tipo fora da lista deveria dar erro (%s)', msg);

  ---------------------------------------------------------------------------
  -- 3. Sede esquecida aberta ontem, fechada pela tarefa da meia-noite:
  --    nenhum aviso dessa abertura.
  ---------------------------------------------------------------------------
  perform set_config('role', 'postgres', true);
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_beto, ((hoje - 1) + time '19:00') at time zone 'America/Sao_Paulo')
    returning id into v_ontem;
  perform public.encerrar_presencas_de_ontem();
  select count(*) into n from public.aberturas_sede a where a.id = v_ontem and a.fechada_em is not null;
  assert n = 1, 'a abertura de ontem deveria ter fechado sozinha';
  select count(*) into n from public.fila_notificacoes f where f.chave like '%' || v_ontem::text;
  assert n = 0, format('a abertura esquecida não deveria gerar aviso (gerou %s)', n);

  ---------------------------------------------------------------------------
  -- 4. A chave não deixa o mesmo aviso entrar duas vezes
  ---------------------------------------------------------------------------
  ok := public.enfileirar_notificacao(c_fabi, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:repetida');
  assert ok, 'o primeiro aviso com a chave deveria entrar';
  ok := public.enfileirar_notificacao(c_fabi, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:repetida');
  assert not ok, 'o segundo aviso com a mesma chave não deveria entrar';
  select count(*) into n from public.fila_notificacoes f where f.membro_id = c_fabi and f.chave = 'zz:repetida';
  assert n = 1, format('deveria haver uma linha só com a chave (há %s)', n);

  -- Os outros motivos para não entrar também devolvem false.
  assert not public.enfileirar_notificacao(c_davi, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:davi'),
    'desativado não deveria entrar na fila';
  assert not public.enfileirar_notificacao(c_caio, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:caio'),
    'sem aparelho não deveria entrar na fila';
  assert not public.enfileirar_notificacao(c_eva, 'sede_aberta', 'zz', 'zz', '/rh/sede', 'zz:eva'),
    'com todas desligadas não deveria entrar na fila';

  ---------------------------------------------------------------------------
  -- 5. Aparelhos: o mesmo navegador usado por duas contas fica com a última;
  --    ninguém remove o aparelho de outra pessoa.
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.beto@ejuvv.com"}', true);
  perform public.registrar_aparelho('https://zz/1', 'p-beto', 'a-beto');
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.ana@ejuvv.com"}', true);
  perform public.registrar_aparelho('https://zz/1', 'p-ana', 'a-ana');

  perform set_config('role', 'postgres', true);
  select a.membro_id into v_dono from public.aparelhos_notificacao a where a.endpoint = 'https://zz/1';
  assert v_dono = c_ana, 'o aparelho deveria ser da Ana (a última a registrar)';
  select count(*) into n from public.aparelhos_notificacao a where a.endpoint = 'https://zz/1' and a.p256dh = 'p-ana' and a.auth = 'a-ana';
  assert n = 1, 'o aparelho deveria ficar com as chaves novas';

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.beto@ejuvv.com"}', true);
  perform public.remover_aparelho('https://zz/1');
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.aparelhos_notificacao a where a.endpoint = 'https://zz/1';
  assert n = 1, 'Beto não deveria remover o aparelho da Ana';

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.ana@ejuvv.com"}', true);
  perform public.remover_aparelho('https://zz/1');
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.aparelhos_notificacao a where a.endpoint = 'https://zz/1';
  assert n = 0, 'Ana deveria remover o próprio aparelho';

  -- No máximo 10 aparelhos por pessoa: o 11º apaga o usado há mais tempo.
  -- Ana já tem https://zz/ana; ele vira o mais antigo e ela ganha mais 9.
  perform set_config('role', 'postgres', true);
  update public.aparelhos_notificacao set usado_em = now() - interval '1 day' where endpoint = 'https://zz/ana';
  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth, usado_em)
    select c_ana, 'https://zz/ana-' || i, 'p', 'a', now() - make_interval(hours => i)
    from generate_series(1, 9) as i;

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.ana@ejuvv.com"}', true);
  perform public.registrar_aparelho('https://zz/ana-3', 'p', 'a');   -- já é dela: não apaga nada
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id = c_ana;
  assert n = 10, format('registrar de novo um aparelho dela não deveria mudar a conta (%s)', n);

  perform set_config('role', 'authenticated', true);
  perform public.registrar_aparelho('https://zz/ana-novo', 'p', 'a');
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id = c_ana;
  assert n = 10, format('Ana deveria ficar com no máximo 10 aparelhos (tem %s)', n);
  select string_agg(a.endpoint, ', ') into v_lista from public.aparelhos_notificacao a
   where a.membro_id = c_ana and a.endpoint in ('https://zz/ana', 'https://zz/ana-novo');
  assert v_lista = 'https://zz/ana-novo',
    format('o aparelho usado há mais tempo deveria sair e o novo ficar (ficaram %s)', v_lista);

  ---------------------------------------------------------------------------
  -- 6. O site não lê as tabelas direto nem pega a fila de envio
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  begin perform 1 from public.aparelhos_notificacao;   raise exception 'FALHOU: o site leu aparelhos_notificacao';   exception when insufficient_privilege then null; end;
  begin perform 1 from public.notificacoes_desligadas; raise exception 'FALHOU: o site leu notificacoes_desligadas'; exception when insufficient_privilege then null; end;
  begin perform 1 from public.fila_notificacoes;       raise exception 'FALHOU: o site leu fila_notificacoes';       exception when insufficient_privilege then null; end;
  begin perform * from public.pegar_para_envio();      raise exception 'FALHOU: o site pegou a fila de envio';       exception when insufficient_privilege then null; end;
  begin perform public.marcar_enviadas(array[]::uuid[]); raise exception 'FALHOU: o site marcou avisos como enviados'; exception when insufficient_privilege then null; end;
  begin perform public.apagar_aparelho_vencido('https://zz/ana'); raise exception 'FALHOU: o site apagou aparelho vencido'; exception when insufficient_privilege then null; end;
  begin perform public.enfileirar_notificacao(c_ana, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:site'); raise exception 'FALHOU: o site pôs aviso na fila'; exception when insufficient_privilege then null; end;
  begin perform public.chamar_envio();                 raise exception 'FALHOU: o site chamou o envio';              exception when insufficient_privilege then null; end;

  ---------------------------------------------------------------------------
  -- 7. Envio (o que a função do servidor faz): uma linha por aparelho; a
  --    mesma linha não é pega duas vezes; marcar como enviada
  ---------------------------------------------------------------------------
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
  perform public.chamar_envio_se_pendente();   -- sem segredos: não faz nada, sem erro

  -- Na fila dos zz: Beto 1 + Eva 1 + Fabi 3 (sede aberta, sede fechada, repetida).
  -- Fabi tem 2 aparelhos: 1 + 1 + 3×2 = 8 linhas.
  select count(*), array_agg(distinct p.fila_id) into n, v_ids
    from public.pegar_para_envio(1000) p
    join public.fila_notificacoes f on f.id = p.fila_id
   where f.membro_id = any (todos);
  assert n = 8, format('deveria pegar uma linha por aparelho, 8 no total (pegou %s)', n);
  assert cardinality(v_ids) = 5, format('deveria pegar 5 avisos (pegou %s)', cardinality(v_ids));

  select count(*) into n from public.fila_notificacoes f
   where f.id = any (v_ids) and f.pegada_em is not null and f.tentativas = 1;
  assert n = 5, 'os avisos pegos deveriam ficar marcados (pegada_em e 1 tentativa)';

  select count(*) into n from public.pegar_para_envio(1000);
  assert n = 0, format('chamar de novo logo em seguida não deveria pegar nada (pegou %s)', n);

  -- Aviso pego há 5 minutos ainda não volta; há 11 minutos, volta (janela de 10).
  update public.fila_notificacoes set pegada_em = now() - interval '5 minutes' where id = any (v_ids);
  select count(*) into n from public.pegar_para_envio(1000);
  assert n = 0, format('aviso pego há 5 minutos não deveria ser pego de novo (pegou %s)', n);
  update public.fila_notificacoes set pegada_em = now() - interval '11 minutes' where id = any (v_ids);
  select count(distinct p.fila_id) into n from public.pegar_para_envio(1000) p where p.fila_id = any (v_ids);
  assert n = 5, format('aviso pego há 11 minutos e não enviado deveria voltar (voltaram %s)', n);

  perform public.marcar_enviadas(v_ids);
  select count(*) into n from public.fila_notificacoes f where f.id = any (v_ids) and f.enviada_em is not null;
  assert n = 5, 'marcar_enviadas deveria gravar enviada_em';

  -- Aviso de quem não tem mais aparelho: pegar_para_envio marca como enviado
  -- (não fica gastando tentativas) e não devolve linha.
  ok := public.enfileirar_notificacao(c_beto, 'sede_aberta', 'zz', 'zz', '/membro/sede', 'zz:sem-aparelho');
  assert ok, 'o aviso do Beto deveria entrar na fila';
  delete from public.aparelhos_notificacao where membro_id = c_beto;
  select count(*) into n from public.pegar_para_envio(1000) p
    join public.fila_notificacoes f on f.id = p.fila_id
   where f.membro_id = c_beto;
  assert n = 0, format('quem não tem aparelho não deveria ter linha para enviar (%s)', n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_beto and f.chave = 'zz:sem-aparelho' and f.enviada_em is not null;
  assert n = 1, 'o aviso de quem não tem mais aparelho deveria ficar marcado como enviado';

  -- Aparelho recusado pelo serviço de entrega (vencido) é apagado.
  perform public.apagar_aparelho_vencido('https://zz/fabi-2');
  select count(*) into n from public.aparelhos_notificacao a where a.membro_id = c_fabi;
  assert n = 1, 'o aparelho vencido deveria ser apagado';

  ---------------------------------------------------------------------------
  -- 8. Segredos no Vault com endereço errado: abrir e fechar a sede continuam
  --    funcionando e os avisos ficam na fila (a tarefa do pg_cron tenta de novo)
  ---------------------------------------------------------------------------
  select s.id into v_segredo from vault.secrets s where s.name = 'notificacoes_url';
  if v_segredo is null then
    perform vault.create_secret('not a url', 'notificacoes_url');
  else
    perform vault.update_secret(v_segredo, 'not a url');
  end if;
  if not exists (select 1 from vault.secrets s where s.name = 'notificacoes_segredo') then
    perform vault.create_secret('zz-segredo', 'notificacoes_segredo');
  end if;

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.notif.beto@ejuvv.com"}', true);
  perform public.abrir_sede();
  perform set_config('role', 'postgres', true);
  select a.id into v_ab from public.aberturas_sede a where a.fechada_em is null;
  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.chave = 'sede_aberta:' || v_ab;
  assert v_lista = 'Ana Zz, Fabi Zz',
    format('com o endereço errado, "sede aberta" deveria ficar na fila para Ana e Fabi (%s)', v_lista);

  perform set_config('role', 'authenticated', true);
  perform public.fechar_sede();
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.chave = 'sede_fechada:' || v_ab;
  assert n = 2, format('com o endereço errado, "sede fechada" deveria ficar na fila (%s)', n);
  perform public.chamar_envio_se_pendente();   -- também não dá erro

  -- A tarefa do pg_cron está agendada (num banco sem pg_cron, pula). Desde a
  -- parte 2 ela roda antes os avisos com horário.
  if to_regclass('cron.job') is not null then
    select count(*) into n from cron.job
     where jobname = 'enviar-notificacoes' and schedule = '*/5 * * * *'
       and command = 'select public.avisos_com_horario(); select public.chamar_envio_se_pendente();';
    assert n = 1, 'a tarefa enviar-notificacoes deveria estar agendada no pg_cron';
  end if;

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: notificações passou' as resultado;
