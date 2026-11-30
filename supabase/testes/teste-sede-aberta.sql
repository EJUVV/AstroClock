-- =============================================================================
-- AstroClock · teste da sede aberta ou fechada (seção 13 do regras-de-negocio.md;
-- migração sede_aberta)
-- =============================================================================
-- Rode DEPOIS da migração sede_aberta, no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-sede-aberta.sql).
-- Cria dados de teste (prefixo zz), confere pelos dois lados e desfaz tudo no
-- final: não suja o banco. Terminou com "OK: sede aberta passou" = passou.
-- Se a sede real estiver aberta, o teste a fecha dentro do bloco (desfeito no fim).
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'd0000000-0000-4000-8000-000000000001';
  c_ana   constant uuid := 'd0000000-0000-4000-8000-0000000000a1';
  c_beto  constant uuid := 'd0000000-0000-4000-8000-0000000000a2';
  c_caio  constant uuid := 'd0000000-0000-4000-8000-0000000000a3';
  c_davi  constant uuid := 'd0000000-0000-4000-8000-0000000000a4';
  hoje    date := (now() at time zone 'America/Sao_Paulo')::date;
  n       int;
  era     boolean;
  msg     text;
  s       record;
  v_fim   timestamptz;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  -- Começa com a sede fechada e ninguém marcado (o real volta no fim).
  update public.aberturas_sede set fechada_em = now() where fechada_em is null;
  update public.presenca_sede set saida = now() where saida is null;

  insert into public.setores (id, nome) values (c_setor, 'zz Sede');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'zz Ana',  'zz.sede.ana@ejuvv.com',  'membro', c_setor, true, '2020-01-01'),
    (c_beto, 'zz Beto', 'zz.sede.beto@ejuvv.com', 'membro', c_setor, true, '2020-01-01'),
    (c_caio, 'zz Caio', 'zz.sede.caio@ejuvv.com', 'membro', c_setor, true, '2020-01-01'),
    (c_davi, 'zz Davi', 'zz.sede.davi@ejuvv.com', 'membro', c_setor, false, '2020-01-01');

  -- Davi (desativado) com presença aberta de hoje: não conta para "a última pessoa".
  insert into public.presenca_sede (membro_id, entrada) values (c_davi, now());

  perform set_config('role', 'authenticated', true);

  ---------------------------------------------------------------------------
  -- 1. Sede fechada: ninguém marca presença
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.beto@ejuvv.com"}', true);
  select * into s from public.situacao_da_sede();
  assert not s.aberta, 'a sede deveria começar fechada';
  begin
    perform public.marcar_na_sede();
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%está fechada%', format('marcar com a sede fechada deveria dar erro (%s)', msg);

  ---------------------------------------------------------------------------
  -- 2. Ana abre: fica presente; abrir de novo dá erro com quem abriu
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.ana@ejuvv.com"}', true);
  perform public.abrir_sede();
  select * into s from public.situacao_da_sede();
  assert s.aberta and s.aberta_por_nome = 'zz Ana' and s.aberta_em is not null,
    format('a sede deveria estar aberta pela Ana (%s)', to_jsonb(s));
  assert public.estou_na_sede(), 'quem abre a sede deveria ficar presente';

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.beto@ejuvv.com"}', true);
  begin
    perform public.abrir_sede();
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%já está aberta%zz Ana%', format('abrir a sede aberta deveria dizer quem abriu (%s)', msg);

  -- Ninguém lê a tabela direto.
  begin
    select count(*) into n from public.aberturas_sede;
  exception when insufficient_privilege then
    n := 0;
  end;
  assert n = 0, format('a tabela aberturas_sede não deveria ser lida direto (leu %s)', n);

  ---------------------------------------------------------------------------
  -- 3. Beto entra; Ana sai (não era a última); Beto sai (era a última)
  ---------------------------------------------------------------------------
  perform public.marcar_na_sede();

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.ana@ejuvv.com"}', true);
  era := public.desmarcar_na_sede();
  assert not era, 'Ana não era a última a sair';

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.beto@ejuvv.com"}', true);
  era := public.desmarcar_na_sede();
  assert era, 'Beto era o último a sair';

  -- Ninguém trancou: a sede continua aberta e vazia.
  select * into s from public.situacao_da_sede();
  assert s.aberta, 'sair sem trancar deveria deixar a sede aberta';
  select count(*) into n from public.quem_esta_na_sede() q where q.nome like 'zz %';
  assert n = 0, 'a sede aberta deveria estar vazia';

  ---------------------------------------------------------------------------
  -- 4. Beto volta; Caio (sem estar marcado) fecha: Beto sai junto
  ---------------------------------------------------------------------------
  perform public.marcar_na_sede();
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.caio@ejuvv.com"}', true);
  perform public.fechar_sede();
  select * into s from public.situacao_da_sede();
  assert not s.aberta and s.fechada_por_nome = 'zz Caio' and s.fechada_em is not null and s.aberta_por_nome = 'zz Ana',
    format('a sede deveria estar fechada pelo Caio (%s)', to_jsonb(s));
  select count(*) into n from public.quem_esta_na_sede() q where q.nome like 'zz %';
  assert n = 0, 'fechar a sede deveria tirar todos da presença';
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.beto@ejuvv.com"}', true);
  assert not public.estou_na_sede(), 'Beto deveria ter saído quando a sede fechou';

  begin
    perform public.fechar_sede();
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%já está fechada%', format('fechar a sede fechada deveria dar erro (%s)', msg);

  ---------------------------------------------------------------------------
  -- 5. Sede esquecida aberta ontem: não conta hoje; a tarefa fecha à meia-noite;
  --    abrir hoje funciona
  ---------------------------------------------------------------------------
  perform set_config('role', 'postgres', true);
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_ana, ((hoje - 1) + time '19:00') at time zone 'America/Sao_Paulo');

  perform set_config('role', 'authenticated', true);
  select * into s from public.situacao_da_sede();
  assert not s.aberta, 'a sede aberta ontem não deveria contar como aberta hoje';

  perform set_config('role', 'postgres', true);
  n := public.encerrar_presencas_de_ontem();
  select a.fechada_em into v_fim from public.aberturas_sede a
   where a.aberta_por = c_ana and a.aberta_em < public.inicio_de_hoje();
  assert v_fim = (hoje::timestamp at time zone 'America/Sao_Paulo'),
    format('a sede de ontem deveria fechar à meia-noite de Brasília (%s)', v_fim);

  -- De novo esquecida ontem, e alguém abre hoje: a de ontem fecha antes.
  insert into public.aberturas_sede (aberta_por, aberta_em)
    values (c_beto, ((hoje - 1) + time '20:00') at time zone 'America/Sao_Paulo');
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.caio@ejuvv.com"}', true);
  perform public.abrir_sede();
  select * into s from public.situacao_da_sede();
  assert s.aberta and s.aberta_por_nome = 'zz Caio', format('Caio deveria abrir hoje (%s)', to_jsonb(s));

  ---------------------------------------------------------------------------
  -- 6. Conta sem cadastro: não vê nem abre
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sede.ninguem@ejuvv.com"}', true);
  select count(*) into n from public.situacao_da_sede();
  assert n = 0, 'conta sem cadastro não deveria ver a situação da sede';
  begin
    perform public.abrir_sede();
    msg := null;
  exception when others then
    msg := sqlerrm;
  end;
  assert msg is not null, 'conta sem cadastro não deveria abrir a sede';

  perform set_config('request.jwt.claims', '', true);

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: sede aberta passou' as resultado;
