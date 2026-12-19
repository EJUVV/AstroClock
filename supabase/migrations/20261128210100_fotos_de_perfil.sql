-- =============================================================================
-- AstroClock · fotos de perfil (fase 2 · card do Victor 26/11 · destrava a G14)
-- =============================================================================
-- A foto fica no Storage do Supabase (bucket fotos) e o caminho dela em
-- membros.foto_caminho: a mesma foto para todo mundo, em qualquer navegador.
--
--   1. Bucket fotos: privado (só membro ativo logado vê), até 2 MB, só JPG,
--      PNG e WebP.
--   2. Regras do Storage: cada um sobe, troca e apaga só na própria pasta
--      (<id do membro>/<arquivo>). Todo membro ativo vê a foto de todos.
--   3. membros.foto_caminho: só muda por definir_minha_foto (cada um a sua).
--   4. fotos_dos_membros(p_ids): as fotos de várias pessoas de uma vez
--      (ranking, sede, membros). Devolve só membro_id, foto_caminho e
--      foto_google (a foto da conta Google, para quem ainda não subiu a sua).
--
-- Como o site usa (G14):
--   subir:   const caminho = `${meuId}/${Date.now()}.webp`
--            await supabase.storage.from('fotos').upload(caminho, arquivo, { contentType: arquivo.type })
--            const { data: antigo } = await supabase.rpc('definir_minha_foto', { p_caminho: caminho })
--            if (antigo) await supabase.storage.from('fotos').remove([antigo])
--   tirar:   const { data: antigo } = await supabase.rpc('definir_minha_foto', { p_caminho: null })
--            e remove o arquivo antigo do mesmo jeito
--   mostrar: const { data } = await supabase.rpc('fotos_dos_membros', { p_ids: ids })
--            caminhos -> supabase.storage.from('fotos').createSignedUrls(caminhos, 3600)
--            sem foto_caminho: usa foto_google; sem as duas: as iniciais
--
-- Desde 21/04/2025 o Supabase não deixa criar tabela, função ou índice dentro
-- de storage e auth, mas deixa criar policy em storage.objects. Por isso as
-- funções daqui ficam no public e o storage só ganha o bucket e as policies.
-- Delete direto em storage.objects pelo SQL também é bloqueado: o arquivo
-- antigo sai pelo site (storage.remove), nunca por função do banco.
-- =============================================================================


-- 1. Bucket ------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', false, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;


-- 2. Regras do Storage (storage.objects) -------------------------------------------
-- A pasta é o id do membro logado e ativo (meu_id). Uma pasta só, sem subpasta.

drop policy if exists "fotos: membro ativo vê" on storage.objects;
create policy "fotos: membro ativo vê"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'fotos'
    and (select public.meu_id()) is not null
  );

drop policy if exists "fotos: cada um sobe na própria pasta" on storage.objects;
create policy "fotos: cada um sobe na própria pasta"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'fotos'
    and (storage.foldername(name))[1] = (select public.meu_id())::text
    and array_length(storage.foldername(name), 1) = 1
  );

drop policy if exists "fotos: cada um troca a própria" on storage.objects;
create policy "fotos: cada um troca a própria"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'fotos'
    and (storage.foldername(name))[1] = (select public.meu_id())::text
  )
  with check (
    bucket_id = 'fotos'
    and (storage.foldername(name))[1] = (select public.meu_id())::text
    and array_length(storage.foldername(name), 1) = 1
  );

drop policy if exists "fotos: cada um apaga a própria" on storage.objects;
create policy "fotos: cada um apaga a própria"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'fotos'
    and (storage.foldername(name))[1] = (select public.meu_id())::text
  );


-- 3. membros.foto_caminho --------------------------------------------------------

alter table public.membros
  add column if not exists foto_caminho text;

alter table public.membros drop constraint if exists membros_foto_caminho_valido;
alter table public.membros add constraint membros_foto_caminho_valido
  check (
    foto_caminho is null
    or (foto_caminho ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,100}$'
        and split_part(foto_caminho, '/', 1) = id::text)
  );

comment on column public.membros.foto_caminho is
  'Caminho da foto no bucket fotos (<id do membro>/<arquivo>). Só muda por definir_minha_foto. Null = sem foto (o site usa a do Google).';

-- Pelo site, ninguém grava foto_caminho direto (nem o diretor do RH, que altera
-- membros): só pela definir_minha_foto, que mexe só na linha de quem está logado.
create or replace function public.membros_foto_so_pela_funcao()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user = 'authenticated' then
    if tg_op = 'INSERT' then
      if new.foto_caminho is not null then
        raise exception 'A foto só muda pelo definir_minha_foto, e cada um muda só a sua.'
          using errcode = '42501';
      end if;
    elsif new.foto_caminho is distinct from old.foto_caminho then
      raise exception 'A foto só muda pelo definir_minha_foto, e cada um muda só a sua.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.membros_foto_so_pela_funcao() from public, anon, authenticated;

create or replace trigger membros_foto_so_pela_funcao
  before insert or update of foto_caminho on public.membros
  for each row execute function public.membros_foto_so_pela_funcao();


-- 4. definir_minha_foto ------------------------------------------------------------
-- p_caminho = arquivo já enviado para a pasta do logado; null = tirar a foto.
-- Devolve o caminho antigo (ou null) para o site apagar o arquivo antigo.

create or replace function public.definir_minha_foto(p_caminho text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  eu      constant uuid := public.meu_id();
  caminho constant text := nullif(btrim(p_caminho), '');
  antigo  text;
begin
  if eu is null then
    raise exception 'Só membro ativo tem foto.' using errcode = '42501';
  end if;

  if caminho is not null then
    if split_part(caminho, '/', 1) <> eu::text then
      raise exception 'Cada um muda só a própria foto (a pasta tem que ser o seu id).'
        using errcode = '42501';
    end if;
    if caminho !~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,100}$' then
      raise exception 'Nome de arquivo inválido: use só letras, números, ponto, - e _.'
        using errcode = '23514';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'fotos' and o.name = caminho) then
      raise exception 'Foto não encontrada no Storage: suba o arquivo antes.' using errcode = 'P0002';
    end if;
  end if;

  select m.foto_caminho into antigo from public.membros m where m.id = eu for update;
  update public.membros set foto_caminho = caminho where id = eu;

  return case when antigo is distinct from caminho then antigo end;
end;
$$;

comment on function public.definir_minha_foto(text) is
  'O membro logado define (ou tira, com null) a própria foto. Devolve o caminho antigo para o site apagar do Storage.';

revoke all on function public.definir_minha_foto(text) from public, anon;
grant execute on function public.definir_minha_foto(text) to authenticated;


-- 5. fotos_dos_membros -------------------------------------------------------------
-- Para qualquer membro ativo logado. p_ids = null traz todos os ativos.
-- foto_google vem da conta Google (auth.identities), que o próprio membro não
-- consegue editar pelo site, e só se for endereço de foto do Google.

create or replace function public.fotos_dos_membros(p_ids uuid[] default null)
returns table (membro_id uuid, foto_caminho text, foto_google text)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, m.foto_caminho, g.foto_google
  from public.membros m
  left join lateral (
    select f.url as foto_google
    from auth.users u
    join auth.identities i on i.user_id = u.id and i.provider = 'google'
    cross join lateral (
      select coalesce(i.identity_data ->> 'avatar_url', i.identity_data ->> 'picture') as url
    ) f
    where lower(u.email) = m.email
      and f.url ~ '^https://[A-Za-z0-9.-]+\.googleusercontent\.com/'
    order by i.last_sign_in_at desc nulls last
    limit 1
  ) g on true
  where (select public.meu_id()) is not null
    and m.ativo
    and (p_ids is null or m.id = any (p_ids))
  order by m.id;
$$;

comment on function public.fotos_dos_membros(uuid[]) is
  'Fotos de vários membros ativos de uma vez (ranking, sede, membros): só membro_id, foto_caminho e foto_google. Vazio para quem não é membro ativo.';

revoke all on function public.fotos_dos_membros(uuid[]) from public, anon;
grant execute on function public.fotos_dos_membros(uuid[]) to authenticated;
