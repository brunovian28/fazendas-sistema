-- Migration 04 – cadastro pega o usuário do e-mail do login (brunovian28+<usuario>@gmail.com), nome com limite.
create or replace function public.pat_cadastrar(p_nome text, p_usuario text) returns void
language plpgsql security definer set search_path = public as $f$
declare u text := substring(coalesce(auth.jwt() ->> 'email', '') from '\+([^@]+)@');
begin
  if auth.uid() is null then raise exception 'Entre primeiro'; end if;
  if u is null or u = '' then raise exception 'Login sem usuário'; end if;
  if coalesce(trim(p_nome), '') = '' then raise exception 'Faltou o nome'; end if;
  insert into public.pat_usuarios(id, nome, usuario) values (auth.uid(), left(trim(p_nome), 80), lower(u))
  on conflict (id) do nothing;
end $f$;
