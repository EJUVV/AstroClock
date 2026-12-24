-- =============================================================================
-- AstroClock · teste dos selos de horas (seção 12 do regras-de-negocio.md;
-- migração selos_de_horas)
-- =============================================================================
-- Rode DEPOIS da migração selos_de_horas, no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-selos.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: selos passou" = passou.
--
-- Cenário: Ana com 49h59 (ainda sem selo), Beto com 50h, Caio com 100h mais
-- registros que não contam (cancelado, em revisão, cronômetro ligado), Dani com
-- 400h, Eva desativada, Fabi do RH e uma conta sem cadastro. Os registros ficam em anos
-- diferentes para provar que as horas não zeram na virada do ano.
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'c0000000-0000-4000-8000-000000000011';
  c_ana   constant uuid := 'c0000000-0000-4000-8000-0000000000b1';
  c_beto  constant uuid := 'c0000000-0000-4000-8000-0000000000b2';
  c_caio  constant uuid := 'c0000000-0000-4000-8000-0000000000b3';
  c_dani  constant uuid := 'c0000000-0000-4000-8000-0000000000b4';
  c_eva   constant uuid := 'c0000000-0000-4000-8000-0000000000b5';
  c_fabi  constant uuid := 'c0000000-0000-4000-8000-0000000000b6';
  n       int;
  l       record;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  insert into public.setores (id, nome) values (c_setor, 'zz Selos');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'zz Ana',  'zz.selo.ana@ejuvv.com',  'membro', c_setor, true,  '2020-01-01'),
    (c_beto, 'zz Beto', 'zz.selo.beto@ejuvv.com', 'membro', c_setor, true,  '2020-01-01'),
    (c_caio, 'zz Caio', 'zz.selo.caio@ejuvv.com', 'membro', c_setor, true,  '2020-01-01'),
    (c_dani, 'zz Dani', 'zz.selo.dani@ejuvv.com', 'membro', c_setor, true,  '2020-01-01'),
    (c_eva,  'zz Eva',  'zz.selo.eva@ejuvv.com',  'membro', c_setor, false, '2020-01-01'),
    (c_fabi, 'zz Fabi', 'zz.selo.fabi@ejuvv.com', 'rh',     c_setor, true,  '2020-01-01');

  -- Registros em 2021, 2022 e 2023 (longe de qualquer dado real), um por dia.
  -- Ana: 20h (2021) + 29h59 (2022) = 49h59.
  insert into public.registros (descricao, membro_id, inicio, fim, local) values
    ('teste', c_ana, timestamptz '2021-03-01 09:00-03', timestamptz '2021-03-01 19:00-03', 'sede'),
    ('teste', c_ana, timestamptz '2021-03-02 09:00-03', timestamptz '2021-03-02 19:00-03', 'sede'),
    ('teste', c_ana, timestamptz '2022-03-01 09:00-03', timestamptz '2022-03-01 19:00-03', 'online'),
    ('teste', c_ana, timestamptz '2022-03-02 09:00-03', timestamptz '2022-03-02 19:00-03', 'online'),
    ('teste', c_ana, timestamptz '2022-03-03 09:00-03', timestamptz '2022-03-03 18:59-03', 'online');
  -- Beto: 50h exatas (5 x 10h) em 2 anos.
  insert into public.registros (descricao, membro_id, inicio, fim, local) values
    ('teste', c_beto, timestamptz '2021-04-01 09:00-03', timestamptz '2021-04-01 19:00-03', 'sede'),
    ('teste', c_beto, timestamptz '2021-04-02 09:00-03', timestamptz '2021-04-02 19:00-03', 'sede'),
    ('teste', c_beto, timestamptz '2021-04-03 09:00-03', timestamptz '2021-04-03 19:00-03', 'sede'),
    ('teste', c_beto, timestamptz '2022-04-01 09:00-03', timestamptz '2022-04-01 19:00-03', 'online'),
    ('teste', c_beto, timestamptz '2022-04-02 09:00-03', timestamptz '2022-04-02 19:00-03', 'online');
  -- Caio: 100h boas (10 x 10h) + registros que NÃO contam.
  insert into public.registros (descricao, membro_id, inicio, fim, local)
    select 'teste', c_caio, timestamptz '2021-05-01 09:00-03' + (i || ' days')::interval,
                   timestamptz '2021-05-01 19:00-03' + (i || ' days')::interval, 'sede'
    from generate_series(0, 9) as i;
  insert into public.registros (descricao, membro_id, inicio, fim, local, cancelado) values
    ('teste', c_caio, timestamptz '2023-01-01 09:00-03', timestamptz '2023-01-01 19:00-03', 'sede', true);
  insert into public.registros (descricao, membro_id, inicio, fim, local, precisa_revisao) values
    ('teste', c_caio, timestamptz '2023-01-02 09:00-03', timestamptz '2023-01-02 19:00-03', 'sede', true);
  -- Dani: 400h (40 x 10h).
  insert into public.registros (descricao, membro_id, inicio, fim, local)
    select 'teste', c_dani, timestamptz '2021-06-01 09:00-03' + (i || ' days')::interval,
                   timestamptz '2021-06-01 19:00-03' + (i || ' days')::interval, 'online'
    from generate_series(0, 39) as i;
  -- Beto também tem um cronômetro ligado (sem fim): não conta.
  insert into public.registros (descricao, membro_id, inicio, fim, local, origem)
    values ('teste', c_beto, now() - interval '3 hours', null, 'sede', 'cronometro');
  -- Eva (desativada): muitas horas, mas não pode aparecer.
  insert into public.registros (descricao, membro_id, inicio, fim, local) values
    ('teste', c_eva, timestamptz '2021-07-01 09:00-03', timestamptz '2021-07-01 19:00-03', 'sede');

  ---------------------------------------------------------------------------
  -- 1. Ana (membro): vê o selo de todos, mas só as próprias horas
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.selo.ana@ejuvv.com"}', true);

  select * into l from public.selos_dos_membros() s where s.membro_id = c_ana;
  assert l.horas_total = 49.98 and l.selo = 0,
    format('Ana vendo a si mesma: esperava 49.98h e sem selo, veio %sh e selo %s', l.horas_total, l.selo);
  select * into l from public.selos_dos_membros() s where s.membro_id = c_dani;
  assert l.selo = 400 and l.horas_total is null,
    format('Ana vendo a Dani: esperava selo 400 sem as horas, veio %sh e selo %s', l.horas_total, l.selo);
  select count(*) into n from public.selos_dos_membros() s where s.horas_total is not null;
  assert n = 1, format('membro só pode receber as próprias horas (recebeu de %s pessoas)', n);

  ---------------------------------------------------------------------------
  -- 2. Fabi (RH): cada um com as horas e o selo certos
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.selo.fabi@ejuvv.com"}', true);

  select * into l from public.selos_dos_membros() s where s.membro_id = c_ana;
  assert l.horas_total = 49.98 and l.selo = 0,
    format('Ana: esperava 49.98h e sem selo, veio %sh e selo %s', l.horas_total, l.selo);

  select * into l from public.selos_dos_membros() s where s.membro_id = c_beto;
  assert l.horas_total = 50 and l.selo = 50,
    format('Beto: cronômetro ligado não conta; esperava 50h e selo 50, veio %sh e selo %s', l.horas_total, l.selo);

  select * into l from public.selos_dos_membros() s where s.membro_id = c_caio;
  assert l.horas_total = 100 and l.selo = 100,
    format('Caio: cancelado e em revisão não contam; esperava 100h e selo 100, veio %sh e selo %s', l.horas_total, l.selo);

  select * into l from public.selos_dos_membros() s where s.membro_id = c_dani;
  assert l.horas_total = 400 and l.selo = 400,
    format('Dani: esperava 400h e selo 400, veio %sh e selo %s', l.horas_total, l.selo);

  select count(*) into n from public.selos_dos_membros() s where s.membro_id = c_eva;
  assert n = 0, 'Eva (desativada) não deveria aparecer';

  ---------------------------------------------------------------------------
  -- 3. Conta sem cadastro: não vê nada
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.selo.ninguem@ejuvv.com"}', true);
  select count(*) into n from public.selos_dos_membros();
  assert n = 0, format('conta sem cadastro: não deveria ver ninguém (viu %s)', n);

  perform set_config('request.jwt.claims', '', true);

  -- Chegou aqui = passou. Este erro é de propósito: desfaz tudo o que o teste fez.
  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: selos passou' as resultado;
