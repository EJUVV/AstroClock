-- =============================================================================
-- AstroClock · teste do setor Diretoria (seção 6 do regras-de-negocio.md;
-- migração setor_diretoria)
-- =============================================================================
-- Rode DEPOIS da migração setor_diretoria, no SQL Editor. Cria dados de teste
-- (prefixo zz), confere pelos dois lados e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: setor Diretoria passou" = passou.
--
-- Cenário: zz A (setor comum) e zz RH (o setor RH do teste; o RH de verdade
-- fica desmarcado só durante o teste). zz Pres (presidente, na Diretoria,
-- dirige o zz RH), zz Dir (diretor_setor, na Diretoria) e zz Mem (membro, zz A).
-- =============================================================================

do $$
declare
  c_a        constant uuid := 'e2000000-0000-4000-8000-000000000001';
  c_setor_rh constant uuid := 'e2000000-0000-4000-8000-000000000002';
  c_pres     constant uuid := 'e2000000-0000-4000-8000-0000000000a1';
  c_dir      constant uuid := 'e2000000-0000-4000-8000-0000000000a2';
  c_mem      constant uuid := 'e2000000-0000-4000-8000-0000000000a3';
  v_dir      uuid;   -- o setor Diretoria (criado pela migração)
  n          int;
  msg        text;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  select s.id into v_dir from public.setores s where s.eh_diretoria;
  assert v_dir is not null, 'a migração deveria ter criado o setor Diretoria';

  -- Só pode ter 1 presidente ativo: os do seed ficam desativados só durante o teste.
  update public.membros set ativo = false where ativo and perfil in ('diretor_rh', 'presidente');
  update public.setores set eh_rh = false where eh_rh;

  insert into public.setores (id, nome, eh_rh) values
    (c_a,        'zz A',  false),
    (c_setor_rh, 'zz RH', true);

  ---------------------------------------------------------------------------
  -- 1. Como dono do banco: só diretores e o presidente ficam na Diretoria
  ---------------------------------------------------------------------------
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_pres, 'zz Pres', 'zz.sd.pres@ejuvv.com', 'presidente',    v_dir, true, '2020-01-01'),
    (c_dir,  'zz Dir',  'zz.sd.dir@ejuvv.com',  'diretor_setor', v_dir, true, '2020-01-01'),
    (c_mem,  'zz Mem',  'zz.sd.mem@ejuvv.com',  'membro',        c_a,   true, '2020-01-01');
  insert into public.diretorias (setor_id, membro_id) values (c_setor_rh, c_pres);

  begin
    insert into public.membros (nome, email, perfil, setor_id) values ('zz Mem2', 'zz.sd.mem2@ejuvv.com', 'membro', v_dir);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('dono: membro na Diretoria deveria dar erro P0002 (%s)', msg);

  begin
    insert into public.membros (nome, email, perfil, setor_id) values ('zz Rh2', 'zz.sd.rh2@ejuvv.com', 'rh', v_dir);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('dono: rh na Diretoria deveria dar erro P0002 (%s)', msg);

  begin
    update public.membros set setor_id = v_dir where id = c_mem;
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('dono: mover membro para a Diretoria deveria dar erro P0002 (%s)', msg);

  begin
    update public.membros set perfil = 'membro' where id = c_dir;
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('dono: rebaixar diretor que está na Diretoria deveria dar erro P0002 (%s)', msg);

  -- Mudando o setor junto, pode.
  update public.membros set perfil = 'membro', setor_id = c_a where id = c_dir;
  update public.membros set perfil = 'diretor_setor', setor_id = v_dir where id = c_dir;

  begin
    update public.setores set eh_rh = true where id = v_dir;
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg is not null, 'dono: o setor Diretoria não pode ser também o setor RH';

  ---------------------------------------------------------------------------
  -- 2. Pelo site (presidente que dirige o RH)
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.sd.pres@ejuvv.com"}', true);
  assert public.eh_diretor_rh(), 'fixture: o presidente deveria dirigir o RH do teste';

  -- Cadastra diretor direto na Diretoria (o site manda o perfil no cadastro).
  insert into public.membros (nome, email, perfil, setor_id) values ('zz Dir2', 'zz.sd.dir2@ejuvv.com', 'diretor_setor', v_dir);

  begin
    insert into public.membros (nome, email, perfil, setor_id) values ('zz Mem3', 'zz.sd.mem3@ejuvv.com', 'membro', v_dir);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('site: cadastrar membro na Diretoria deveria dar erro P0002 (%s)', msg);

  -- Ninguém dirige a Diretoria, e ela não aparece como vaga.
  select count(*) into n from public.situacao_dos_setores() s where s.setor = 'Diretoria';
  assert n = 0, 'site: situacao_dos_setores não deveria mostrar o setor Diretoria';
  select count(*) into n from public.situacao_dos_setores() s where s.setor = 'zz A';
  assert n = 1, 'site: situacao_dos_setores deveria continuar mostrando os outros setores';

  begin
    perform public.atribuir_diretoria('Diretoria', c_dir);
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like 'P0002:%', format('site: atribuir a Diretoria deveria dar erro P0002 (%s)', msg);

  -- Dirigir outros setores continua normal.
  perform public.atribuir_diretoria('zz A', c_dir);
  select count(*) into n from public.diretorias d where d.setor_id = c_a and d.membro_id = c_dir;
  assert n = 1, 'site: o zz Dir (na Diretoria) deveria dirigir o zz A';

  -- Ninguém marca nem desmarca a Diretoria pelo site.
  begin
    update public.setores set eh_diretoria = false where id = v_dir;
    msg := null;
  exception when others then
    msg := sqlstate || ':' || sqlerrm;
  end;
  assert msg like '42501:%', format('site: desmarcar a Diretoria deveria dar erro 42501 (%s)', msg);

  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'none', true);

  -- Chegou aqui = passou. Este erro é de propósito: desfaz tudo o que o teste fez.
  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: setor Diretoria passou' as resultado;
