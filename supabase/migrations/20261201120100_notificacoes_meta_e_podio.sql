-- =============================================================================
-- AstroClock · notificações, parte 3: lembrete de meta (aviso 6) e entrada no
-- pódio (aviso 7) (seção 16 do regras-de-negocio.md; desenho em
-- docs/superpowers/specs/2026-11-30-notificacoes-design.md, "Parte 3").
-- =============================================================================
-- Os dois saem pela tarefa enviar-notificacoes (a cada 5 minutos), dentro de
-- avisos_com_horario(). Cada um tem o "agora" como parâmetro para os testes
-- simularem o dia e a hora.
-- Rodando pelo pg_cron não há meu_id(): o cálculo usa ajuste_da_semana_interno,
-- nunca ajuste_da_semana nem progresso_de_membro.
-- =============================================================================


-- 1. Horas que faltam, para cima, em meia hora ---------------------------------------

create or replace function public.horas_que_faltam(p_horas numeric)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when q = 0 then '0h'
              when q < 1 then '30min'
              else floor(q)::int || 'h' || case when q > floor(q) then '30' else '' end
         end
  from (select ceil(greatest(p_horas, 0) * 2) / 2.0 as q) x
$$;
comment on function public.horas_que_faltam(numeric) is
  'Interna. Horas que faltam arredondadas para cima em meia hora: 3h, 1h30, 30min.';


-- 2. Aviso 6: lembrete de meta, quinta 17h e domingo 10h ------------------------------

create or replace function public.avisos_de_meta(p_agora timestamptz default now())
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_local timestamp := p_agora at time zone 'America/Sao_Paulo';
  v_dia   text;
  v_seg   date;
  v_total numeric;
  v_sede  numeric;
  v_falta_total numeric;
  v_falta_sede  numeric;
  r record;
begin
  if extract(isodow from v_local) = 4 and extract(hour from v_local) >= 17 then
    v_dia := 'quinta';
  elsif extract(isodow from v_local) = 7 and extract(hour from v_local) >= 10 then
    v_dia := 'domingo';
  else
    return;
  end if;

  v_seg := public.segunda_da_semana(v_local::date);
  select mt.horas_total, mt.horas_sede into v_total, v_sede from public.meta_da_semana(v_seg) mt;
  if v_total is null then
    return;   -- semana sem meta
  end if;

  for r in
    select m.id, aj.so_remoto,
           coalesce(h.horas_total, 0) as feitas_total,
           coalesce(h.horas_sede, 0)  as feitas_sede
      from public.membros m
      cross join lateral public.ajuste_da_semana_interno(m.id, v_seg) aj
      left join public.horas_da_semana(v_seg) h on h.membro_id = m.id
     where public.elegivel_na_semana(m.perfil, m.ativo, m.data_entrada, v_seg)
       and not aj.dispensada
  loop
    v_falta_total := greatest(v_total - r.feitas_total, 0);
    v_falta_sede  := greatest(case when r.so_remoto then 0 else v_sede end - r.feitas_sede, 0);
    continue when v_falta_total = 0 and v_falta_sede = 0;   -- cumpriu

    perform public.enfileirar_notificacao(
      r.id, 'lembrete_meta', 'Meta da semana',
      case
        when v_falta_total > 0 and v_falta_sede > 0 then
          'Faltam ' || public.horas_que_faltam(v_falta_total) || ' no total e '
                    || public.horas_que_faltam(v_falta_sede) || ' na sede para a meta da semana'
        when v_falta_sede > 0 then
          'Faltam ' || public.horas_que_faltam(v_falta_sede) || ' na sede para a meta da semana'
        else
          'Faltam ' || public.horas_que_faltam(v_falta_total) || ' no total para a meta da semana'
      end,
      '/membro', 'lembrete_meta:' || v_seg || ':' || v_dia);
  end loop;
end;
$$;
comment on function public.avisos_de_meta(timestamptz) is
  'Interna. Lembrete de meta (aviso 6) a partir de quinta 17h e de domingo 10h (Brasília), para quem tem meta na semana, não foi dispensado e não cumpriu.';


-- 3. Aviso 7: entrada no pódio, das 8h às 22h, a partir da 2ª semana do mês -----------

create or replace function public.avisos_de_podio(p_agora timestamptz default now())
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_local timestamp := p_agora at time zone 'America/Sao_Paulo';
  v_seg   date := public.segunda_da_semana((p_agora at time zone 'America/Sao_Paulo')::date);
  v_mes   text;
  r record;
begin
  if extract(hour from v_local) < 8 or extract(hour from v_local) >= 22 then
    return;   -- não avisa de madrugada: espera as 8h
  end if;
  if extract(day from v_seg) < 8 then
    return;   -- 1ª semana do mês (a semana conta no mês da segunda-feira)
  end if;

  v_mes := to_char(v_seg, 'YYYY-MM');
  for r in
    select k.membro_id, k.posicao_ej, k.posicao_setor
      from public.ranking_interno(v_mes) k
     where k.horas_total > 0 and not k.dispensado   -- como no podio_do_mes
       and (k.posicao_ej <= 5 or k.posicao_setor <= 3)
  loop
    if r.posicao_ej <= 5 then
      perform public.enfileirar_notificacao(
        r.membro_id, 'podio', 'Pódio', 'Você entrou no pódio da EJ (' || r.posicao_ej || 'º)',
        '/membro/ranking', 'podio:' || v_mes || ':ej');
    end if;
    if r.posicao_setor <= 3 then
      perform public.enfileirar_notificacao(
        r.membro_id, 'podio', 'Pódio', 'Você entrou no pódio do setor (' || r.posicao_setor || 'º)',
        '/membro/ranking', 'podio:' || v_mes || ':setor');
    end if;
  end loop;
end;
$$;
comment on function public.avisos_de_podio(timestamptz) is
  'Interna. Entrada no pódio da EJ (até a 5ª) e do setor (até a 3ª), uma vez por mês para cada pódio, das 8h às 22h e a partir da 2ª semana do mês.';

-- 4. avisos_com_horario passa a chamar os dois ------------------------------------------
-- (cópia da 20261130230100_notificacoes_sede_vazia, com os avisos 6 e 7 no fim)

create or replace function public.avisos_com_horario()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  s record;
begin
  for r in
    select g.id, g.membro_id, g.inicio
      from public.registros g
      join public.membros m on m.id = g.membro_id
     where g.origem = 'cronometro'
       and g.fim is null
       and not g.cancelado
       and g.inicio <= now() - interval '3 hours'
       and public.perfil_tem_meta(m.perfil)
  loop
    perform public.enfileirar_notificacao(
      r.membro_id, 'cronometro_ligado', 'Cronômetro ligado há 3h',
      'Desde ' || to_char(r.inicio at time zone 'America/Sao_Paulo', 'HH24:MI'),
      '/membro', 'cronometro_ligado:' || r.id || ':3h');

    if r.inicio <= now() - (public.limite_do_cronometro() - interval '1 hour') then
      perform public.enfileirar_notificacao(
        r.membro_id, 'cronometro_limite', 'Cronômetro perto do limite',
        'Seu cronômetro para sozinho em 1h',
        '/membro', 'cronometro_limite:' || r.id || ':1h');
    end if;
  end loop;

  -- Aviso 3: sede aberta hoje e vazia há 2h ou mais.
  for s in
    select a.id, a.aberta_por, m.perfil, v.vazia_desde,
           2 * floor(extract(epoch from now() - v.vazia_desde) / 7200)::int as horas
      from public.aberturas_sede a
      join public.membros m on m.id = a.aberta_por
      cross join lateral (
        -- greatest ignora o null: sem presença depois da abertura, vale a abertura
        select greatest(a.aberta_em, max(p.saida)) as vazia_desde
          from public.presenca_sede p
         where p.entrada >= a.aberta_em
      ) v
     where a.fechada_em is null
       and a.aberta_em >= public.inicio_de_hoje()
       and not exists (
         select 1 from public.presenca_sede p
           join public.membros x on x.id = p.membro_id
          where p.saida is null
            and p.entrada >= public.inicio_de_hoje()
            and x.ativo)
       and v.vazia_desde <= now() - interval '2 hours'
  loop
    perform public.enfileirar_notificacao(
      s.aberta_por, 'sede_vazia', 'Sede vazia',
      'A sede está aberta e ninguém marcou presença há ' || s.horas || 'h',
      case when s.perfil = 'membro' then '/membro/sede' else '/rh/sede' end,
      'sede_vazia:' || s.id || ':' || extract(epoch from s.vazia_desde)::bigint || ':' || s.horas);
  end loop;
  -- Avisos 6 e 7.
  perform public.avisos_de_meta();
  perform public.avisos_de_podio();
  -- Não chama o envio: a tarefa roda chamar_envio_se_pendente logo depois.
end;
$$;
comment on function public.avisos_com_horario() is
  'Interna. Põe na fila os avisos com horário (cronômetro ligado há 3h; 1h antes do limite; sede vazia há 2h, 4h...; lembrete de meta; entrada no pódio). Roda pela tarefa enviar-notificacoes a cada 5 minutos.';


-- 5. Quem chama ----------------------------------------------------------------------

revoke execute on function
  public.horas_que_faltam(numeric),
  public.avisos_de_meta(timestamptz),
  public.avisos_de_podio(timestamptz),
  public.avisos_com_horario()
from public, anon, authenticated;
