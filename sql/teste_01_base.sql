-- Teste da migration 01. Roda pelo execute_sql; termina sempre com exceção (nada grava).
-- Sucesso = mensagem 'OK-ROLLBACK'.
do $$
declare n int; uid uuid := gen_random_uuid();
begin
  select count(*) into n from public.pat_fazendas;
  if n <> 2 then raise exception 'FALHA fazendas=%', n; end if;
  if not (select relrowsecurity from pg_class where oid = 'public.pat_itens'::regclass) then raise exception 'FALHA RLS pat_itens'; end if;
  if (select count(*) from public.pat_roteiro where categoria = 'benfeitorias') <> 22 then raise exception 'FALHA roteiro benfeitorias'; end if;
  if not exists (select 1 from storage.buckets where id = 'pat-fotos' and public = false) then raise exception 'FALHA bucket'; end if;
  insert into public.pat_itens(id, fazenda_id, categoria, tipo, nome) values (gen_random_uuid(), 1, 'maquinas', 'Trator', 'teste');
  perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.pat_itens;
  if n <> 0 then raise exception 'FALHA authenticated leu % itens', n; end if;
  reset role;
  raise exception 'OK-ROLLBACK';
end $$;
