-- Teste da migration 04 (correções da revisão). Sucesso = só 'OK-ROLLBACK'.
do $$
declare novo uuid := gen_random_uuid(); fun uuid := gen_random_uuid(); it2 uuid := gen_random_uuid(); ok boolean; r jsonb;
begin
  insert into auth.users(id, email, aud, role) values (novo, 'brunovian28+maria@gmail.com', 'authenticated', 'authenticated'),
    (fun, 'brunovian28+teste.fun@gmail.com', 'authenticated', 'authenticated');
  insert into public.pat_usuarios(id, nome, usuario, papel, ativo) values (fun, 'Fun', 'teste.fun', 'funcionario', true);
  insert into public.pat_usuario_fazenda(usuario_id, fazenda_id) values (fun, 1);
  insert into public.pat_itens(id, fazenda_id, categoria, tipo, nome) values (it2, 2, 'maquinas', 'Trator', 'Trator da outra fazenda');

  -- cadastro: usuário vem do e-mail do login, não do que a tela mandou
  perform set_config('request.jwt.claims', json_build_object('sub', novo, 'role', 'authenticated', 'email', 'brunovian28+maria@gmail.com')::text, true);
  set local role authenticated;
  perform public.pat_cadastrar(repeat('M', 300), 'bruno');
  reset role;
  select usuario = 'maria' and length(nome) <= 80 and not ativo and papel = 'funcionario' into ok from public.pat_usuarios where id = novo;
  if not coalesce(ok, false) then raise exception 'FALHA cadastro usou p_usuario ou nome sem limite'; end if;

  -- funcionário da fazenda 1 não mexe em item da fazenda 2 nem chama RPC da diretoria
  perform set_config('request.jwt.claims', json_build_object('sub', fun, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin perform public.pat_salvar_item(jsonb_build_object('id', it2, 'nome', 'hack')); ok := false;
  exception when others then ok := sqlerrm like 'Sem acesso a esta fazenda%'; end;
  if not ok then raise exception 'FALHA atualizou item de outra fazenda'; end if;
  begin perform public.pat_registrar_foto(gen_random_uuid(), it2, '2/x/y.jpg', now()); ok := false;
  exception when others then ok := sqlerrm like 'Sem acesso a esta fazenda%'; end;
  if not ok then raise exception 'FALHA foto em item de outra fazenda'; end if;
  begin perform public.pat_avaliar(it2, 1, null, 1, null); ok := false;
  exception when others then ok := sqlerrm like 'Só a diretoria%'; end;
  if not ok then raise exception 'FALHA funcionario avaliou'; end if;
  begin perform public.pat_liberar_usuario(fun, true, 'diretoria', '{1,2}'); ok := false;
  exception when others then ok := sqlerrm like 'Só a diretoria%'; end;
  if not ok then raise exception 'FALHA funcionario se promoveu'; end if;
  reset role;
  raise exception 'OK-ROLLBACK';
end $$;
