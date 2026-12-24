-- =============================================================================
-- AstroClock · teste das horas de cada membro ao abrir um setor no ranking
-- (seção 12 do regras-de-negocio.md; migração horas_dos_membros_do_setor)
-- =============================================================================
-- Rode DEPOIS da migração horas_dos_membros_do_setor, no SQL Editor. Cria dados
-- de teste (prefixo zz) num mês antigo (março de 2021, com meta própria), confere
-- pelos dois lados (quem deve ver, vê; quem não deve, não vê) e desfaz tudo no
-- final: não suja o banco.
-- Terminou com "OK: horas dos membros do setor passou" = passou. Se falhar, a
-- mensagem diz o que quebrou (e também não fica nada no banco).
--
-- Cenário (março de 2021):
--   Setor A: Fabi 12h na sede (dispensada no mês todo), Ana 10h (4h na sede),
--            Caio 8h e Beto 8h (empatam, mas o Caio chegou primeiro: terminou
--            em 03/03, o Beto em 08/03), Duda 0h (um registro em revisão e um
--            cancelado, que não contam), um membro novo (entrou em 29/03: fora
--            do mês), um desativado com horas e um diretor do setor (sem meta).
--   Setor B: Eva 6h e um RH novo (entrou em 29/03).
--   Setor C (inativo): Gil 5h.
--   Ninguém do seed entra em março de 2021 (todos entraram depois).
-- =============================================================================

do $$
declare
  c_setor_a constant uuid := 'c1000000-0000-4000-8000-000000000001';
  c_setor_b constant uuid := 'c1000000-0000-4000-8000-000000000002';
  c_setor_c constant uuid := 'c1000000-0000-4000-8000-000000000003';
  c_ana     constant uuid := 'c1000000-0000-4000-8000-0000000000a1';
  c_beto    constant uuid := 'c1000000-0000-4000-8000-0000000000a2';
  c_caio    constant uuid := 'c1000000-0000-4000-8000-0000000000a3';
  c_duda    constant uuid := 'c1000000-0000-4000-8000-0000000000a4';
  c_fabi    constant uuid := 'c1000000-0000-4000-8000-0000000000a5';
  c_novo    constant uuid := 'c1000000-0000-4000-8000-0000000000a6';
  c_ex      constant uuid := 'c1000000-0000-4000-8000-0000000000a7';
  c_dsetor  constant uuid := 'c1000000-0000-4000-8000-0000000000a8';
  c_eva     constant uuid := 'c1000000-0000-4000-8000-0000000000b1';
  c_rh      constant uuid := 'c1000000-0000-4000-8000-0000000000b2';
  c_gil     constant uuid := 'c1000000-0000-4000-8000-0000000000c1';
  c_mes     constant text := '2021-03';
  c_lista_a constant text := 'zz Fabi:12.00/12.00,zz Ana:10.00/4.00,zz Caio:8.00/0.00,zz Beto:8.00/0.00,zz Duda:0.00/0.00';
  n         int;
  v_lista   text;
  v_chaves  text;
  st        record;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  insert into public.setores (id, nome) values
    (c_setor_a, 'zz Horas Setor A'),
    (c_setor_b, 'zz Horas Setor B'),
    (c_setor_c, 'zz Horas Setor C');

  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,    'zz Ana',   'zz.hsetor.ana@ejuvv.com',    'membro',        c_setor_a, true,  '2020-01-01'),
    (c_beto,   'zz Beto',  'zz.hsetor.beto@ejuvv.com',   'membro',        c_setor_a, true,  '2020-01-01'),
    (c_caio,   'zz Caio',  'zz.hsetor.caio@ejuvv.com',   'membro',        c_setor_a, true,  '2020-01-01'),
    (c_duda,   'zz Duda',  'zz.hsetor.duda@ejuvv.com',   'membro',        c_setor_a, true,  '2020-01-01'),
    (c_fabi,   'zz Fabi',  'zz.hsetor.fabi@ejuvv.com',   'membro',        c_setor_a, true,  '2020-01-01'),
    (c_novo,   'zz Novo',  'zz.hsetor.novo@ejuvv.com',   'membro',        c_setor_a, true,  '2021-03-29'),
    (c_ex,     'zz Ex',    'zz.hsetor.ex@ejuvv.com',     'membro',        c_setor_a, false, '2020-01-01'),
    (c_dsetor, 'zz Dir A', 'zz.hsetor.dsetor@ejuvv.com', 'diretor_setor', c_setor_a, true,  '2020-01-01'),
    (c_eva,    'zz Eva',   'zz.hsetor.eva@ejuvv.com',    'membro',        c_setor_b, true,  '2020-01-01'),
    (c_rh,     'zz RH',    'zz.hsetor.rh@ejuvv.com',     'rh',            c_setor_b, true,  '2021-03-29'),
    (c_gil,    'zz Gil',   'zz.hsetor.gil@ejuvv.com',    'membro',        c_setor_c, true,  '2020-01-01');

  insert into public.diretorias (setor_id, membro_id) values (c_setor_a, c_dsetor);

  insert into public.metas (horas_total, horas_sede, vigente_desde) values (10, 5, '2021-02-22');

  insert into public.registros (membro_id, inicio, fim, local, descricao, origem, cancelado, precisa_revisao) values
    (c_ana,  '2021-03-01 09:00-03', '2021-03-01 13:00-03', 'sede',   'zz', 'manual',     false, false),
    (c_ana,  '2021-03-02 09:00-03', '2021-03-02 15:00-03', 'online', 'zz', 'manual',     false, false),
    (c_caio, '2021-03-03 09:00-03', '2021-03-03 17:00-03', 'online', 'zz', 'manual',     false, false),
    (c_beto, '2021-03-08 09:00-03', '2021-03-08 17:00-03', 'online', 'zz', 'manual',     false, false),
    (c_duda, '2021-03-04 09:00-03', '2021-03-04 12:00-03', 'online', 'zz', 'cronometro', false, true),
    (c_duda, '2021-03-05 09:00-03', '2021-03-05 12:00-03', 'online', 'zz', 'manual',     true,  false),
    (c_fabi, '2021-03-15 08:00-03', '2021-03-15 14:00-03', 'sede',   'zz', 'manual',     false, false),
    (c_fabi, '2021-03-16 08:00-03', '2021-03-16 14:00-03', 'sede',   'zz', 'manual',     false, false),
    (c_ex,   '2021-03-09 09:00-03', '2021-03-09 19:00-03', 'online', 'zz', 'manual',     false, false),
    (c_eva,  '2021-03-09 09:00-03', '2021-03-09 15:00-03', 'online', 'zz', 'manual',     false, false),
    (c_gil,  '2021-03-10 09:00-03', '2021-03-10 14:00-03', 'online', 'zz', 'manual',     false, false);

  -- Fabi: ausência total aprovada no mês todo = dispensada no ranking do mês.
  insert into public.requerimentos (membro_id, tipo, data_inicio, data_fim, motivo, situacao,
                                    respondido_por, respondido_em) values
    (c_fabi, 'ausencia_total', '2021-03-01', '2021-03-29', 'zz', 'aprovado', c_dsetor, now());

  -- Setor C desativado depois de ter horas: não abre mais.
  update public.setores set ativo = false where id = c_setor_c;

  ---------------------------------------------------------------------------
  -- 1. Como a Eva (membro do setor B) abrindo o setor A
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.eva@ejuvv.com"}', true);

  -- Todos do ranking do setor, inclusive a Fabi (dispensada), na ordem do ranking
  -- sem separar os dispensados; o Caio vem antes do Beto (chegou primeiro).
  -- Fora: o membro novo, o desativado e o diretor.
  select string_agg(h.nome || ':' || h.horas_total || '/' || h.horas_sede, ',' order by o) into v_lista
    from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A') with ordinality as h(membro_id, nome, horas_total, horas_sede, o);
  assert v_lista = c_lista_a, format('Eva: lista do setor A errada (%s)', v_lista);

  -- O id de cada um vem certo (a tela usa para a foto).
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A') h
   where (h.nome, h.membro_id) in (('zz Fabi', c_fabi), ('zz Ana', c_ana), ('zz Caio', c_caio), ('zz Beto', c_beto), ('zz Duda', c_duda));
  assert n = 5, format('Eva: ids do setor A errados (%s certos de 5)', n);

  -- Só nome e horas: nada de e-mail, perfil, setor, posição ou dispensado.
  select string_agg(k, ',' order by k) into v_chaves
    from (select distinct jsonb_object_keys(to_jsonb(h)) as k
            from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A') h) x;
  assert v_chaves = 'horas_sede,horas_total,membro_id,nome', format('Eva: colunas erradas (%s)', v_chaves);

  -- Nome do setor sem diferenciar maiúsculas e com espaços nas pontas.
  select string_agg(h.nome || ':' || h.horas_total || '/' || h.horas_sede, ',' order by o) into v_lista
    from public.horas_dos_membros_do_setor(c_mes, '  ZZ HORAS SETOR a ') with ordinality as h(membro_id, nome, horas_total, horas_sede, o);
  assert v_lista = c_lista_a, format('Eva: o nome do setor deveria valer sem diferenciar maiúsculas (%s)', v_lista);

  -- O próprio setor também abre.
  select string_agg(h.nome || ':' || h.horas_total, ',') into v_lista
    from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor B') h;
  assert v_lista = 'zz Eva:6.00', format('Eva: setor B deveria ter só ela, com 6h (%s)', v_lista);

  -- Setor inativo, setor que não existe e setor vazio (null): nada.
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor C');
  assert n = 0, format('Eva: setor inativo não deveria abrir (%s linhas)', n);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Setor Que Nao Existe');
  assert n = 0, format('Eva: setor que não existe deveria vir vazio (%s linhas)', n);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, null);
  assert n = 0, format('Eva: setor null deveria vir vazio (%s linhas)', n);

  -- Mês sem meta: nada.
  select count(*) into n from public.horas_dos_membros_do_setor('2020-01', 'zz Horas Setor A');
  assert n = 0, format('Eva: mês sem meta deveria vir vazio (%s linhas)', n);

  -- Outro mês (abril, ainda com a meta e sem registros): todos com 0h; o membro
  -- novo entra (já é elegível) e a Fabi volta a ser como os outros.
  select string_agg(h.nome || ':' || h.horas_total, ',' order by o) into v_lista
    from public.horas_dos_membros_do_setor('2021-04', 'zz Horas Setor A') with ordinality as h(membro_id, nome, horas_total, horas_sede, o);
  assert v_lista = 'zz Ana:0.00,zz Beto:0.00,zz Caio:0.00,zz Duda:0.00,zz Fabi:0.00,zz Novo:0.00',
    format('Eva: abril no setor A errado (%s)', v_lista);

  -- Bate com o ranking dos setores: a média do setor A conta 4 (sem a Fabi) e dá
  -- (10 + 8 + 8 + 0) / 4 = 6,5; a lista mostra os 5.
  select * into st from public.ranking_dos_setores(c_mes) s where s.setor = 'zz Horas Setor A';
  assert found and st.membros_contados = 4 and st.media_total = 6.5,
    format('Eva: ranking dos setores do setor A deveria contar 4 com média 6,5 (%s)', to_jsonb(st));

  ---------------------------------------------------------------------------
  -- 2. Como a Duda (0h, setor A), o diretor do setor A e o RH: todos veem
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.duda@ejuvv.com"}', true);
  select string_agg(h.nome || ':' || h.horas_total || '/' || h.horas_sede, ',' order by o) into v_lista
    from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A') with ordinality as h(membro_id, nome, horas_total, horas_sede, o);
  assert v_lista = c_lista_a, format('Duda: lista do próprio setor errada (%s)', v_lista);
  select string_agg(h.nome, ',') into v_lista from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor B') h;
  assert v_lista = 'zz Eva', format('Duda: deveria abrir o setor B (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.dsetor@ejuvv.com"}', true);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
  assert n = 5, format('diretor do setor A: deveria ver os 5 (viu %s)', n);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor B');
  assert n = 1, format('diretor do setor A: deveria abrir também o setor B (viu %s)', n);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.rh@ejuvv.com"}', true);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
  assert n = 5, format('RH: deveria ver os 5 do setor A (viu %s)', n);

  ---------------------------------------------------------------------------
  -- 3. Quem não pode: desativado, sem cadastro, sem e-mail e sem login
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.ex@ejuvv.com"}', true);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
  assert n = 0, format('desativado: não deveria ver nada (viu %s)', n);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.hsetor.ninguem@ejuvv.com"}', true);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
  assert n = 0, format('sem cadastro: não deveria ver nada (viu %s)', n);

  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  select count(*) into n from public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
  assert n = 0, format('sem e-mail: não deveria ver nada (viu %s)', n);

  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin
    perform public.horas_dos_membros_do_setor(c_mes, 'zz Horas Setor A');
    raise exception 'sem login: deveria dar erro de permissão ao chamar a função';
  exception when insufficient_privilege then
    null;   -- certo: sem login nem chama
  end;

  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);

  -- Chegou aqui = passou. Este erro é de propósito: desfaz tudo o que o teste fez.
  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: horas dos membros do setor passou' as resultado;
