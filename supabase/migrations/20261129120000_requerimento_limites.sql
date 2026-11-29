-- =============================================================================
-- AstroClock · requerimento: limite de datas e nome do anexo apagado
-- (seção 7 do regras-de-negocio.md; decisões do líder do projeto em 29/11/2026)
-- =============================================================================
-- 1. Limite de datas no pedido feito pelo site: o início pode ser até 30 dias
--    antes de hoje e o fim até 90 dias depois de hoje (horário de Brasília).
--    Os números são iguais aos de src/compartilhado/regras-requerimento.ts.
--    O SQL Editor e as funções do banco rodam como dono e não passam aqui
--    (mesmo jeito do registros_regras_do_site).
-- 2. Quando o arquivo do anexo é apagado, o nome original também é apagado:
--    o nome do arquivo pode ter dado de saúde (ex.: "atestado-psiquiatra.pdf")
--    e o site já não mostra o nome depois que o arquivo some. Os nomes que já
--    ficaram guardados são limpos aqui.
--
-- Erros das regras com errcode P0002: o site (erroDoBanco) mostra a mensagem.
-- Rodar de novo não muda nada.
-- =============================================================================


-- 1. Limite de datas -------------------------------------------------------------------

create or replace function public.requerimentos_limite_de_datas()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  hoje constant date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if new.data_inicio < hoje - 30 then
    raise exception 'O início pode ser no máximo 30 dias atrás' using errcode = 'P0002';
  end if;
  if new.data_fim > hoje + 90 then
    raise exception 'O fim pode ser no máximo 90 dias à frente. Para uma ausência maior, envie outro pedido depois.'
      using errcode = 'P0002';
  end if;

  return new;
end;
$$;

comment on function public.requerimentos_limite_de_datas() is
  'Pedido feito pelo site: início até 30 dias atrás e fim até 90 dias à frente (horário de Brasília).';

drop trigger if exists requerimentos_limite_de_datas on public.requerimentos;
create trigger requerimentos_limite_de_datas
  before insert on public.requerimentos
  for each row execute function public.requerimentos_limite_de_datas();


-- 2. Nome do anexo some junto com o arquivo -----------------------------------------------

create or replace function public.anexo_apagado(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req public.requerimentos%rowtype;
begin
  if not public.ve_tudo() then
    raise exception 'Só o RH apaga anexos de requerimentos.' using errcode = 'P0002';
  end if;

  select * into v_req from public.requerimentos r where r.id = p_id for update;
  if not found then
    raise exception 'Requerimento não encontrado.' using errcode = 'P0002';
  end if;

  if not public.anexo_deve_sumir(v_req.situacao, v_req.respondido_em) then
    raise exception 'O anexo deste requerimento ainda não pode ser apagado.' using errcode = 'P0002';
  end if;

  update public.requerimentos r
     set anexo_caminho = null,
         anexo_nome    = null
   where r.id = p_id
     and (r.anexo_caminho is not null or r.anexo_nome is not null);
end;
$$;

comment on function public.anexo_apagado(uuid) is
  'Marca que o arquivo do anexo foi apagado (limpa anexo_caminho e anexo_nome). Só quem vê tudo, só se o anexo deve sumir.';

comment on column public.requerimentos.anexo_nome is
  'Nome original do anexo. Apagado junto com o arquivo (o nome pode ter dado de saúde).';

-- Nomes que ficaram guardados de anexos já apagados.
update public.requerimentos
   set anexo_nome = null
 where anexo_caminho is null
   and anexo_nome is not null;
