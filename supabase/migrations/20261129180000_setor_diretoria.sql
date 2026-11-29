-- =============================================================================
-- AstroClock · setor "Diretoria" (decidido pelo líder do projeto em 29/11/2026)
-- (seção 6 do regras-de-negocio.md)
-- =============================================================================
-- Todo membro pertence a um setor (setor_id é obrigatório). O presidente e os
-- diretores que só ocupam cargos (por exemplo, quem acumula diretorias vagas)
-- pertencem ao setor "Diretoria". O cargo continua vindo do perfil e das
-- diretorias: "Diretoria" é só o lugar onde a pessoa fica.
--
-- Regras:
--   1. setores.eh_diretoria marca o setor (no máximo um; não pode ser também o
--      setor RH). Pelo site ninguém marca nem desmarca (como o eh_rh).
--   2. Só diretor_setor, diretor_rh e presidente pertencem a ele. Vale também
--      no SQL Editor: para rebaixar alguém da Diretoria, mude o setor antes.
--   3. Ninguém dirige o setor Diretoria: atribuir_diretoria recusa e
--      situacao_dos_setores não o mostra (ele nunca aparece como "vago").
--   4. Ranking dos setores e contas por setor: ele já fica de fora sozinho,
--      porque só conta quem tem meta (membro e rh), e ninguém com meta fica nele.
--   5. A migração cria o setor "Diretoria" se ele ainda não existe (no
--      horas-dev e no horas-prod).
--
-- Erros das regras com errcode P0002: o site (erroDoBanco) mostra a mensagem.
-- Rodar de novo não muda nada.
-- =============================================================================


-- 1. setores.eh_diretoria ------------------------------------------------------------

alter table public.setores
  add column if not exists eh_diretoria boolean not null default false;

create unique index if not exists setores_uma_diretoria
  on public.setores (eh_diretoria)
  where eh_diretoria;

alter table public.setores drop constraint if exists setores_rh_nao_e_diretoria;
alter table public.setores
  add constraint setores_rh_nao_e_diretoria check (not (eh_rh and eh_diretoria));

comment on column public.setores.eh_diretoria is
  'true no setor Diretoria (no máximo um): onde ficam o presidente e os diretores. Ninguém dirige, fora do ranking.';
comment on index public.setores_uma_diretoria is 'No máximo um setor marcado como Diretoria.';

create or replace function public.setores_eh_diretoria_so_no_banco()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user = 'authenticated'
     and ((tg_op = 'INSERT' and new.eh_diretoria)
          or (tg_op = 'UPDATE' and new.eh_diretoria is distinct from old.eh_diretoria))
  then
    raise exception 'O setor Diretoria só é marcado direto no banco.' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.setores_eh_diretoria_so_no_banco() from public, anon, authenticated;

create or replace trigger setores_eh_diretoria_so_no_banco
  before insert or update on public.setores
  for each row execute function public.setores_eh_diretoria_so_no_banco();

insert into public.setores (nome, eh_diretoria)
select 'Diretoria', true
where not exists (select 1 from public.setores s where s.eh_diretoria or lower(s.nome) = 'diretoria');

update public.setores set eh_diretoria = true
 where lower(nome) = 'diretoria' and not eh_rh
   and not exists (select 1 from public.setores s where s.eh_diretoria);


-- 2. Só diretores e o presidente pertencem à Diretoria ----------------------------------

create or replace function public.membros_diretoria_so_diretores()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.perfil not in ('diretor_setor', 'diretor_rh', 'presidente')
     and exists (select 1 from public.setores s where s.id = new.setor_id and s.eh_diretoria)
  then
    if tg_op = 'UPDATE' and new.setor_id = old.setor_id then
      raise exception 'Quem está no setor Diretoria precisa ser diretor ou presidente. Mude o setor da pessoa antes de mudar o perfil.'
        using errcode = 'P0002';
    end if;
    raise exception 'Só diretores e o presidente ficam no setor Diretoria.' using errcode = 'P0002';
  end if;
  return new;
end;
$$;

revoke all on function public.membros_diretoria_so_diretores() from public, anon, authenticated;

create or replace trigger membros_diretoria_so_diretores
  before insert or update of setor_id, perfil on public.membros
  for each row execute function public.membros_diretoria_so_diretores();


-- 3. Ninguém dirige a Diretoria ---------------------------------------------------------

create or replace function public.situacao_dos_setores()
returns table (
  setor        text,
  eh_rh        boolean,
  diretor_id   uuid,
  diretor_nome text,
  desde        timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select s.nome, s.eh_rh, m.id, m.nome, d.desde
  from public.setores s
  left join public.diretorias d on d.setor_id = s.id
  left join public.membros m on m.id = d.membro_id
  where s.ativo
    and not s.eh_diretoria
    and ((select public.ve_tudo())
         or exists (select 1 from public.setores_que_dirijo()))
  order by s.nome
$$;

comment on function public.situacao_dos_setores() is
  'Setores ativos com o diretor atual (diretor null = vago), sem o setor Diretoria. Só quem tem painel do RH recebe linhas. Usado por situacaoDosSetores().';

create or replace function public.atribuir_diretoria(p_setor text, p_membro_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_eu        uuid := public.meu_id();
  v_setor     uuid;
  v_diretoria boolean;
  v_atual     uuid;
begin
  if not (public.eh_diretor_rh() or public.meu_perfil() is not distinct from 'presidente') then
    raise exception 'Só o diretor do RH e o presidente registram diretorias.' using errcode = '42501';
  end if;

  -- trava o setor: duas atribuições ao mesmo tempo esperam uma pela outra
  select s.id, s.eh_diretoria into v_setor, v_diretoria
  from public.setores s
  where lower(s.nome) = lower(btrim(p_setor))
    and s.ativo
  for update;
  if v_setor is null then
    raise exception 'Setor não encontrado.' using errcode = 'P0002';
  end if;
  if v_diretoria then
    raise exception 'O setor Diretoria não tem diretor.' using errcode = 'P0002';
  end if;

  if not exists (
    select 1 from public.membros m
    where m.id = p_membro_id
      and m.ativo
      and m.perfil in ('diretor_setor', 'diretor_rh', 'presidente')
  ) then
    raise exception 'Só diretores e o presidente dirigem setores.' using errcode = '23514';
  end if;

  select d.membro_id into v_atual from public.diretorias d where d.setor_id = v_setor;
  if v_atual is not distinct from p_membro_id then
    return;   -- já é o diretor
  end if;

  update public.historico_diretorias h
     set fim = now(), encerrado_por = v_eu
   where h.setor_id = v_setor and h.fim is null;

  insert into public.diretorias as d (setor_id, membro_id, desde, registrado_por)
  values (v_setor, p_membro_id, now(), v_eu)
  on conflict (setor_id) do update
    set membro_id = excluded.membro_id,
        desde = excluded.desde,
        registrado_por = excluded.registrado_por;

  insert into public.historico_diretorias (setor_id, membro_id, inicio, registrado_por)
  values (v_setor, p_membro_id, now(), v_eu);
end;
$$;

comment on function public.atribuir_diretoria(text, uuid) is
  'Registra quem dirige o setor (troca o diretor, se houver). Só o diretor do RH e o presidente. O setor Diretoria não tem diretor. Usado por atribuirDiretoria().';

revoke execute on function public.situacao_dos_setores(), public.atribuir_diretoria(text, uuid) from public, anon;
grant  execute on function public.situacao_dos_setores(), public.atribuir_diretoria(text, uuid) to authenticated;

-- Por garantia: se alguma diretoria já apontava para a Diretoria, encerra.
update public.historico_diretorias h
   set fim = now()
  from public.setores s
 where s.id = h.setor_id and s.eh_diretoria and h.fim is null;

delete from public.diretorias d
 using public.setores s
 where s.id = d.setor_id and s.eh_diretoria;
