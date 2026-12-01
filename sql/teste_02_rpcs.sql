-- Teste da migration 02 (RPCs). Roda pelo execute_sql; sucesso = só 'OK-ROLLBACK'.
do $$
declare
  dir uuid := gen_random_uuid(); fun uuid := gen_random_uuid(); ina uuid := gen_random_uuid();
  it uuid := gen_random_uuid(); t2 uuid := gen_random_uuid(); t3 uuid := gen_random_uuid();
  r jsonb; n int; ok boolean;
begin
  insert into auth.users(id, email, aud, role) values
    (dir, 'teste.dir@fazendas.local', 'authenticated', 'authenticated'),
    (fun, 'teste.fun@fazendas.local', 'authenticated', 'authenticated'),
    (ina, 'teste.ina@fazendas.local', 'authenticated', 'authenticated');
  insert into public.pat_usuarios(id, nome, usuario, papel, ativo) values
    (dir, 'Dir', 'teste.dir', 'diretoria', true), (fun, 'Fun', 'teste.fun', 'funcionario', true), (ina, 'Ina', 'teste.ina', 'funcionario', false);
  insert into public.pat_usuario_fazenda values (fun, 1);

  -- funcionário
  perform set_config('request.jwt.claims', json_build_object('sub', fun, 'role', 'authenticated')::text, true);
  set local role authenticated;

  r := public.pat_salvar_item(jsonb_build_object('id', it, 'fazenda_id', 1, 'categoria', 'maquinas', 'tipo', 'Trator', 'nome', 'Trator TL75', 'estado', 'bom'));
  if not (r->>'criado')::boolean then raise exception 'FALHA 1a vez deveria criar'; end if;
  r := public.pat_salvar_item(jsonb_build_object('id', it, 'fazenda_id', 1, 'categoria', 'maquinas', 'tipo', 'Trator', 'nome', 'Trator TL75', 'estado', 'bom'));
  if (r->>'criado')::boolean then raise exception 'FALHA 2a vez nao deveria criar'; end if;
  reset role;
  select count(*) into n from public.pat_itens where id = it;
  if n <> 1 then raise exception 'FALHA itens=%', n; end if;
  select count(*) into n from public.pat_eventos where item_id = it;
  if n <> 1 then raise exception 'FALHA eventos apos reenvio igual=%', n; end if;

  update public.pat_itens set valor_hoje = 50000 where id = it;
  insert into public.pat_itens(id, fazenda_id, categoria, tipo, nome) values (t2, 1, 'maquinas', 'Trator', 'Trator 2'), (t3, 1, 'maquinas', 'Trator', 'Trator velho');
  update public.pat_itens set situacao = 'baixado' where id = t3;

  perform set_config('request.jwt.claims', json_build_object('sub', fun, 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := public.pat_item(it);
  if r ? 'valor_hoje' or r ? 'valor_compra' then raise exception 'FALHA funcionario viu valor: %', r; end if;
  if r->>'nome' <> 'Trator TL75' then raise exception 'FALHA pat_item nome'; end if;
  perform public.pat_salvar_item(jsonb_build_object('id', it, 'valor_hoje', 1, 'conferido', true, 'estado', 'regular'));
  r := public.pat_duplicados(1::smallint, 'maquinas', 'Trator');
  -- o banco real já tem tratores da carga inicial: confere só o mínimo e que o baixado não vem
  if jsonb_array_length(r) < 2 then raise exception 'FALHA duplicados=%', jsonb_array_length(r); end if;
  if exists (select 1 from jsonb_array_elements(r) e where e->>'id' = t3::text) then raise exception 'FALHA duplicados trouxe baixado'; end if;
  r := public.pat_categoria(1::smallint, 'maquinas');
  if jsonb_array_length(r->'roteiro') <> 6 then raise exception 'FALHA roteiro %', jsonb_array_length(r->'roteiro'); end if;
  if (r->'itens'->0) ? 'valor_hoje' then raise exception 'FALHA categoria mostrou valor'; end if;
  begin
    perform public.pat_categoria(2::smallint, 'maquinas'); ok := false;
  exception when others then ok := sqlerrm like 'Sem acesso a esta fazenda%';
  end;
  if not ok then raise exception 'FALHA acesso fazenda 2'; end if;
  reset role;
  select valor_hoje = 50000 and not conferido and estado = 'regular' into ok from public.pat_itens where id = it;
  if not ok then raise exception 'FALHA funcionario gravou valor/conferido ou nao gravou estado'; end if;

  -- inativo
  perform set_config('request.jwt.claims', json_build_object('sub', ina, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    perform public.pat_resumo(1::smallint); ok := false;
  exception when others then ok := sqlerrm like 'Usuário aguardando liberação%';
  end;
  if not ok then raise exception 'FALHA inativo'; end if;
  reset role;

  -- diretoria
  perform set_config('request.jwt.claims', json_build_object('sub', dir, 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := public.pat_item(it);
  if (r->>'valor_hoje')::numeric <> 50000 then raise exception 'FALHA diretoria valor %', r; end if;
  perform public.pat_avaliar(t2, 100000, '2020-01-10', 70000, '2026-12-01');
  r := public.pat_lista(jsonb_build_object('fazenda_id', 1, 'categoria', 'maquinas', 'estado', null));
  if (r->'totais'->>'valor_hoje')::numeric < 120000 then raise exception 'FALHA total valor_hoje %', r->'totais'; end if;
  perform public.pat_conferir(it, true);
  r := public.pat_eu();
  if r->>'papel' <> 'diretoria' or jsonb_array_length(r->'fazendas') <> 2 then raise exception 'FALHA pat_eu %', r; end if;
  reset role;
  if not (select conferido from public.pat_itens where id = it) then raise exception 'FALHA conferir'; end if;

  raise exception 'OK-ROLLBACK';
end $$;
