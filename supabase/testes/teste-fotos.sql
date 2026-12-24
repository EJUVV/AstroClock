-- =============================================================================
-- AstroClock · teste das fotos de perfil (migração fotos_de_perfil)
-- =============================================================================
-- Rode DEPOIS da migração fotos_de_perfil, no SQL Editor ou pelo CLI
-- (npx supabase db query --linked -f supabase/testes/teste-fotos.sql).
-- Cria dados de teste (prefixo zz), confere pelos dois lados (quem deve poder,
-- pode; quem não deve, não pode) e desfaz tudo no final: não suja o banco.
-- Terminou com "OK: fotos passou" = passou.
--
-- Cenário: Ana e Beto (membros do setor zz), Xavi (membro desativado) e Dani
-- (diretor_rh, dirige o setor RH existente). Ana tem foto no Google; o "Google"
-- do Beto aponta para fora e o metadata dele foi editado (nenhum dos dois vale).
-- =============================================================================

do $$
declare
  c_setor  constant uuid := 'f6000000-0000-4000-8000-000000000001';
  c_ana    constant uuid := 'f6000000-0000-4000-8000-0000000000a1';
  c_beto   constant uuid := 'f6000000-0000-4000-8000-0000000000a2';
  c_xavi   constant uuid := 'f6000000-0000-4000-8000-0000000000a3';
  c_dani   constant uuid := 'f6000000-0000-4000-8000-0000000000a4';
  c_novo   constant uuid := 'f6000000-0000-4000-8000-0000000000a5';
  c_u_ana  constant uuid := 'f6000000-0000-4000-8000-0000000000b1';   -- auth.users
  c_u_beto constant uuid := 'f6000000-0000-4000-8000-0000000000b2';
  v_setor_rh uuid;
  google   boolean;
  pr       record;
  n        int;
  v_txt    text;
begin
  begin   -- tudo o que o teste faz fica neste bloco e é desfeito no fim

  -- Setor RH: o existente (o índice deixa só um marcado); se não houver, um zz.
  select s.id into v_setor_rh from public.setores s where s.eh_rh;
  if v_setor_rh is null then
    v_setor_rh := 'f6000000-0000-4000-8000-000000000002';
    insert into public.setores (id, nome, eh_rh) values (v_setor_rh, 'zz RH Fotos', true);
  end if;

  insert into public.setores (id, nome) values (c_setor, 'zz Fotos');
  insert into public.membros (id, nome, email, perfil, setor_id, ativo) values
    (c_ana,  'zz Ana',  'zz.foto.ana@ejuvv.com',  'membro',     c_setor,    true),
    (c_beto, 'zz Beto', 'zz.foto.beto@ejuvv.com', 'membro',     c_setor,    true),
    (c_xavi, 'zz Xavi', 'zz.foto.xavi@ejuvv.com', 'membro',     c_setor,    false),
    (c_dani, 'zz Dani', 'zz.foto.dani@ejuvv.com', 'diretor_rh', v_setor_rh, true);

  -- Dani dirige o setor RH (no lugar de quem dirige hoje: desfeito no fim)
  delete from public.diretorias d where d.setor_id = v_setor_rh;
  insert into public.diretorias (setor_id, membro_id) values (v_setor_rh, c_dani);

  ---------------------------------------------------------------------------
  -- 1. Bucket e formato da função das fotos
  ---------------------------------------------------------------------------
  select b.public, b.file_size_limit, b.allowed_mime_types into pr from storage.buckets b where b.id = 'fotos';
  assert found, 'o bucket fotos deveria existir';
  assert not pr.public, 'o bucket fotos deveria ser privado (só quem está logado vê)';
  assert pr.file_size_limit = 2097152, format('bucket fotos: o limite deveria ser 2 MB (é %s bytes)', pr.file_size_limit);
  assert pr.allowed_mime_types @> array['image/jpeg', 'image/png', 'image/webp']
     and cardinality(pr.allowed_mime_types) = 3,
    format('bucket fotos: deveria aceitar só JPG, PNG e WebP (aceita %s)', pr.allowed_mime_types);
  assert pg_get_function_result('public.fotos_dos_membros(uuid[])'::regprocedure)
         = 'TABLE(membro_id uuid, foto_caminho text, foto_google text)',
    'fotos_dos_membros: deveria devolver só membro_id, foto_caminho e foto_google';

  -- login do Google simulado: Ana tem foto do Google; o Beto tem endereço de
  -- fora e uma foto "editada" no metadata (o membro edita pelo site): não valem
  google := true;
  begin
    insert into auth.users (id, email, raw_user_meta_data) values
      (c_u_ana,  'zz.foto.ana@ejuvv.com',  '{"avatar_url":"https://lh3.googleusercontent.com/a/zz-ana"}'),
      (c_u_beto, 'zz.foto.beto@ejuvv.com', '{"avatar_url":"https://lh3.googleusercontent.com/a/zz-editada"}');
    insert into auth.identities (provider_id, user_id, identity_data, provider) values
      ('zz-foto-google-ana',  c_u_ana,  '{"email":"zz.foto.ana@ejuvv.com","avatar_url":"https://lh3.googleusercontent.com/a/zz-ana"}', 'google'),
      ('zz-foto-google-beto', c_u_beto, '{"email":"zz.foto.beto@ejuvv.com","picture":"https://exemplo.com/zz-beto.png"}', 'google');
  exception when others then
    google := false;
    raise notice 'Pulei a parte da foto do Google: não deu para simular o login (%).', sqlerrm;
  end;

  ---------------------------------------------------------------------------
  -- 2. Ana sobe a própria foto, só na própria pasta
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.foto.ana@ejuvv.com"}', true);
  insert into storage.objects (bucket_id, name) values ('fotos', c_ana || '/1.webp');

  begin
    insert into storage.objects (bucket_id, name) values ('fotos', c_beto || '/intrusa.webp');
    raise exception 'FALHOU: Ana subiu foto na pasta do Beto';
  exception when insufficient_privilege then null;
  end;

  begin
    insert into storage.objects (bucket_id, name) values ('fotos', c_ana || '/sub/2.webp');
    raise exception 'FALHOU: aceitou subpasta dentro da pasta de foto';
  exception when insufficient_privilege then null;
  end;

  begin
    insert into storage.objects (bucket_id, name) values ('fotos', 'solta.webp');
    raise exception 'FALHOU: aceitou foto fora da pasta de um membro';
  exception when insufficient_privilege then null;
  end;

  v_txt := public.definir_minha_foto(c_ana || '/1.webp');
  assert v_txt is null, 'definir_minha_foto: na primeira foto não tem caminho antigo';
  select m.foto_caminho into v_txt from public.membros m where m.id = c_ana;
  assert v_txt = c_ana || '/1.webp', 'definir_minha_foto: não gravou o caminho';

  begin
    perform public.definir_minha_foto(c_ana || '/nao-subiu.webp');
    raise exception 'FALHOU: definiu uma foto que não está no Storage';
  exception when no_data_found then null;
  end;

  begin
    perform public.definir_minha_foto(c_ana || '/../x.webp');
    raise exception 'FALHOU: aceitou nome de arquivo inválido';
  exception when check_violation then null;
  end;

  ---------------------------------------------------------------------------
  -- 3. Beto sobe a dele, não mexe na da Ana e vê a dela
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.foto.beto@ejuvv.com"}', true);
  insert into storage.objects (bucket_id, name) values ('fotos', c_beto || '/2.png');
  perform public.definir_minha_foto(c_beto || '/2.png');

  begin
    perform public.definir_minha_foto(c_ana || '/1.webp');
    raise exception 'FALHOU: Beto definiu a foto da Ana';
  exception when insufficient_privilege then null;
  end;

  update storage.objects set metadata = '{"zz":1}' where bucket_id = 'fotos' and name = c_ana || '/1.webp';
  get diagnostics n = row_count;
  assert n = 0, 'fotos: Beto alterou o arquivo da foto da Ana';
  update storage.objects set name = c_beto || '/roubada.webp' where bucket_id = 'fotos' and name = c_ana || '/1.webp';
  get diagnostics n = row_count;
  assert n = 0, 'fotos: Beto levou a foto da Ana para a pasta dele';
  begin
    update storage.objects set name = c_ana || '/plantada.webp' where bucket_id = 'fotos' and name = c_beto || '/2.png';
    raise exception 'FALHOU: Beto pôs arquivo na pasta da Ana (renomeando o dele)';
  exception when insufficient_privilege then null;
  end;
  perform set_config('storage.allow_delete_query', 'true', true);   -- o Supabase só deixa delete direto assim
  delete from storage.objects where bucket_id = 'fotos' and name = c_ana || '/1.webp';
  get diagnostics n = row_count;
  assert n = 0, 'fotos: Beto apagou a foto da Ana';

  select count(*) into n from storage.objects where bucket_id = 'fotos' and name = c_ana || '/1.webp';
  assert n = 1, 'fotos: membro ativo deveria ver a foto do colega';

  -- trocar a própria: o arquivo (upsert) e a foto; o site recebe a antiga para apagar
  update storage.objects set metadata = '{"zz":1}' where bucket_id = 'fotos' and name = c_beto || '/2.png';
  get diagnostics n = row_count;
  assert n = 1, 'fotos: Beto não conseguiu trocar o próprio arquivo (upsert)';
  insert into storage.objects (bucket_id, name) values ('fotos', c_beto || '/3.webp');
  v_txt := public.definir_minha_foto(c_beto || '/3.webp');
  assert v_txt = c_beto || '/2.png', 'definir_minha_foto: deveria devolver o caminho antigo para o site apagar';
  delete from storage.objects where bucket_id = 'fotos' and name = v_txt;
  get diagnostics n = row_count;
  assert n = 1, 'fotos: Beto não conseguiu apagar a própria foto antiga';
  perform set_config('storage.allow_delete_query', 'false', true);

  ---------------------------------------------------------------------------
  -- 4. Várias fotos de uma vez: só ativos e só membro_id, caminho e Google
  ---------------------------------------------------------------------------
  select count(*) into n from public.fotos_dos_membros(array[c_ana, c_beto, c_xavi]);
  assert n = 2, format('fotos_dos_membros: deveria trazer os 2 ativos (trouxe %s)', n);
  select f.foto_caminho into v_txt from public.fotos_dos_membros(array[c_ana]) f;
  assert v_txt = c_ana || '/1.webp', 'fotos_dos_membros: deveria trazer a foto da colega';
  select count(*) into n from public.fotos_dos_membros() f where f.membro_id in (c_ana, c_beto, c_xavi);
  assert n = 2, 'fotos_dos_membros: sem lista deveria trazer todos os ativos';
  if google then
    select f.foto_google into v_txt from public.fotos_dos_membros(array[c_ana]) f;
    assert v_txt = 'https://lh3.googleusercontent.com/a/zz-ana',
      format('fotos_dos_membros: deveria trazer a foto do Google da Ana (veio %s)', v_txt);
    select f.foto_google into v_txt from public.fotos_dos_membros(array[c_beto]) f;
    assert v_txt is null,
      format('fotos_dos_membros: endereço de fora do Google ou foto editada no metadata não vale (veio %s)', v_txt);
  end if;

  -- tirar a foto
  v_txt := public.definir_minha_foto(null);
  assert v_txt = c_beto || '/3.webp', 'definir_minha_foto(null): deveria devolver a foto que saiu';
  select m.foto_caminho into v_txt from public.membros m where m.id = c_beto;
  assert v_txt is null, 'definir_minha_foto(null): deveria tirar a foto';

  ---------------------------------------------------------------------------
  -- 5. Desativado e visitante sem login: não veem, não sobem, não mexem
  ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.foto.xavi@ejuvv.com"}', true);
  select count(*) into n from public.fotos_dos_membros();
  assert n = 0, format('fotos_dos_membros: desativado não deveria ver fotos (viu %s)', n);
  select count(*) into n from storage.objects where bucket_id = 'fotos';
  assert n = 0, 'fotos: desativado não deveria ver os arquivos';
  begin
    insert into storage.objects (bucket_id, name) values ('fotos', c_xavi || '/x.webp');
    raise exception 'FALHOU: desativado subiu foto';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.definir_minha_foto(null);
    raise exception 'FALHOU: desativado mexeu na foto';
  exception when insufficient_privilege then null;
  end;

  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  select count(*) into n from storage.objects where bucket_id = 'fotos';
  assert n = 0, 'fotos: visitante sem login viu arquivos';
  begin
    insert into storage.objects (bucket_id, name) values ('fotos', c_ana || '/anon.webp');
    raise exception 'FALHOU: visitante sem login subiu foto';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.fotos_dos_membros();
    raise exception 'FALHOU: visitante sem login chamou fotos_dos_membros';
  exception when insufficient_privilege then null;
  end;

  ---------------------------------------------------------------------------
  -- 6. Nem o diretor do RH (que altera membros) mexe na foto de outro
  ---------------------------------------------------------------------------
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"zz.foto.dani@ejuvv.com"}', true);
  assert public.eh_diretor_rh(), 'fixture: a Dani deveria ser o diretor do RH';
  begin
    update public.membros set foto_caminho = null where id = c_ana;
    raise exception 'FALHOU: o diretor do RH tirou a foto da Ana direto na tabela';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.membros (id, nome, email, perfil, setor_id, foto_caminho)
    values (c_novo, 'zz Novo', 'zz.foto.novo@ejuvv.com', 'membro', c_setor, c_novo || '/x.webp');
    raise exception 'FALHOU: o diretor do RH cadastrou membro já com foto';
  exception when insufficient_privilege then null;
  end;
  update public.membros set nome = 'zz Ana 2' where id = c_ana;   -- o resto continua normal
  get diagnostics n = row_count;
  assert n = 1, 'Dani: deveria continuar alterando o nome do membro';

  -- no banco: o caminho tem que ser da pasta do próprio membro
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
  begin
    update public.membros set foto_caminho = c_beto || '/3.webp' where id = c_ana;
    raise exception 'FALHOU: membros aceitou foto na pasta de outro membro';
  exception when check_violation then null;
  end;

  ---------------------------------------------------------------------------
  -- 7. Quem chama
  ---------------------------------------------------------------------------
  assert has_function_privilege('authenticated', 'public.definir_minha_foto(text)', 'execute')
     and has_function_privilege('authenticated', 'public.fotos_dos_membros(uuid[])', 'execute'),
    'o site deveria conseguir chamar definir_minha_foto e fotos_dos_membros';
  assert not has_function_privilege('anon', 'public.definir_minha_foto(text)', 'execute')
     and not has_function_privilege('anon', 'public.fotos_dos_membros(uuid[])', 'execute'),
    'o visitante sem login não deveria chamar as funções das fotos';
  assert not has_function_privilege('authenticated', 'public.membros_foto_so_pela_funcao()', 'execute'),
    'o site não deveria chamar a função do gatilho das fotos';

  -- Chegou aqui = passou. Este erro é de propósito: desfaz tudo o que o teste fez.
  raise exception 'fim do teste' using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then
    null;
  end;
end
$$;

select 'OK: fotos passou' as resultado;
