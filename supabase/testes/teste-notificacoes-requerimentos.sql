-- =============================================================================
-- AstroClock · teste das notificações, parte 3: requerimentos (avisos 8 e 9)
-- e os avisos novos em Configurações
-- (seção 16 do regras-de-negocio.md; migração notificacoes_requerimentos)
-- =============================================================================
-- Rode DEPOIS da migração notificacoes_requerimentos, no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-notificacoes-requerimentos.sql).
-- Cria dados de teste (prefixo zz), confere e desfaz tudo no final: não suja o
-- banco. Terminou com "OK: notificações dos requerimentos passou" = passou.
-- Pessoas: Caio (membro), Rita (rh), Dora (dirige o RH), Pedro (presidente, não
-- dirige o RH) e Beto (rh desativado), todos com aparelho. O presidente e o
-- diretor do RH reais ficam desativados e o setor RH real desmarcado só durante
-- o teste: o zz Setor RH faz o papel. As contas olham só os avisos dos zz.
-- =============================================================================

do $$
declare
  c_setor    constant uuid := 'f0000000-0000-4000-8000-000000000011';
  c_setor_rh constant uuid := 'f0000000-0000-4000-8000-000000000012';
  c_caio     constant uuid := 'f0000000-0000-4000-8000-0000000000b1';
  c_rita     constant uuid := 'f0000000-0000-4000-8000-0000000000b2';
  c_dora     constant uuid := 'f0000000-0000-4000-8000-0000000000b3';
  c_pedro    constant uuid := 'f0000000-0000-4000-8000-0000000000b4';
  c_beto     constant uuid := 'f0000000-0000-4000-8000-0000000000b5';
  hoje       date := (now() at time zone 'America/Sao_Paulo')::date;
  todos      uuid[];
  v_req_caio uuid;
  v_req_rita uuid;
  v_motivo   text := repeat('m', 300);
  v_corpo    text;
  v_lista    text;
  n          int;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  todos := array[c_caio, c_rita, c_dora, c_pedro, c_beto];

  update public.membros set ativo = false where ativo and perfil in ('diretor_rh', 'presidente');
  update public.setores set eh_rh = false where eh_rh;

  insert into public.setores (id, nome, eh_rh) values
    (c_setor,    'zz Requerimentos',    false),
    (c_setor_rh, 'zz Requerimentos RH', true);
  insert into public.membros (id, nome, email, perfil, setor_id, ativo, data_entrada) values
    (c_caio,  'Caio Zz',  'zz.req.caio@ejuvv.com',  'membro',     c_setor,    true,  '2020-01-01'),
    (c_rita,  'Rita Zz',  'zz.req.rita@ejuvv.com',  'rh',         c_setor_rh, true,  '2020-01-01'),
    (c_dora,  'Dora Zz',  'zz.req.dora@ejuvv.com',  'diretor_rh', c_setor_rh, true,  '2020-01-01'),
    (c_pedro, 'Pedro Zz', 'zz.req.pedro@ejuvv.com', 'presidente', c_setor,    true,  '2020-01-01'),
    (c_beto,  'Beto Zz',  'zz.req.beto@ejuvv.com',  'rh',         c_setor_rh, true,  '2020-01-01');

  insert into public.diretorias (setor_id, membro_id) values (c_setor_rh, c_dora);
  insert into public.historico_diretorias (setor_id, membro_id, inicio) values (c_setor_rh, c_dora, now());

  insert into public.aparelhos_notificacao (membro_id, endpoint, p256dh, auth) values
    (c_caio,  'https://zz/req-caio',  'p', 'a'),
    (c_rita,  'https://zz/req-rita',  'p', 'a'),
    (c_dora,  'https://zz/req-dora',  'p', 'a'),
    (c_pedro, 'https://zz/req-pedro', 'p', 'a'),
    (c_beto,  'https://zz/req-beto',  'p', 'a');

  -- Beto é desativado depois de ter aparelho (o aparelho some; mesmo sem ele, não recebe).
  update public.membros set ativo = false where id = c_beto;

  ---------------------------------------------------------------------------
  -- 1. Caio pede pelo site: aviso 8 para Rita e Dora, sem o motivo
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.caio@ejuvv.com"}', true);
  insert into public.requerimentos (tipo, data_inicio, data_fim, motivo)
    values ('so_remoto', hoje, hoje + 3, 'zz motivo secreto do Caio')
    returning id into v_req_caio;
  perform set_config('role', 'postgres', true);

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos) and f.tipo = 'requerimento_novo'
     and f.titulo = 'Novo requerimento' and f.corpo = 'Novo requerimento de Caio'
     and f.url = '/rh/requerimentos' and f.chave = 'requerimento_novo:' || v_req_caio;
  assert v_lista = 'Dora Zz, Rita Zz',
    format('o pedido do Caio deveria avisar Rita e Dora (foi para %s)', v_lista);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and (f.corpo like '%secreto%' or f.titulo like '%secreto%');
  assert n = 0, 'o aviso de novo requerimento não pode levar o motivo';

  ---------------------------------------------------------------------------
  -- 2. Rita (rh) pede: aviso 8 só para Dora, não para ela mesma
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.rita@ejuvv.com"}', true);
  insert into public.requerimentos (tipo, data_inicio, data_fim, motivo)
    values ('ausencia_total', hoje, hoje + 3, 'zz motivo da Rita')
    returning id into v_req_rita;
  perform set_config('role', 'postgres', true);

  select string_agg(m.nome, ', ' order by m.nome) into v_lista
    from public.fila_notificacoes f join public.membros m on m.id = f.membro_id
   where f.membro_id = any (todos)
     and f.chave = 'requerimento_novo:' || v_req_rita and f.corpo = 'Novo requerimento de Rita';
  assert v_lista = 'Dora Zz',
    format('o pedido da Rita deveria avisar só a Dora (foi para %s)', v_lista);

  ---------------------------------------------------------------------------
  -- 3. Dora aprova o do Caio: aviso 9 para o Caio
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.dora@ejuvv.com"}', true);
  perform public.responder_requerimento(v_req_caio, true, null);

  ---------------------------------------------------------------------------
  -- 4. Dora reprova o da Rita com motivo longo: cortado em 120 + "…"
  ---------------------------------------------------------------------------
  perform public.responder_requerimento(v_req_rita, false, v_motivo);
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_caio and f.tipo = 'requerimento_respondido'
     and f.titulo = 'Requerimento respondido' and f.corpo = 'Seu requerimento foi aprovado'
     and f.url = '/membro/requerimentos' and f.chave = 'requerimento_respondido:' || v_req_caio;
  assert n = 1, format('a aprovação deveria avisar o Caio (%s)', n);

  v_corpo := 'Seu requerimento foi reprovado: ' || left(v_motivo, 120) || '…';
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = c_rita and f.tipo = 'requerimento_respondido' and f.corpo = v_corpo
     and f.chave = 'requerimento_respondido:' || v_req_rita;
  assert n = 1, format('a reprovação deveria avisar a Rita com o motivo cortado em 120 (%s)', n);

  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.tipo = 'requerimento_respondido';
  assert n = 2, format('só quem pediu recebe a resposta (%s avisos)', n);

  ---------------------------------------------------------------------------
  -- 5. Mexer de novo num pedido respondido não avisa outra vez
  ---------------------------------------------------------------------------
  update public.requerimentos set anexo_caminho = null, anexo_nome = null where id = v_req_caio;
  update public.requerimentos set situacao = situacao where id = v_req_rita;
  select count(*) into n from public.fila_notificacoes f
   where f.membro_id = any (todos) and f.tipo in ('requerimento_respondido', 'requerimento_novo');
  assert n = 5, format('mexer num pedido respondido não deveria gerar aviso (%s avisos)', n);

  ---------------------------------------------------------------------------
  -- 6. Configurações: quem vê os avisos novos
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.caio@ejuvv.com"}', true);
  select string_agg(x.tipo, ',') into v_lista from public.minhas_notificacoes() x
   where x.tipo in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'lembrete_meta,podio,requerimento_respondido',
    format('o Caio deveria ver lembrete, pódio e resposta, sem novo requerimento (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.rita@ejuvv.com"}', true);
  select string_agg(x.tipo, ',') into v_lista from public.minhas_notificacoes() x
   where x.tipo in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'lembrete_meta,podio,requerimento_respondido,requerimento_novo',
    format('a Rita deveria ver os quatro (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.dora@ejuvv.com"}', true);
  select string_agg(x.tipo, ',') into v_lista from public.minhas_notificacoes() x
   where x.tipo in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert v_lista = 'requerimento_novo',
    format('a Dora (sem meta, dirige o RH) deveria ver só novo requerimento (%s)', v_lista);

  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.pedro@ejuvv.com"}', true);
  select count(*) into n from public.minhas_notificacoes() x
   where x.tipo in ('lembrete_meta', 'podio', 'requerimento_respondido', 'requerimento_novo');
  assert n = 0, format('o Pedro (presidente que não dirige o RH) não deveria ver nenhum dos quatro (%s)', n);

  -- E dá para desligar um aviso novo.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.req.caio@ejuvv.com"}', true);
  perform public.ligar_notificacao('podio', false);
  select count(*) into n from public.minhas_notificacoes() x where x.tipo = 'podio' and not x.ligada;
  assert n = 1, 'o Caio deveria conseguir desligar o aviso do pódio';

  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);

  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: notificações dos requerimentos passou' as resultado;
