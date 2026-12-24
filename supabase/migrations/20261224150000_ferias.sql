-- =============================================================================
-- AstroClock · férias (seção 1 do regras-de-negocio.md, "Férias")
-- =============================================================================
-- O diretor do RH cadastra as datas de início e fim de cada período de férias.
-- Vale para todos. Toda semana que o período toca, mesmo em parte, fica com a
-- meta de férias: 5h no total e nenhuma exigência na sede.
--
--   1. ferias: os períodos. Todo membro ativo lê; só as funções gravam. Nada é
--      apagado: cancelar marca cancelada = true. Dois períodos que valem não
--      podem se sobrepor.
--   2. semana_de_ferias(p_semana): a semana é de férias?
--   3. meta_da_semana (B9): mesma assinatura; na semana de férias devolve 5h e
--      0h. Tudo que calcula a semana lê dela (progresso, resumo, percentual,
--      lembrete de meta e ranking), então segue a regra sem mudar.
--   4. cadastrar_ferias, mudar_fim_das_ferias e cancelar_ferias: só o diretor do
--      RH. Igual às metas: a semana atual e as passadas nunca mudam.
--
-- Erros (o front mostra a mensagem):
--   42501  quem chamou não é o diretor do RH
--   23514  datas inválidas, semana que já começou ou período sobreposto
--   P0002  as férias não existem ou já foram canceladas
-- =============================================================================


-- 1. ferias ----------------------------------------------------------------------

create table public.ferias (
  id          uuid primary key default gen_random_uuid(),
  data_inicio date not null,
  data_fim    date not null,
  cancelada   boolean not null default false,
  criado_por  uuid references public.membros (id),
  criado_em   timestamptz not null default now(),

  constraint ferias_datas check (data_fim >= data_inicio),
  constraint ferias_sem_sobreposicao exclude using gist (
    daterange(data_inicio, data_fim, '[]') with &&
  ) where (not cancelada)
);

comment on table public.ferias is
  'Períodos de férias da EJ (valem para todos). Só cadastrar_ferias, mudar_fim_das_ferias e cancelar_ferias gravam. Nunca apagar: cancelar.';

alter table public.ferias enable row level security;

create policy "ferias: membro ativo lê"
  on public.ferias
  for select
  to authenticated
  using ((select public.meu_id()) is not null);

revoke all on public.ferias from anon, authenticated;
grant select on public.ferias to authenticated;


-- 2. semana_de_ferias -------------------------------------------------------------

create or replace function public.semana_de_ferias(p_semana date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from public.ferias f
    where not f.cancelada
      and f.data_inicio <= public.segunda_da_semana(p_semana) + 6
      and f.data_fim    >= public.segunda_da_semana(p_semana)
  )
$$;

comment on function public.semana_de_ferias(date) is
  'true = algum período de férias que vale toca a semana (mesmo em parte).';

revoke all on function public.semana_de_ferias(date) from public, anon;
grant execute on function public.semana_de_ferias(date) to authenticated;


-- 3. meta_da_semana com as férias ----------------------------------------------------
-- Semana antes da primeira meta continua sem meta (null nas duas).

create or replace function public.meta_da_semana(p_semana date)
returns table (horas_total numeric, horas_sede numeric)
language sql
stable
set search_path = ''
as $$
  select case when m.horas_total is not null and f.ferias then 5::numeric else m.horas_total end,
         case when m.horas_total is not null and f.ferias then 0::numeric else m.horas_sede end
  from (select public.segunda_da_semana(p_semana) as seg) s
  cross join lateral (select public.semana_de_ferias(s.seg) as ferias) f
  left join lateral (
    select l.horas_total, l.horas_sede
    from public.lista_de_metas l
    where l.vigente_desde <= s.seg
    order by l.vigente_desde desc
    limit 1
  ) m on true
$$;

comment on function public.meta_da_semana(date) is
  'Meta que vale na semana: 5h no total e 0h na sede nas férias; senão, a meta vigente. null nas duas = antes da primeira meta.';


-- 4. Funções do diretor do RH -----------------------------------------------------------

create or replace function public.cadastrar_ferias(p_inicio date, p_fim date)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  seg_atual constant date := public.segunda_da_semana((now() at time zone 'America/Sao_Paulo')::date);
  v_id uuid;
begin
  if not public.eh_diretor_rh() then
    raise exception 'Só o diretor do RH cadastra as férias.' using errcode = '42501';
  end if;
  if p_inicio is null or p_fim is null then
    raise exception 'Informe o início e o fim das férias.' using errcode = '23514';
  end if;
  if p_fim < p_inicio then
    raise exception 'O fim das férias não pode ser antes do início.' using errcode = '23514';
  end if;
  if public.segunda_da_semana(p_inicio) <= seg_atual then
    raise exception 'As férias só podem começar a partir da semana que vem.' using errcode = '23514';
  end if;

  insert into public.ferias (data_inicio, data_fim, criado_por)
  values (p_inicio, p_fim, public.meu_id())
  returning id into v_id;
  return v_id;
exception when exclusion_violation then
  raise exception 'Já existem férias cadastradas nessas datas.' using errcode = '23514';
end;
$$;

comment on function public.cadastrar_ferias(date, date) is
  'Diretor do RH cadastra um período de férias, a partir da semana seguinte. Devolve o id.';


create or replace function public.mudar_fim_das_ferias(p_id uuid, p_fim date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  seg_atual constant date := public.segunda_da_semana((now() at time zone 'America/Sao_Paulo')::date);
  v_antes  public.ferias%rowtype;
  v_depois public.ferias%rowtype;
begin
  if not public.eh_diretor_rh() then
    raise exception 'Só o diretor do RH altera as férias.' using errcode = '42501';
  end if;
  select * into v_antes from public.ferias f where f.id = p_id and not f.cancelada for update;
  if not found then
    raise exception 'Férias não encontradas.' using errcode = 'P0002';
  end if;
  if p_fim is null or p_fim < v_antes.data_inicio then
    raise exception 'O fim das férias não pode ser antes do início.' using errcode = '23514';
  end if;
  -- as semanas que mudam são as que ficam depois do menor dos dois fins
  if public.segunda_da_semana(least(p_fim, v_antes.data_fim)) < seg_atual then
    raise exception 'As semanas que já começaram não mudam: escolha um fim a partir desta semana.' using errcode = '23514';
  end if;

  update public.ferias f set data_fim = p_fim where f.id = p_id returning f.* into v_depois;
  insert into public.auditoria (tabela, registro_id, acao, quem, motivo, antes, depois)
  values ('ferias', p_id, 'mudar_fim_das_ferias', public.meu_id(),
          'Fim das férias alterado pelo diretor do RH', to_jsonb(v_antes), to_jsonb(v_depois));
exception when exclusion_violation then
  raise exception 'Já existem férias cadastradas nessas datas.' using errcode = '23514';
end;
$$;

comment on function public.mudar_fim_das_ferias(uuid, date) is
  'Diretor do RH muda o fim das férias, sem mexer em semana que já começou. Grava na auditoria.';


create or replace function public.cancelar_ferias(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  seg_atual constant date := public.segunda_da_semana((now() at time zone 'America/Sao_Paulo')::date);
  v_antes public.ferias%rowtype;
begin
  if not public.eh_diretor_rh() then
    raise exception 'Só o diretor do RH cancela as férias.' using errcode = '42501';
  end if;
  select * into v_antes from public.ferias f where f.id = p_id and not f.cancelada for update;
  if not found then
    raise exception 'Férias não encontradas.' using errcode = 'P0002';
  end if;
  if public.segunda_da_semana(v_antes.data_inicio) <= seg_atual then
    raise exception 'Estas férias já começaram: mude a data do fim.' using errcode = '23514';
  end if;

  update public.ferias f set cancelada = true where f.id = p_id;
  insert into public.auditoria (tabela, registro_id, acao, quem, motivo, antes, depois)
  values ('ferias', p_id, 'cancelar_ferias', public.meu_id(),
          'Férias canceladas pelo diretor do RH', to_jsonb(v_antes),
          to_jsonb(v_antes) || jsonb_build_object('cancelada', true));
end;
$$;

comment on function public.cancelar_ferias(uuid) is
  'Diretor do RH cancela férias que ainda não começaram. Nada é apagado; grava na auditoria.';

revoke all on function
  public.cadastrar_ferias(date, date),
  public.mudar_fim_das_ferias(uuid, date),
  public.cancelar_ferias(uuid)
from public, anon;
grant execute on function
  public.cadastrar_ferias(date, date),
  public.mudar_fim_das_ferias(uuid, date),
  public.cancelar_ferias(uuid)
to authenticated;

comment on table public.auditoria is
  'O que o RH fez em registro de outro membro (criar, editar, cancelar, revisar cronômetro), as metas canceladas e as férias alteradas ou canceladas, com motivo. Só funções do banco gravam.';
