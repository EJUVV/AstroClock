-- =============================================================================
-- AstroClock · teste das férias (seção 1 do regras-de-negocio.md; migração ferias)
-- =============================================================================
-- Rode DEPOIS da migração ferias, no SQL Editor ou pelo CLI, só no horas-dev
-- (npx supabase db query --linked -f supabase/testes/teste-ferias.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: ferias passou" = passou.
--
-- Cenário: Ana (membro) e Dani (dirige o RH). Férias da quarta da semana 2 até a
-- terça da semana 4 (contando a atual como 0): as semanas 2, 3 e 4 inteiras.
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'fe000000-0000-4000-8000-000000000001';
  c_ana   constant uuid := 'fe000000-0000-4000-8000-0000000000a1';
  c_dani  constant uuid := 'fe000000-0000-4000-8000-0000000000a2';
  seg     constant date := public.segunda_da_semana((now() at time zone 'America/Sao_Paulo')::date);
  v_setor_rh uuid;
  v_id    uuid;
  v_velha uuid;
  v_semanas text;
  v_meta  record;
  v_prog  record;
  cod     text;
  n       int;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  update public.ferias set cancelada = true where not cancelada;   -- as de verdade não atrapalham

  select s.id into v_setor_rh from public.setores s where s.eh_rh;
  if v_setor_rh is null then
    v_setor_rh := 'fe000000-0000-4000-8000-000000000002';
    insert into public.setores (id, nome, eh_rh) values (v_setor_rh, 'zz RH Ferias', true);
  end if;
  insert into public.setores (id, nome) values (c_setor, 'zz Ferias');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'zz Ana',  'zz.fer.ana@ejuvv.com',  'membro',     c_setor,    true, '2020-01-01'),
    (c_dani, 'zz Dani', 'zz.fer.dani@ejuvv.com', 'diretor_rh', v_setor_rh, true, '2020-01-01');
  delete from public.diretorias d where d.setor_id = v_setor_rh;
  insert into public.diretorias (setor_id, membro_id) values (v_setor_rh, c_dani);
  insert into public.metas (horas_total, horas_sede, vigente_desde) values (10, 5, seg + 7);

  perform set_config('role', 'authenticated', true);

  -- 1. Membro: lê, mas não cadastra, não altera, não cancela e não grava direto
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.fer.ana@ejuvv.com"}', true);
  cod := null;
  begin perform public.cadastrar_ferias(seg + 16, seg + 29); exception when others then cod := sqlstate; end;
  assert cod = '42501', format('membro cadastrando férias: %s', cod);
  cod := null;
  begin insert into public.ferias (data_inicio, data_fim) values (seg + 16, seg + 29); exception when others then cod := sqlstate; end;
  assert cod = '42501', format('membro gravando direto na tabela: %s', cod);

  -- 2. Diretor do RH: datas inválidas
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.fer.dani@ejuvv.com"}', true);
  cod := null;
  begin perform public.cadastrar_ferias(seg + 6, seg + 20); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('férias começando na semana atual: %s', cod);
  cod := null;
  begin perform public.cadastrar_ferias(seg + 20, seg + 16); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('fim antes do início: %s', cod);

  -- 3. Cadastro: as semanas tocadas ficam com 5h e 0h, as vizinhas com 10h e 5h
  v_id := public.cadastrar_ferias(seg + 16, seg + 29);
  select string_agg(mt.horas_total::int || '/' || mt.horas_sede::int, ' ' order by i) into v_semanas
    from generate_series(1, 5) i cross join lateral public.meta_da_semana(seg + 7 * i) mt;
  assert v_semanas = '10/5 5/0 5/0 5/0 10/5', format('metas das semanas 1 a 5: %s', v_semanas);
  select * into v_meta from public.meta_da_semana('2000-01-03');
  assert v_meta.horas_total is null and v_meta.horas_sede is null, 'antes da primeira meta continua sem meta';

  cod := null;
  begin perform public.cadastrar_ferias(seg + 29, seg + 40); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('férias sobrepostas: %s', cod);

  -- 4. O cálculo da semana do membro segue as férias
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.fer.ana@ejuvv.com"}', true);
  select count(*) into n from public.ferias f where f.id = v_id;
  assert n = 1, 'membro deveria ler as férias';
  select * into v_prog from public.progresso_de_membro(c_ana, seg + 14);
  assert v_prog.meta_total = 5 and v_prog.meta_sede = 0,
    format('progresso na semana de férias: %s/%s', v_prog.meta_total, v_prog.meta_sede);
  cod := null;
  begin perform public.cancelar_ferias(v_id); exception when others then cod := sqlstate; end;
  assert cod = '42501', format('membro cancelando férias: %s', cod);
  cod := null;
  begin perform public.mudar_fim_das_ferias(v_id, seg + 40); exception when others then cod := sqlstate; end;
  assert cod = '42501', format('membro mudando o fim: %s', cod);

  -- 5. Mudar o fim e cancelar
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.fer.dani@ejuvv.com"}', true);
  perform public.mudar_fim_das_ferias(v_id, seg + 20);
  assert public.semana_de_ferias(seg + 14) and not public.semana_de_ferias(seg + 21), 'o fim novo deveria valer';
  perform public.cancelar_ferias(v_id);
  assert not public.semana_de_ferias(seg + 14), 'férias canceladas não valem';
  cod := null;
  begin perform public.cancelar_ferias(v_id); exception when others then cod := sqlstate; end;
  assert cod = 'P0002', format('cancelar de novo: %s', cod);
  select count(*) into n from public.auditoria a where a.tabela = 'ferias' and a.registro_id = v_id;
  assert n = 2, format('auditoria deveria ter 2 linhas (tem %s)', n);

  -- 6. Férias em andamento: não cancela; o fim só muda a partir da semana atual
  perform set_config('role', 'postgres', true);
  insert into public.ferias (data_inicio, data_fim) values (seg - 10, seg + 10) returning id into v_id;
  insert into public.ferias (data_inicio, data_fim) values (seg - 40, seg - 30) returning id into v_velha;
  perform set_config('role', 'authenticated', true);
  cod := null;
  begin perform public.cancelar_ferias(v_id); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('cancelar férias em andamento: %s', cod);
  cod := null;
  begin perform public.mudar_fim_das_ferias(v_id, seg - 1); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('fim na semana passada: %s', cod);
  perform public.mudar_fim_das_ferias(v_id, seg + 2);
  assert public.semana_de_ferias(seg) and not public.semana_de_ferias(seg + 7), 'terminar nesta semana';
  cod := null;
  begin perform public.mudar_fim_das_ferias(v_velha, seg - 12); exception when others then cod := sqlstate; end;
  assert cod = '23514', format('esticar férias que já acabaram: %s', cod);

  -- 7. Conta sem cadastro: não lê
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.fer.ninguem@ejuvv.com"}', true);
  select count(*) into n from public.ferias;
  assert n = 0, format('conta sem cadastro leu %s férias', n);

  -- Chegou aqui = passou. Este erro é de propósito: desfaz tudo o que o teste fez.
  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: ferias passou' as resultado;
