-- =============================================================================
-- AstroClock · notificações, parte 3: requerimentos (avisos 8 e 9) e os avisos
-- novos em Configurações (seção 16 do regras-de-negocio.md; desenho em
-- docs/superpowers/specs/2026-11-30-notificacoes-design.md, "Parte 3").
-- =============================================================================
-- 8: "Novo requerimento de Bernardo" para o perfil rh e quem dirige o RH, menos
--    quem pediu. Nunca leva o motivo nem o anexo (pode ser dado de saúde).
-- 9: "Seu requerimento foi aprovado" / "...reprovado: <motivo da resposta>"
--    para quem pediu, quando a situação deixa de ser pendente.
-- minhas_notificacoes passa a devolver lembrete_meta, podio e
-- requerimento_respondido para quem tem meta e requerimento_novo para quem
-- recebe o aviso 8. Os avisos 6 e 7 saem na migração seguinte.
-- =============================================================================


-- 1. Gatilho dos requerimentos ---------------------------------------------------

create or replace function public.requerimentos_avisar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_nome   text;
  v_motivo text;
  v_entrou boolean := false;
  r        record;
begin
  if tg_op = 'INSERT' then
    select split_part(btrim(m.nome), ' ', 1) into v_nome
      from public.membros m where m.id = new.membro_id;

    for r in
      select m.id from public.membros m
       where m.ativo
         and m.id <> new.membro_id
         and (m.perfil = 'rh' or public.dirige_rh(m.id))
    loop
      if public.enfileirar_notificacao(
           r.id, 'requerimento_novo', 'Novo requerimento',
           'Novo requerimento de ' || v_nome,
           '/rh/requerimentos', 'requerimento_novo:' || new.id) then
        v_entrou := true;
      end if;
    end loop;

  elsif old.situacao = 'pendente' and new.situacao <> 'pendente' then
    if new.situacao = 'aprovado' then
      v_motivo := null;
    else
      v_motivo := btrim(coalesce(new.motivo_resposta, ''));
      if char_length(v_motivo) > 120 then
        v_motivo := left(v_motivo, 120) || '…';
      end if;
    end if;

    v_entrou := public.enfileirar_notificacao(
      new.membro_id, 'requerimento_respondido', 'Requerimento respondido',
      case when new.situacao = 'aprovado' then 'Seu requerimento foi aprovado'
           else 'Seu requerimento foi reprovado: ' || v_motivo end,
      '/membro/requerimentos', 'requerimento_respondido:' || new.id);
  end if;

  if v_entrou then
    perform public.chamar_envio();
  end if;
  return null;
end;
$$;
comment on function public.requerimentos_avisar() is
  'Gatilho. Novo requerimento: avisa o rh e quem dirige o RH (menos quem pediu), sem o motivo. Respondido: avisa quem pediu.';

drop trigger if exists requerimentos_avisar on public.requerimentos;
create trigger requerimentos_avisar
  after insert or update of situacao on public.requerimentos
  for each row execute function public.requerimentos_avisar();


-- 2. Os avisos que cada pessoa pode receber ---------------------------------------

create or replace function public.minhas_notificacoes()
returns table (tipo text, ligada boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with eu as (
    select m.id, m.perfil,
           public.perfil_tem_meta(m.perfil) as tem_meta,
           (m.perfil in ('rh', 'presidente') or public.dirige_rh(m.id)) as revisa,
           (m.perfil = 'rh' or public.dirige_rh(m.id)) as recebe_pedidos
      from public.membros m
     where m.id = public.meu_id()
  )
  select t.tipo,
         not exists (select 1 from public.notificacoes_desligadas d
                      where d.membro_id = eu.id and d.tipo = t.tipo)
  from eu
  cross join (values
    (1,  'todas',                   true),
    (2,  'sede_aberta',             true),
    (3,  'sede_fechada',            true),
    (4,  'sede_vazia',              true),
    (5,  'cronometro_ligado',       false),
    (6,  'cronometro_limite',       false),
    (7,  'lembrete_meta',           false),
    (8,  'podio',                   false),
    (9,  'requerimento_respondido', false),
    (10, 'requerimento_novo',       false),
    (11, 'cronometro_revisao',      false)
  ) as t (ordem, tipo, todos)
  where t.todos
     or (t.tipo in ('cronometro_ligado', 'cronometro_limite', 'lembrete_meta', 'podio',
                    'requerimento_respondido') and eu.tem_meta)
     or (t.tipo = 'requerimento_novo' and eu.recebe_pedidos)
     or (t.tipo = 'cronometro_revisao' and eu.revisa)
  order by t.ordem
$$;
comment on function public.minhas_notificacoes() is
  'Os avisos que quem chama pode receber (e ligar e desligar), e se estão ligados. ''todas'' = o botão geral.';


-- 3. Quem chama ----------------------------------------------------------------------

revoke execute on function public.requerimentos_avisar() from public, anon, authenticated;
