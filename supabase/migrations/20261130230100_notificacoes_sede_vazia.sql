-- =============================================================================
-- AstroClock · notificações, parte 2: sede vazia (aviso 3), limpeza dos avisos
-- de 30 dias e aparelhos de quem é desativado
-- (seções 15 e 16 do regras-de-negocio.md; decidido pelo líder do projeto em
-- 30/11/2026; desenho em docs/superpowers/specs/2026-11-30-notificacoes-design.md,
-- inclusive "Parte 2: decisões de 30/11")
-- =============================================================================
-- Migração nova, depois da notificacoes_cronometro (não muda as anteriores).
--
--   1. avisos_com_horario() ganha o aviso 3 "Sede vazia": a sede aberta hoje,
--      sem ninguém marcado, vazia há 2h ou mais avisa quem abriu; repete a cada
--      2h ("há 2h", "há 4h"...) enquanto continuar vazia. Vazia desde = a última
--      saída das presenças desde a abertura (ou a abertura, se ninguém marcou
--      depois). Alguém entra e sai: a contagem recomeça (chave nova). Os avisos
--      do cronômetro (4 e 5) continuam iguais aos da notificacoes_cronometro.
--   2. limpar_avisos_antigos(): apaga da fila os avisos criados há mais de 30
--      dias, enviados ou não (decidido pelo Victor). Tarefa limpar-notificacoes
--      do pg_cron, todo dia às 03:00 em Brasília.
--   3. Quem é desativado tem os aparelhos apagados na hora (gatilho em membros).
-- Internas: avisos_com_horario, limpar_avisos_antigos e o gatilho
-- membros_apagar_aparelhos.
-- Depende da 20261130230000_notificacoes_cronometro: aplique antes.
-- =============================================================================


-- 0. Guarda: sem a notificacoes_cronometro, para aqui com erro claro -----------------

do $$
begin
  if to_regprocedure('public.avisos_com_horario()') is null then
    raise exception 'Aplique antes a 20261130230000_notificacoes_cronometro (falta a função public.avisos_com_horario()).';
  end if;
end
$$;


-- 1. Avisos com horário (pela tarefa enviar-notificacoes) ---------------------------
-- Cronômetros ligados (sem fim, não cancelados) de quem tem cronômetro:
--   - ligado há 3h ou mais: aviso 4 "Cronômetro ligado há 3h";
--   - a 1h do limite ou menos: aviso 5 "Cronômetro perto do limite".
-- Sede aberta hoje e sem ninguém marcado (pessoa ativa, presença de hoje, como
-- na lista de quem está na sede):
--   - vazia há 2h ou mais: aviso 3 "Sede vazia" para quem abriu, com N = 2, 4,
--     6... horas. A chave leva o vazia_desde e o N: o mesmo trecho vazio avisa
--     uma vez a cada 2h, e um trecho novo (alguém entrou e saiu) recomeça.
-- Abertura esquecida de dia anterior não avisa (fecha sozinha na meia-noite).
-- A chave de cada aviso não deixa repetir a cada 5 minutos.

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
  -- Não chama o envio: a tarefa roda chamar_envio_se_pendente logo depois.
end;
$$;

comment on function public.avisos_com_horario() is
  'Interna. Põe na fila os avisos com horário (cronômetro ligado há 3h; 1h antes do limite; sede vazia há 2h, 4h...). Roda pela tarefa enviar-notificacoes a cada 5 minutos.';


-- 2. Avisos guardados por 30 dias ---------------------------------------------------
-- Cada aviso da fila (quem recebeu, texto, quando) é apagado 30 dias depois de
-- criado, enviado ou não. Só serve para investigar um "não recebi".

create or replace function public.limpar_avisos_antigos()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
begin
  delete from public.fila_notificacoes
   where criada_em < now() - interval '30 days';
  get diagnostics n = row_count;
  return n;
end;
$$;

comment on function public.limpar_avisos_antigos() is
  'Interna. Apaga da fila os avisos criados há mais de 30 dias, enviados ou não. Roda pela tarefa limpar-notificacoes todo dia às 03:00 (Brasília).';

comment on table public.fila_notificacoes is
  'Avisos a enviar e já enviados (enviada_em). Apagados 30 dias depois de criados (limpar_avisos_antigos). Lida só pelas funções.';

-- pg_cron roda em UTC: 06:00 UTC = 03:00 em Brasília.
-- mesmo nome = atualiza a tarefa (rodar de novo não duplica)
select cron.schedule(
  'limpar-notificacoes',
  '0 6 * * *',
  'select public.limpar_avisos_antigos()'
);


-- 3. Quem é desativado tem os aparelhos apagados na hora -----------------------------

create or replace function public.membros_apagar_aparelhos()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.aparelhos_notificacao a where a.membro_id = new.id;
  return null;
end;
$$;

create or replace trigger membros_apagar_aparelhos
  after update of ativo on public.membros
  for each row
  when (old.ativo and not new.ativo)
  execute function public.membros_apagar_aparelhos();

comment on table public.aparelhos_notificacao is
  'Inscrição de cada aparelho para receber notificações (Web Push). Um endpoint é de uma pessoa só. Apagada ao sair da conta, quando o serviço de entrega diz que venceu e quando a pessoa é desativada. Lida só pelas funções.';


-- 4. Quem chama ----------------------------------------------------------------------

revoke execute on function
  public.avisos_com_horario(),
  public.limpar_avisos_antigos(),
  public.membros_apagar_aparelhos()
from public, anon, authenticated;
