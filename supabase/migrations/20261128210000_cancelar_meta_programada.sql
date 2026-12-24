-- =============================================================================
-- AstroClock · cancelar meta programada (regras, seção 1 · decisão do Victor 25/11)
-- =============================================================================
-- O diretor do RH cancela uma meta programada por engano, só de semana que
-- ainda não começou. Nada é apagado: a linha fica no histórico com
-- cancelada = true e para de valer.
--
--   1. metas.cancelada (boolean, padrão false). Meta nova sempre nasce valendo.
--   2. lista_de_metas ignora as canceladas: volta a valer a versão anterior da
--      mesma semana ou, se não tiver, a meta anterior. meta_da_semana() (B9) lê
--      a lista_de_metas, então o cálculo da semana já segue a regra.
--   3. cancelar_meta(p_vigente_desde): só o diretor do RH, só semana que ainda
--      não começou. Cancela todas as versões daquela semana e grava na auditoria.
--      Pelo site: supabase.rpc('cancelar_meta', { p_vigente_desde: '2026-12-07' })
--
-- Erros (o front mostra a mensagem):
--   42501  quem chamou não é o diretor do RH
--   23514  semana atual ou passada, ou semana não informada
--   P0002  a semana não tem meta valendo para cancelar
-- =============================================================================


-- 1. metas.cancelada ------------------------------------------------------------

alter table public.metas
  add column if not exists cancelada boolean not null default false;

comment on column public.metas.cancelada is
  'true = cancelada pelo diretor do RH (cancelar_meta). Fica no histórico, mas não vale.';

comment on table public.metas is
  'Histórico de metas semanais. Ninguém altera nem apaga: corrigir = nova versão da mesma semana; desistir = cancelar_meta (só semana que não começou). Vale a de maior vigente_desde <= segunda da semana, sem as canceladas; empate = a mais recente.';

-- Meta nova nasce valendo: nem o site nem o SQL Editor criam meta já cancelada.
-- (o trigger metas_antes_de_gravar, before insert, já existe desde a B7)
create or replace function public.metas_antes_de_gravar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.criado_em := now();
  new.cancelada := false;
  return new;
end;
$$;

revoke all on function public.metas_antes_de_gravar() from public, anon, authenticated;


-- 2. lista_de_metas sem as canceladas ---------------------------------------------
-- O filtro vem antes do distinct on: se só a versão mais nova estiver
-- cancelada, a anterior da mesma semana volta a aparecer.

create or replace view public.lista_de_metas
  with (security_invoker = true)
as
  select distinct on (m.vigente_desde)
         m.id, m.horas_total, m.horas_sede, m.vigente_desde, m.alterado_por, m.criado_em
  from public.metas m
  where not m.cancelada
  order by m.vigente_desde, m.criado_em desc, m.id desc;

comment on view public.lista_de_metas is
  'Metas que valem: sem as canceladas e sem as versões substituídas (uma por vigente_desde, a mais nova).';

revoke all on public.lista_de_metas from anon, authenticated;
grant select on public.lista_de_metas to authenticated;


-- 3. cancelar_meta ------------------------------------------------------------------

create or replace function public.cancelar_meta(p_vigente_desde date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  seg_atual constant date := date_trunc('week', now() at time zone 'America/Sao_Paulo')::date;
  n int;
begin
  if not public.eh_diretor_rh() then
    raise exception 'Só o diretor do RH cancela metas.' using errcode = '42501';
  end if;
  if p_vigente_desde is null then
    raise exception 'Informe a semana da meta.' using errcode = '23514';
  end if;
  if p_vigente_desde <= seg_atual then
    raise exception 'Só dá para cancelar meta de semana que ainda não começou.' using errcode = '23514';
  end if;

  -- todas as versões da semana; uma linha de auditoria por versão
  with canceladas as (
    update public.metas m
       set cancelada = true
     where m.vigente_desde = p_vigente_desde
       and not m.cancelada
    returning m.*
  )
  insert into public.auditoria (tabela, registro_id, acao, quem, motivo, antes, depois)
  select 'metas', c.id, 'cancelar_meta', public.meu_id(),
         'Meta programada cancelada pelo diretor do RH',
         to_jsonb(c) || jsonb_build_object('cancelada', false),
         to_jsonb(c)
  from canceladas c;

  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'Não tem meta programada para essa semana.' using errcode = 'P0002';
  end if;
end;
$$;

comment on function public.cancelar_meta(date) is
  'Diretor do RH cancela a meta de uma semana que ainda não começou (todas as versões). Nada é apagado; grava na auditoria. Pelo site: rpc(''cancelar_meta'', { p_vigente_desde }).';

revoke all on function public.cancelar_meta(date) from public, anon;
grant execute on function public.cancelar_meta(date) to authenticated;

comment on table public.auditoria is
  'O que o RH fez em registro de outro membro (criar, editar, cancelar, revisar cronômetro) e as metas canceladas, com motivo. Só funções do banco gravam.';
