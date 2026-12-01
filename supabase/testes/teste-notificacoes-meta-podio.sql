-- =============================================================================
-- AstroClock · teste das notificações, parte 3: lembrete de meta (aviso 6) e
-- entrada no pódio (aviso 7)
-- (seção 16 do regras-de-negocio.md; migração notificacoes_meta_e_podio)
-- =============================================================================
-- Rode DEPOIS das migrações notificacoes_requerimentos e notificacoes_meta_e_podio,
-- no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-notificacoes-meta-podio.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: notificações da meta e do pódio passou" = passou.
-- O "agora" é simulado: avisos_de_meta e avisos_de_podio recebem p_agora.
-- Lembrete: na semana passada (precisa de meta vigente nela). Pódio: outubro e
-- novembro de 2026 (metas vigentes desde 14/09/2026 no banco de teste; se não
-- houver, o teste cria uma).
-- =============================================================================

do $$
declare
  c_setor constant uuid := 'f0000000-0000-4000-8000-000000000021';
  c_ana   constant uuid := 'f0000000-0000-4000-8000-0000000000c1';
  c_bia   constant uuid := 'f0000000-0000-4000-8000-0000000000c2';
  c_caio  constant uuid := 'f0000000-0000-4000-8000-0000000000c3';
  c_duda  constant uuid := 'f0000000-0000-4000-8000-0000000000c4';
  c_eli   constant uuid := 'f0000000-0000-4000-8000-0000000000c5';
  c_fabi  constant uuid := 'f0000000-0000-4000-8000-0000000000c6';
  c_gil   constant uuid := 'f0000000-0000-4000-8000-0000000000c7';
  c_hugo  constant uuid := 'f0000000-0000-4000-8000-0000000000c8';
  c_ivo   constant uuid := 'f0000000-0000-4000-8000-0000000000c9';
  hoje    date := (now() at time zone 'America/Sao_Paulo')::date;
  seg     date;          -- segunda da semana passada
  v_t     numeric;       -- meta total da semana passada
  v_s     numeric;       -- meta de sede da semana passada
  v_quinta timestamptz;
  v_corpo text;
  todos   uuid[];
  n       int;
  v_lista text;

begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  todos := array[c_ana, c_bia, c_caio, c_duda, c_eli, c_fabi, c_gil, c_hugo, c_ivo];
  seg := public.segunda_da_semana(hoje) - 7;
  select mt.horas_total, mt.horas_sede into v_t, v_s from public.meta_da_semana(seg) mt;
  if v_t is null then
    insert into public.metas (horas_total, horas_sede, vigente_desde) values (10, 5, '2026-09-14');
    select mt.horas_total, mt.horas_sede into v_t, v_s from public.meta_da_semana(seg) mt;
  end if;
  assert v_s > 0, 'o teste precisa de uma meta de sede maior que 0 na semana passada';
  if (select mt.horas_total from public.meta_da_semana('2026-10-12') mt) is null then
    insert into public.metas (horas_total, horas_sede, vigente_desde) values (10, 5, '2026-09-14');
  end if;

  insert into public.setores (id, nome) values (c_setor, 'zz Meta e Pódio');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_ana,  'Ana Zz',  'zz.mp.ana@ejuvv.com',  'membro',        c_setor, true, '2020-01-01'),
    (c_bia,  'Bia Zz',  'zz.mp.bia@ejuvv.com',  'membro',        c_setor, true, '2020-01-01'),
    (c_caio, 'Caio Zz', 'zz.mp.caio@ejuvv.com', 'membro',        c_setor, true, '2020-01-01'),
    (c_duda, 'Duda Zz', 'zz.mp.duda@ejuvv.com', 'membro',        c_setor, true, '2020-01-01'),
    (c_eli,  'Eli Zz',  'zz.mp.eli@ejuvv.com',  'rh',            c_setor, true, '2020-01-01'),
    (c_fabi, 'Fabi Zz', 'zz.mp.fabi@ejuvv.com', 'diretor_setor', c_setor, true, '2020-01-01'),
    (c_gil,  'Gil Zz',  'zz.mp.gil@ejuvv.com',  'membro',        c_setor, true, '2020-01-01'),
    (c_hugo, 'Hugo Zz', 'zz.mp.hugo@ejuvv.com', 'membro',        c_setor, true, '2020-01-01'),
    (c_ivo,  'Ivo Zz',  'zz.mp.ivo@ejuvv.com',  'membro',        c_setor, true, '2020-01-01');
  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth)
    select id, 'https://zz/mp-' || id, 'p', 'a' from unnest(todos) as id;

  ---------------------------------------------------------------------------
  -- 1. Horas que faltam: para cima, em meia hora
  ---------------------------------------------------------------------------
  assert public.horas_que_faltam(3) = '3h', public.horas_que_faltam(3);
  assert public.horas_que_faltam(1.2) = '1h30', public.horas_que_faltam(1.2);
  assert public.horas_que_faltam(0.1) = '30min', public.horas_que_faltam(0.1);
  assert public.horas_que_faltam(2.5) = '2h30', public.horas_que_faltam(2.5);
  assert public.horas_que_faltam(1.6) = '2h', public.horas_que_faltam(1.6);

  ---------------------------------------------------------------------------
  -- 2. Lembrete de meta na quinta 17h10 da semana passada
  ---------------------------------------------------------------------------
  -- Ana: 1h online (falta total e sede). Bia: total cumprido só online (falta sede).
  -- Caio: cumpriu. Duda: ausência total aprovada. Eli (rh): só remoto aprovado,
  -- 1h online (falta só total). Fabi: diretor de setor, sem meta.
  insert into public.registros (membro_id, inicio, fim, local, descricao, origem) values
    (c_ana,  ((seg) + time '09:00') at time zone 'America/Sao_Paulo', ((seg) + time '10:00') at time zone 'America/Sao_Paulo', 'online', 'zz', 'manual'),
    (c_bia,  ((seg) + time '08:00') at time zone 'America/Sao_Paulo', (seg + time '08:00' + make_interval(hours => v_t::int)) at time zone 'America/Sao_Paulo', 'online', 'zz', 'manual'),
    (c_caio, ((seg) + time '08:00') at time zone 'America/Sao_Paulo', (seg + time '08:00' + make_interval(hours => v_s::int)) at time zone 'America/Sao_Paulo', 'sede', 'zz', 'manual'),
    (c_caio, ((seg + 1) + time '08:00') at time zone 'America/Sao_Paulo', ((seg + 1) + time '08:00' + make_interval(hours => v_t::int)) at time zone 'America/Sao_Paulo', 'online', 'zz', 'manual'),
    (c_eli,  ((seg) + time '09:00') at time zone 'America/Sao_Paulo', ((seg) + time '10:00') at time zone 'America/Sao_Paulo', 'online', 'zz', 'manual');
  insert into public.requerimentos (membro_id, tipo, data_inicio, data_fim, motivo, situacao, respondido_em) values
    (c_duda, 'ausencia_total', seg, seg + 6, 'zz', 'aprovado', now()),
    (c_eli,  'so_remoto',      seg, seg + 6, 'zz', 'aprovado', now());

  v_quinta := ((seg + 3) + time '17:10') at time zone 'America/Sao_Paulo';
  perform public.avisos_de_meta(v_quinta);

  v_corpo := 'Faltam ' || public.horas_que_faltam(v_t - 1) || ' no total e ' || public.horas_que_faltam(v_s)
             || ' na sede para a meta da semana';
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_ana and f.tipo = 'lembrete_meta' and f.titulo = 'Meta da semana'
     and f.corpo = v_corpo and f.url = '/membro' and f.chave = 'lembrete_meta:' || seg || ':quinta';
  assert n = 1, format('a Ana deveria receber "%s" (%s)', v_corpo, n);

  v_corpo := 'Faltam ' || public.horas_que_faltam(v_s) || ' na sede para a meta da semana';
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_bia and f.tipo = 'lembrete_meta' and f.corpo = v_corpo;
  assert n = 1, format('a Bia deveria receber só a sede: "%s" (%s)', v_corpo, n);

  v_corpo := 'Faltam ' || public.horas_que_faltam(v_t - 1) || ' no total para a meta da semana';
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_eli and f.tipo = 'lembrete_meta' and f.corpo = v_corpo;
  assert n = 1, format('o Eli (só remoto) deveria receber só o total: "%s" (%s)', v_corpo, n);

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.tipo = 'lembrete_meta';
  assert v_lista = 'Ana Zz, Bia Zz, Eli Zz, Gil Zz, Hugo Zz, Ivo Zz',
    format('cumpriu, dispensado e diretor não recebem o lembrete (foi para %s)', v_lista);

  -- Rodar de novo não repete.
  perform public.avisos_de_meta(v_quinta + interval '5 minutes');
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'lembrete_meta';
  assert n = 6, format('o lembrete de quinta não deveria repetir (%s)', n);

  -- Fora do horário: nada.
  delete from public.fila_notificacoes where membro_id = any (todos) and tipo = 'lembrete_meta';
  perform public.avisos_de_meta(((seg + 3) + time '16:50') at time zone 'America/Sao_Paulo');
  perform public.avisos_de_meta(((seg + 2) + time '18:00') at time zone 'America/Sao_Paulo');
  perform public.avisos_de_meta(((seg + 6) + time '09:55') at time zone 'America/Sao_Paulo');
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'lembrete_meta';
  assert n = 0, format('quinta 16h50, quarta 18h e domingo 9h55 não deveriam lembrar (%s)', n);

  -- Domingo 10h05: lembra de novo, com a chave de domingo.
  perform public.avisos_de_meta(((seg + 6) + time '10:05') at time zone 'America/Sao_Paulo');
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_ana and f.chave = 'lembrete_meta:' || seg || ':domingo';
  assert n = 1, format('domingo 10h05 deveria lembrar a Ana (%s)', n);

  ---------------------------------------------------------------------------
  -- 3. Pódio: outubro e novembro de 2026
  ---------------------------------------------------------------------------
  -- Ana 150h, Bia 140h, Caio 130h, Duda 200h (dispensada em novembro) em outubro e novembro.
  insert into public.registros (membro_id, inicio, fim, local, descricao, origem) values
    (c_ana,  '2026-10-05 08:00-03', '2026-10-11 14:00-03', 'sede', 'zz', 'manual'),
    (c_bia,  '2026-10-05 08:00-03', '2026-10-11 04:00-03', 'sede', 'zz', 'manual'),
    (c_caio, '2026-10-05 08:00-03', '2026-10-10 18:00-03', 'sede', 'zz', 'manual'),
    (c_ana,  '2026-11-02 08:00-03', '2026-11-08 14:00-03', 'sede', 'zz', 'manual'),
    (c_bia,  '2026-11-02 08:00-03', '2026-11-08 04:00-03', 'sede', 'zz', 'manual'),
    (c_caio, '2026-11-02 08:00-03', '2026-11-07 18:00-03', 'sede', 'zz', 'manual'),
    (c_duda, '2026-11-02 08:00-03', '2026-11-10 16:00-03', 'sede', 'zz', 'manual');
  insert into public.requerimentos (membro_id, tipo, data_inicio, data_fim, motivo, situacao, respondido_em) values
    (c_duda, 'ausencia_total', '2026-11-02', '2026-12-06', 'zz', 'aprovado', now());

  -- 1ª semana de outubro (segunda 05/10): nada.
  perform public.avisos_de_podio('2026-10-07 12:00-03');
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'podio';
  assert n = 0, format('na 1ª semana do mês o pódio não avisa (%s)', n);

  -- 2ª semana de outubro, mas às 07h55 e às 22h05: nada.
  perform public.avisos_de_podio('2026-10-14 07:55-03');
  perform public.avisos_de_podio('2026-10-14 22:05-03');
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'podio';
  assert n = 0, format('fora das 8h às 22h o pódio não avisa (%s)', n);

  -- 08h00: Ana, Bia e Caio entram nos dois pódios.
  perform public.avisos_de_podio('2026-10-14 08:00-03');
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_ana and f.tipo = 'podio' and f.titulo = 'Pódio' and f.url = '/membro/ranking'
     and f.corpo = 'Você entrou no pódio da EJ (1º)' and f.chave = 'podio:2026-10:ej';
  assert n = 1, format('a Ana deveria entrar no pódio da EJ em 1º (%s)', n);
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_bia and f.corpo = 'Você entrou no pódio do setor (2º)' and f.chave = 'podio:2026-10:setor';
  assert n = 1, format('a Bia deveria entrar no pódio do setor em 2º (%s)', n);
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'podio';
  assert n = 6, format('Ana, Bia e Caio deveriam receber um aviso por pódio (%s)', n);

  -- Rodar de novo no mesmo mês: nada repetido.
  perform public.avisos_de_podio('2026-10-21 15:00-03');
  select count(*) into n from public.fila_notificacoes f where f.membro_id = any (todos) and f.tipo = 'podio';
  assert n = 6, format('o pódio avisa uma vez por mês (%s)', n);

  -- Novembro, 2ª semana: avisa de novo; Duda (dispensada no mês) não recebe.
  perform public.avisos_de_podio('2026-11-11 12:00-03');
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_ana and f.chave = 'podio:2026-11:ej' and f.corpo = 'Você entrou no pódio da EJ (1º)';
  assert n = 1, format('no mês seguinte a Ana deveria receber de novo (%s)', n);
  select count(*) into n from public.fila_notificacoes f where f.membro_id = c_duda and f.tipo = 'podio';
  assert n = 0, format('quem foi dispensado no mês não recebe aviso do pódio (%s)', n);

  ---------------------------------------------------------------------------
  -- 4. O site não chama as funções dos avisos com horário
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.mp.ana@ejuvv.com"}', true);
  begin perform public.avisos_de_meta(); raise exception 'FALHOU: o site chamou avisos_de_meta'; exception when insufficient_privilege then null; end;
  begin perform public.avisos_de_podio(); raise exception 'FALHOU: o site chamou avisos_de_podio'; exception when insufficient_privilege then null; end;
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);

  -- avisos_com_horario chama as duas (roda sem erro com o agora real).
  perform public.avisos_com_horario();

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: notificações da meta e do pódio passou' as resultado;
