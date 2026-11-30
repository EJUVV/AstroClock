-- =============================================================================
-- AstroClock · sede aberta ou fechada
-- (seção 13 do regras-de-negocio.md; decidido pelo líder do projeto em 30/11/2026;
-- desenho em docs/superpowers/specs/2026-11-30-sede-aberta-design.md)
-- =============================================================================
-- Migração nova, depois da presenca_sede. Separa o estado da sede (aberta ou
-- fechada, por quem e quando) da presença das pessoas.
--
-- Regras:
--   - Qualquer pessoa cadastrada e ativa abre ("Abri a sede") e fecha ("Fechei a
--     sede"). Quem abre já fica presente. Só uma abertura por vez.
--   - Fechar tira da presença todos que estavam marcados. Dá para fechar sem estar
--     marcado.
--   - "Estou na sede" só com a sede aberta.
--   - "Saí da sede" diz se era a última pessoa (o site pergunta se ela trancou).
--   - Sede esquecida aberta fecha sozinha na meia-noite seguinte (Brasília), pela
--     tarefa que já fecha as presenças esquecidas. As leituras já ignoram abertura
--     de dia anterior.
--   - A tabela não é lida direto: tudo pelas funções. Nada é apagado.
-- Erros das regras com errcode P0002 (o site mostra a mensagem).
-- Pelo site (presenca.ts): situacao_da_sede, abrir_sede, fechar_sede,
-- marcar_na_sede, desmarcar_na_sede.
-- =============================================================================


-- 1. Tabela -------------------------------------------------------------------------

create table public.aberturas_sede (
  id          uuid primary key default gen_random_uuid(),
  aberta_por  uuid not null references public.membros (id),
  aberta_em   timestamptz not null default now(),
  fechada_por uuid references public.membros (id),   -- null = fechou sozinha
  fechada_em  timestamptz,                           -- null = aberta
  constraint aberturas_sede_fecha_depois check (fechada_em is null or fechada_em >= aberta_em)
);

comment on table public.aberturas_sede is
  'Cada abertura da sede: quem abriu e quando, quem fechou e quando. fechada_em null = aberta. Lida só pelas funções.';

-- Só uma abertura em andamento por vez.
create unique index aberturas_sede_uma_aberta on public.aberturas_sede ((true)) where fechada_em is null;

alter table public.aberturas_sede enable row level security;
revoke all on table public.aberturas_sede from public, anon, authenticated;


-- 2. Fecha o que ficou de dias anteriores (interna) ---------------------------------
-- Aberturas e presenças de dias anteriores fecham na meia-noite seguinte à entrada.

create or replace function public.encerrar_presencas_de_ontem()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
  a integer;
begin
  update public.presenca_sede
     set saida = (((entrada at time zone 'America/Sao_Paulo')::date + 1)::timestamp at time zone 'America/Sao_Paulo')
   where saida is null
     and entrada < public.inicio_de_hoje();
  get diagnostics n = row_count;

  update public.aberturas_sede
     set fechada_em = (((aberta_em at time zone 'America/Sao_Paulo')::date + 1)::timestamp at time zone 'America/Sao_Paulo')
   where fechada_em is null
     and aberta_em < public.inicio_de_hoje();
  get diagnostics a = row_count;

  return n + a;
end;
$$;

comment on function public.encerrar_presencas_de_ontem() is
  'Fecha as presenças e as aberturas da sede de dias anteriores na meia-noite seguinte (Brasília). Roda pelo pg_cron a cada 10 minutos.';


-- 3. situacaoDaSede(): a última abertura, com nomes ---------------------------------

create or replace function public.situacao_da_sede()
returns table (
  aberta           boolean,
  aberta_por_nome  text,
  aberta_em        timestamptz,
  fechada_por_nome text,
  fechada_em       timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(u.fechada_em is null and u.aberta_em >= public.inicio_de_hoje(), false),
         ma.nome,
         u.aberta_em,
         mf.nome,
         -- abertura esquecida de dia anterior: fechou (ou vai fechar) na meia-noite seguinte
         coalesce(u.fechada_em,
                  case when u.aberta_em < public.inicio_de_hoje()
                       then (((u.aberta_em at time zone 'America/Sao_Paulo')::date + 1)::timestamp at time zone 'America/Sao_Paulo')
                  end)
  from (select 1) x
  left join lateral (
    -- a aberta (se houver) vem primeiro; senão, a mais recente
    select a.* from public.aberturas_sede a order by (a.fechada_em is null) desc, a.aberta_em desc limit 1
  ) u on true
  left join public.membros ma on ma.id = u.aberta_por
  left join public.membros mf on mf.id = u.fechada_por
  where public.meu_id() is not null
$$;


-- 4. abrirSede() / fecharSede() -----------------------------------------------------

create or replace function public.abrir_sede()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
  q  record;
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  perform public.encerrar_presencas_de_ontem();

  select m.nome, a.aberta_em into q
    from public.aberturas_sede a join public.membros m on m.id = a.aberta_por
   where a.fechada_em is null;
  if found then
    raise exception 'A sede já está aberta (por % às %)', q.nome,
      to_char(q.aberta_em at time zone 'America/Sao_Paulo', 'HH24:MI') using errcode = 'P0002';
  end if;

  begin
    insert into public.aberturas_sede (aberta_por) values (eu);
  exception when unique_violation then
    -- outra pessoa abriu no mesmo instante
    select m.nome, a.aberta_em into q
      from public.aberturas_sede a join public.membros m on m.id = a.aberta_por
     where a.fechada_em is null;
    raise exception 'A sede já está aberta (por % às %)', q.nome,
      to_char(q.aberta_em at time zone 'America/Sao_Paulo', 'HH24:MI') using errcode = 'P0002';
  end;

  -- Quem abre já fica presente (se ainda não estava).
  if not exists (select 1 from public.presenca_sede p where p.membro_id = eu and p.saida is null) then
    insert into public.presenca_sede (membro_id) values (eu);
  end if;
end;
$$;

create or replace function public.fechar_sede()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
  n  integer;
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  perform public.encerrar_presencas_de_ontem();

  update public.aberturas_sede
     set fechada_em = now(), fechada_por = eu
   where fechada_em is null;
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'A sede já está fechada' using errcode = 'P0002';
  end if;

  -- Sede trancada: ninguém fica marcado.
  update public.presenca_sede set saida = now() where saida is null;
end;
$$;


-- 5. marcarNaSede(): só com a sede aberta ------------------------------------------

create or replace function public.marcar_na_sede()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  -- Trava a abertura: um "Fechei a sede" ao mesmo tempo espera e depois fecha esta
  -- presença também (não sobra ninguém marcado numa sede fechada).
  perform 1 from public.aberturas_sede a
   where a.fechada_em is null and a.aberta_em >= public.inicio_de_hoje()
   for update;
  if not found then
    raise exception 'A sede está fechada' using errcode = 'P0002';
  end if;

  -- Presença esquecida de um dia anterior: fecha na meia-noite seguinte à entrada.
  update public.presenca_sede
     set saida = (((entrada at time zone 'America/Sao_Paulo')::date + 1)::timestamp at time zone 'America/Sao_Paulo')
   where membro_id = eu
     and saida is null
     and entrada < public.inicio_de_hoje();

  insert into public.presenca_sede (membro_id) values (eu);
exception
  when unique_violation then
    raise exception 'Você já está marcado como na sede' using errcode = 'P0002';
end;
$$;


-- 6. desmarcarNaSede(): agora diz se era a última pessoa ---------------------------
-- Muda o retorno (void → boolean): recriada.

drop function public.desmarcar_na_sede();

create function public.desmarcar_na_sede()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu uuid := public.meu_id();
  n  integer;
begin
  if eu is null then
    raise exception 'Você não está logado. Entre novamente.' using errcode = '42501';
  end if;

  update public.presenca_sede
     set saida = now()
   where membro_id = eu
     and saida is null
     and entrada >= public.inicio_de_hoje();
  get diagnostics n = row_count;

  if n = 0 then
    raise exception 'Você não está marcado como na sede' using errcode = 'P0002';
  end if;

  -- true = não sobrou ninguém ativo marcado hoje (o site pergunta se a pessoa trancou).
  return not exists (
    select 1 from public.presenca_sede p
    join public.membros m on m.id = p.membro_id
    where p.saida is null and p.entrada >= public.inicio_de_hoje() and m.ativo
  );
end;
$$;


-- 7. Correção: a função do gatilho da requerimento_limites ficou executável pelo
-- anon (a teste.sql acusa). Gatilho não precisa de execute de ninguém.

revoke execute on function public.requerimentos_limite_de_datas() from public, anon, authenticated;


-- 8. Quem chama ----------------------------------------------------------------------

revoke execute on function
  public.situacao_da_sede(),
  public.abrir_sede(),
  public.fechar_sede(),
  public.desmarcar_na_sede()
from public, anon;

grant execute on function
  public.situacao_da_sede(),
  public.abrir_sede(),
  public.fechar_sede(),
  public.desmarcar_na_sede()
to authenticated;

comment on function public.situacao_da_sede() is
  'Se a sede está aberta hoje, quem abriu e quando, quem fechou e quando (última abertura). Para qualquer pessoa logada e ativa.';
comment on function public.abrir_sede() is 'Abre a sede (quem abre fica presente). Erro se já estiver aberta.';
comment on function public.fechar_sede() is 'Fecha a sede e tira todos da presença. Erro se já estiver fechada.';
comment on function public.marcar_na_sede() is 'Marca quem chama como na sede; só com a sede aberta.';
comment on function public.desmarcar_na_sede() is 'Desmarca quem chama da sede; devolve true se era a última pessoa.';


-- 9. Carga inicial (o horas-prod já está em uso) -------------------------------------
-- Quem já estava marcado hoje quando esta migração rodar estava numa sede aberta: a
-- sede abre em nome de quem chegou primeiro, na hora em que chegou. Sem ninguém
-- marcado, a sede começa fechada.

insert into public.aberturas_sede (aberta_por, aberta_em)
select p.membro_id, p.entrada
from public.presenca_sede p
join public.membros m on m.id = p.membro_id
where p.saida is null
  and p.entrada >= public.inicio_de_hoje()
  and m.ativo
  and not exists (select 1 from public.aberturas_sede a where a.fechada_em is null)
order by p.entrada
limit 1;
