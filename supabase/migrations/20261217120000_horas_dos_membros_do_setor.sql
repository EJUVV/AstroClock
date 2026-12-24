-- =============================================================================
-- AstroClock · horas de cada membro ao abrir um setor no ranking dos setores
-- (seção 12 do regras-de-negocio.md; respondido pelo líder do projeto em 17/12/2026)
-- =============================================================================
-- Migração nova, depois da notificacoes_meta_e_podio. Não edita as anteriores:
-- só cria uma função de leitura (nenhum total fica guardado em tabela).
--
-- Regras:
--   - Ao abrir um setor no ranking dos setores, aparece quanto cada membro do
--     setor somou no mês: os mesmos membros do ranking do mês (ranking_interno),
--     inclusive os dispensados.
--   - Só nome e horas (total e na sede). Não mostra quanto cada um pesou na
--     média nem quem é dispensado; nunca e-mail ou registros.
--   - Ordem do ranking (horas totais, horas na sede, quem chegou primeiro, nome),
--     sem separar os dispensados no fim.
--   - O setor vem pelo nome, sem diferenciar maiúsculas (é o que o
--     ranking_dos_setores devolve). Setor inativo ou que não existe: nada.
--
-- Quem vê: qualquer pessoa logada e ativa (meu_id), de qualquer setor, como no
-- ranking_dos_setores. Sem login, desativado ou sem cadastro: nada.
--
-- Pelo site (supabase.rpc): horas_dos_membros_do_setor. A função de dados e a
-- tela (aba Setores do membro e do RH) ficam para o Guilherme e o Johannes.
-- =============================================================================


create or replace function public.horas_dos_membros_do_setor(p_mes text, p_setor text)
returns table (
  membro_id   uuid,
  nome        text,
  horas_total numeric,
  horas_sede  numeric
)
language sql
stable
security definer
set search_path = ''
as $$
  select r.membro_id, r.nome, r.horas_total, r.horas_sede
  from public.ranking_interno(p_mes) r
  join public.setores st on st.id = r.setor_id
  left join public.ultimo_registro_do_mes(p_mes) u on u.membro_id = r.membro_id
  where st.ativo
    and lower(st.nome) = lower(btrim(p_setor))
    and public.meu_id() is not null
  order by r.horas_total desc, r.horas_sede desc, u.ultimo_fim asc nulls last, r.nome, r.membro_id
$$;


-- Quem chama ---------------------------------------------------------------------
revoke execute on function public.horas_dos_membros_do_setor(text, text) from public, anon;
grant execute on function public.horas_dos_membros_do_setor(text, text) to authenticated;

comment on function public.horas_dos_membros_do_setor(text, text) is
  'Horas de cada membro de um setor ativo no mês (AAAA-MM), inclusive os dispensados, na ordem do ranking. Só nome e horas. Qualquer pessoa logada e ativa, de qualquer setor.';
