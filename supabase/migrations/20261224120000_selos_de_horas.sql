-- =============================================================================
-- AstroClock · selos de horas (seção 12 do regras-de-negocio.md, parte Selos)
-- =============================================================================
-- Migração nova. Só leitura: nenhum total fica guardado em tabela.
-- Os selos são de 50, 100, 200 e 400 horas totais (sede + online), contadas desde
-- a entrada na EJUVV (não zeram na virada do ano). Mesmos registros do cálculo da
-- semana (horas_da_semana, B9): encerrados, não cancelados e fora de revisão.
--
-- selos_dos_membros(): todos os membros ativos, com o selo atual (0 = ainda sem
-- selo; senão 50, 100, 200 ou 400). Qualquer pessoa logada e ativa vê os selos
-- (são visíveis para todos). As horas totais exatas só vêm para quem já pode ver
-- os registros da pessoa: ela mesma, ve_tudo() (RH e presidência) e quem dirige o
-- setor dela (igual ao ajuste_da_semana); para os outros, horas_total = null.
-- Os nomes dos títulos e as cores ficam só na tela. Pelo site: selosDosMembros
-- (selos.ts).
-- =============================================================================

create or replace function public.selos_dos_membros()
returns table (membro_id uuid, horas_total numeric, selo int)
language sql
stable
security definer
set search_path = ''
as $$
  with eu as (
    select public.meu_id() as id, public.ve_tudo() as tudo
  ),
  horas as (
    select m.id as membro_id, m.setor_id,
           coalesce(sum(extract(epoch from r.fim - r.inicio)) / 3600, 0) as total
    from public.membros m
    left join public.registros r
      on r.membro_id = m.id
     and r.fim is not null
     and not r.cancelado
     and not r.precisa_revisao
    where m.ativo
    group by m.id, m.setor_id
  )
  select h.membro_id,
         case when h.membro_id = eu.id
                or eu.tudo
                or h.setor_id in (select public.setores_que_dirijo())
              then round(h.total, 2) end,
         case when h.total >= 400 then 400
              when h.total >= 200 then 200
              when h.total >= 100 then 100
              when h.total >= 50  then 50
              else 0 end
  from horas h
  cross join eu
  where eu.id is not null
$$;

revoke execute on function public.selos_dos_membros() from public, anon;
grant execute on function public.selos_dos_membros() to authenticated;

comment on function public.selos_dos_membros() is
  'Selo (0, 50, 100, 200 ou 400) de cada membro ativo, para qualquer pessoa logada e ativa. horas_total (de sempre) só para a própria pessoa, o RH, a presidência e quem dirige o setor; senão null.';
