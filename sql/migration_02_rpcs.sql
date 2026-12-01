-- Migration 02 – RPCs do funcionário e da diretoria (módulo Patrimônio)

-- "Desmarcar" sem DELETE: flags ativo
alter table public.pat_roteiro_nao_tem add column ativo boolean not null default true;
alter table public.pat_usuario_fazenda add column ativo boolean not null default true;

create or replace function pat_interno.fazendas() returns smallint[]
language sql stable security definer set search_path = public as $f$
  select case
    when pat_interno.papel() = 'diretoria' then (select array_agg(id order by id) from public.pat_fazendas where ativo)
    when pat_interno.ativo() then (select coalesce(array_agg(fazenda_id order by fazenda_id), '{}') from public.pat_usuario_fazenda where usuario_id = auth.uid() and ativo)
    else '{}'::smallint[] end
$f$;

create or replace function pat_interno.e_dir() returns boolean
language sql stable security definer set search_path = public as $f$
  select coalesce(pat_interno.papel() = 'diretoria', false)
$f$;

create or replace function pat_interno.exigir(p_fazenda smallint) returns void
language plpgsql stable security definer set search_path = public as $f$
begin
  if not pat_interno.ativo() then raise exception 'Usuário aguardando liberação da diretoria'; end if;
  if p_fazenda is not null and not (p_fazenda = any (pat_interno.fazendas())) then
    raise exception 'Sem acesso a esta fazenda';
  end if;
end $f$;

create or replace function pat_interno.exigir_dir() returns void
language plpgsql stable security definer set search_path = public as $f$
begin
  if not pat_interno.e_dir() then raise exception 'Só a diretoria pode fazer isso'; end if;
end $f$;

-- Item resumido (lista). Diretoria recebe também valor_hoje e conferido.
create or replace function pat_interno.curto(i public.pat_itens, p_dir boolean) returns jsonb
language sql stable security definer set search_path = public as $f$
  select jsonb_build_object('id', i.id, 'tipo', i.tipo, 'nome', i.nome, 'estado', i.estado, 'funciona', i.funciona,
           'identificacao', i.identificacao, 'quantidade', i.quantidade, 'unidade', i.unidade,
           'foto_caminho', f.caminho, 'foto_em', f.tirada_em)
      || case when p_dir then jsonb_build_object('valor_hoje', i.valor_hoje, 'conferido', i.conferido) else '{}'::jsonb end
  from (select 1) x
  left join lateral (select caminho, tirada_em from public.pat_fotos
                     where item_id = i.id and ativo order by coalesce(tirada_em, enviado_em) desc limit 1) f on true
$f$;

-- Item completo. Funcionário não recebe os valores da diretoria.
create or replace function pat_interno.completo(i public.pat_itens, p_dir boolean) returns jsonb
language sql stable security definer set search_path = public as $f$
  select case when p_dir then to_jsonb(i)
              else to_jsonb(i) - 'valor_compra' - 'data_compra' - 'valor_hoje' - 'data_avaliacao' end
$f$;

revoke execute on all functions in schema pat_interno from public, anon;
grant execute on all functions in schema pat_interno to authenticated;

-- ---------- Usuário ----------
create or replace function public.pat_cadastrar(p_nome text, p_usuario text) returns void
language plpgsql security definer set search_path = public as $f$
begin
  if auth.uid() is null then raise exception 'Entre primeiro'; end if;
  insert into public.pat_usuarios(id, nome, usuario) values (auth.uid(), trim(p_nome), lower(trim(p_usuario)))
  on conflict (id) do nothing;
end $f$;

create or replace function public.pat_eu() returns jsonb
language sql stable security definer set search_path = public as $f$
  select jsonb_build_object('nome', u.nome, 'papel', u.papel, 'ativo', u.ativo,
    'fazendas', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'nome', f.nome) order by f.id)
                          from public.pat_fazendas f where f.id = any (pat_interno.fazendas())), '[]'::jsonb))
  from public.pat_usuarios u where u.id = auth.uid()
$f$;

-- ---------- Funcionário ----------
create or replace function public.pat_resumo(p_fazenda smallint) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
begin
  perform pat_interno.exigir(p_fazenda);
  return jsonb_build_object('categorias', coalesce((
    select jsonb_agg(jsonb_build_object('categoria', c, 'itens',
             (select count(*) from public.pat_itens i where i.fazenda_id = p_fazenda and i.categoria = c and i.situacao = 'ativo')) order by o)
    from unnest(array['maquinas','implementos','equipamentos','benfeitorias']) with ordinality as t(c, o)), '[]'::jsonb));
end $f$;

create or replace function public.pat_categoria(p_fazenda smallint, p_categoria text) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
declare dir boolean := pat_interno.e_dir();
begin
  perform pat_interno.exigir(p_fazenda);
  return jsonb_build_object(
    'roteiro', coalesce((select jsonb_agg(jsonb_build_object('roteiro_id', r.id, 'grupo', r.grupo, 'tipo', r.tipo, 'unidade', r.unidade,
                 'itens', (select count(*) from public.pat_itens i where i.fazenda_id = p_fazenda and i.categoria = r.categoria and i.tipo = r.tipo and i.situacao = 'ativo'),
                 'nao_tem', exists (select 1 from public.pat_roteiro_nao_tem n where n.fazenda_id = p_fazenda and n.roteiro_id = r.id and n.ativo))
                 order by r.ordem)
               from public.pat_roteiro r where r.categoria = p_categoria and r.ativo), '[]'::jsonb),
    'itens', coalesce((select jsonb_agg(pat_interno.curto(i, dir) order by i.tipo, i.nome)
               from public.pat_itens i where i.fazenda_id = p_fazenda and i.categoria = p_categoria and i.situacao = 'ativo'), '[]'::jsonb));
end $f$;

create or replace function public.pat_item(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
declare i public.pat_itens; dir boolean := pat_interno.e_dir();
begin
  select * into i from public.pat_itens where id = p_id;
  if not found then raise exception 'Item não encontrado'; end if;
  perform pat_interno.exigir(i.fazenda_id);
  return pat_interno.completo(i, dir)
    || jsonb_build_object('fotos', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'caminho', f.caminho, 'tirada_em', f.tirada_em)
                                              order by coalesce(f.tirada_em, f.enviado_em) desc)
                                             from public.pat_fotos f where f.item_id = p_id and f.ativo), '[]'::jsonb))
    || case when dir then jsonb_build_object('eventos', coalesce((
          select jsonb_agg(jsonb_build_object('tipo', e.tipo, 'antes', e.antes, 'depois', e.depois, 'em', e.em, 'por', u.nome) order by e.em desc)
          from public.pat_eventos e left join public.pat_usuarios u on u.id = e.por where e.item_id = p_id), '[]'::jsonb))
       else '{}'::jsonb end;
end $f$;

-- Cria ou atualiza pelo id (gerado no celular). Reenvio igual não muda nada.
create or replace function public.pat_salvar_item(p_item jsonb) returns jsonb
language plpgsql security definer set search_path = public as $f$
declare
  dir boolean := pat_interno.e_dir();
  livres text[] := array['tipo','nome','estado','funciona','marca','modelo','ano','identificacao','km_horas',
                         'quantidade','unidade','local','valor_informado','observacao'];
  chaves text[];
  filtrado jsonb;
  v_id uuid := (p_item->>'id')::uuid;
  velho public.pat_itens; novo public.pat_itens;
  a jsonb; d jsonb;
begin
  if v_id is null then raise exception 'Item sem id'; end if;
  chaves := case when dir then livres || array['valor_compra','data_compra','valor_hoje','data_avaliacao'] else livres end;
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into filtrado from jsonb_each(p_item) e(k, v) where k = any (chaves);

  select * into velho from public.pat_itens where id = v_id for update;
  if not found then
    perform pat_interno.exigir((p_item->>'fazenda_id')::smallint);
    if coalesce(p_item->>'categoria', '') = '' or coalesce(trim(p_item->>'tipo'), '') = '' or coalesce(trim(p_item->>'nome'), '') = '' then
      raise exception 'Faltou categoria, tipo ou nome';
    end if;
    novo := jsonb_populate_record(null::public.pat_itens, filtrado);
    novo.id := v_id; novo.fazenda_id := (p_item->>'fazenda_id')::smallint; novo.categoria := p_item->>'categoria';
    novo.conferido := false; novo.situacao := 'ativo'; novo.criado_por := auth.uid();
    novo.criado_em := now(); novo.atualizado_em := now();
    insert into public.pat_itens select novo.*;
    insert into public.pat_eventos(item_id, tipo, depois, por) values (v_id, 'criado', filtrado, auth.uid());
    return jsonb_build_object('id', v_id, 'criado', true);
  end if;

  perform pat_interno.exigir(velho.fazenda_id);
  novo := jsonb_populate_record(velho, filtrado);
  select jsonb_object_agg(k, to_jsonb(velho) -> k), jsonb_object_agg(k, to_jsonb(novo) -> k) into a, d
  from unnest(chaves) k where (to_jsonb(velho) -> k) is distinct from (to_jsonb(novo) -> k);
  if d is not null then
    novo.atualizado_em := now();
    update public.pat_itens set (tipo, nome, estado, funciona, marca, modelo, ano, identificacao, km_horas, quantidade, unidade,
                                 local, valor_informado, observacao, valor_compra, data_compra, valor_hoje, data_avaliacao, atualizado_em)
      = (novo.tipo, novo.nome, novo.estado, novo.funciona, novo.marca, novo.modelo, novo.ano, novo.identificacao, novo.km_horas,
         novo.quantidade, novo.unidade, novo.local, novo.valor_informado, novo.observacao, novo.valor_compra, novo.data_compra,
         novo.valor_hoje, novo.data_avaliacao, novo.atualizado_em)
      where id = v_id;
    insert into public.pat_eventos(item_id, tipo, antes, depois, por) values (v_id, 'atualizado', a, d, auth.uid());
  end if;
  return jsonb_build_object('id', v_id, 'criado', false);
end $f$;

create or replace function public.pat_registrar_foto(p_id uuid, p_item uuid, p_caminho text, p_tirada_em timestamptz) returns void
language plpgsql security definer set search_path = public as $f$
declare faz smallint;
begin
  select fazenda_id into faz from public.pat_itens where id = p_item;
  if not found then raise exception 'Item não encontrado'; end if;
  perform pat_interno.exigir(faz);
  insert into public.pat_fotos(id, item_id, caminho, tirada_em, enviado_por) values (p_id, p_item, p_caminho, p_tirada_em, auth.uid())
  on conflict (id) do nothing;
  if found then
    insert into public.pat_eventos(item_id, tipo, depois, por) values (p_item, 'foto', jsonb_build_object('caminho', p_caminho), auth.uid());
  end if;
end $f$;

create or replace function public.pat_duplicados(p_fazenda smallint, p_categoria text, p_tipo text) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
declare dir boolean := pat_interno.e_dir();
begin
  perform pat_interno.exigir(p_fazenda);
  return coalesce((select jsonb_agg(pat_interno.curto(i, dir) order by i.nome) from public.pat_itens i
                   where i.fazenda_id = p_fazenda and i.categoria = p_categoria and i.tipo = p_tipo and i.situacao = 'ativo'), '[]'::jsonb);
end $f$;

create or replace function public.pat_nao_tem(p_fazenda smallint, p_roteiro_id int, p_marcar boolean) returns void
language plpgsql security definer set search_path = public as $f$
begin
  perform pat_interno.exigir(p_fazenda);
  insert into public.pat_roteiro_nao_tem(fazenda_id, roteiro_id, por, ativo) values (p_fazenda, p_roteiro_id, auth.uid(), p_marcar)
  on conflict (fazenda_id, roteiro_id) do update set ativo = excluded.ativo, por = excluded.por, em = now();
end $f$;

-- ---------- Diretoria ----------
create or replace function public.pat_avaliar(p_item uuid, p_valor_compra numeric, p_data_compra date, p_valor_hoje numeric, p_data_avaliacao date) returns void
language plpgsql security definer set search_path = public as $f$
declare velho public.pat_itens;
begin
  perform pat_interno.exigir_dir();
  select * into velho from public.pat_itens where id = p_item for update;
  if not found then raise exception 'Item não encontrado'; end if;
  update public.pat_itens set valor_compra = p_valor_compra, data_compra = p_data_compra, valor_hoje = p_valor_hoje,
    data_avaliacao = coalesce(p_data_avaliacao, current_date), atualizado_em = now() where id = p_item;
  insert into public.pat_eventos(item_id, tipo, antes, depois, por) values (p_item, 'avaliado',
    jsonb_build_object('valor_compra', velho.valor_compra, 'data_compra', velho.data_compra, 'valor_hoje', velho.valor_hoje, 'data_avaliacao', velho.data_avaliacao),
    jsonb_build_object('valor_compra', p_valor_compra, 'data_compra', p_data_compra, 'valor_hoje', p_valor_hoje, 'data_avaliacao', coalesce(p_data_avaliacao, current_date)),
    auth.uid());
end $f$;

create or replace function public.pat_conferir(p_item uuid, p_ok boolean) returns void
language plpgsql security definer set search_path = public as $f$
begin
  perform pat_interno.exigir_dir();
  update public.pat_itens set conferido = p_ok where id = p_item and conferido is distinct from p_ok;
  if found then
    insert into public.pat_eventos(item_id, tipo, depois, por) values (p_item, 'conferido', jsonb_build_object('conferido', p_ok), auth.uid());
  end if;
end $f$;

create or replace function public.pat_lista(p_filtros jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
declare res jsonb;
begin
  perform pat_interno.exigir_dir();
  with sel as (
    select i.* from public.pat_itens i
    where (p_filtros->>'fazenda_id' is null or i.fazenda_id = (p_filtros->>'fazenda_id')::smallint)
      and (p_filtros->>'categoria' is null or i.categoria = p_filtros->>'categoria')
      and (p_filtros->>'estado' is null or i.estado = p_filtros->>'estado')
      and (p_filtros->>'conferido' is null or i.conferido = (p_filtros->>'conferido')::boolean)
      and i.situacao = coalesce(p_filtros->>'situacao', 'ativo'))
  select jsonb_build_object(
    'itens', coalesce(jsonb_agg(to_jsonb(s) || jsonb_build_object('fazenda', f.nome,
               'foto_caminho', (select caminho from public.pat_fotos p where p.item_id = s.id and p.ativo order by coalesce(p.tirada_em, p.enviado_em) desc limit 1))
               order by f.id, s.categoria, s.tipo, s.nome), '[]'::jsonb),
    'totais', jsonb_build_object('qtd', count(s.id), 'valor_compra', coalesce(sum(s.valor_compra), 0), 'valor_hoje', coalesce(sum(s.valor_hoje), 0)))
  into res
  from sel s join public.pat_fazendas f on f.id = s.fazenda_id;
  return res;
end $f$;

create or replace function public.pat_usuarios_lista() returns jsonb
language plpgsql stable security definer set search_path = public as $f$
begin
  perform pat_interno.exigir_dir();
  return coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'nome', u.nome, 'usuario', u.usuario, 'papel', u.papel, 'ativo', u.ativo,
            'criado_em', u.criado_em,
            'fazendas', coalesce((select jsonb_agg(uf.fazenda_id order by uf.fazenda_id) from public.pat_usuario_fazenda uf
                                  where uf.usuario_id = u.id and uf.ativo), '[]'::jsonb)) order by u.ativo, u.nome)
          from public.pat_usuarios u), '[]'::jsonb);
end $f$;

create or replace function public.pat_liberar_usuario(p_id uuid, p_ativo boolean, p_papel text, p_fazendas smallint[]) returns void
language plpgsql security definer set search_path = public as $f$
begin
  perform pat_interno.exigir_dir();
  if p_id = auth.uid() and (not p_ativo or p_papel <> 'diretoria') then raise exception 'Você não pode tirar o seu próprio acesso'; end if;
  update public.pat_usuarios set ativo = p_ativo, papel = p_papel where id = p_id;
  if not found then raise exception 'Usuário não encontrado'; end if;
  update public.pat_usuario_fazenda set ativo = (fazenda_id = any (coalesce(p_fazendas, '{}'))) where usuario_id = p_id;
  insert into public.pat_usuario_fazenda(usuario_id, fazenda_id)
    select p_id, f from unnest(coalesce(p_fazendas, '{}')) f
    on conflict (usuario_id, fazenda_id) do update set ativo = true;
end $f$;

-- Permissões: só quem entrou (authenticated)
revoke execute on function public.pat_cadastrar(text, text), public.pat_eu(), public.pat_resumo(smallint), public.pat_categoria(smallint, text),
  public.pat_item(uuid), public.pat_salvar_item(jsonb), public.pat_registrar_foto(uuid, uuid, text, timestamptz),
  public.pat_duplicados(smallint, text, text), public.pat_nao_tem(smallint, int, boolean),
  public.pat_avaliar(uuid, numeric, date, numeric, date), public.pat_conferir(uuid, boolean), public.pat_lista(jsonb),
  public.pat_usuarios_lista(), public.pat_liberar_usuario(uuid, boolean, text, smallint[]) from anon, public;
grant execute on function public.pat_cadastrar(text, text), public.pat_eu(), public.pat_resumo(smallint), public.pat_categoria(smallint, text),
  public.pat_item(uuid), public.pat_salvar_item(jsonb), public.pat_registrar_foto(uuid, uuid, text, timestamptz),
  public.pat_duplicados(smallint, text, text), public.pat_nao_tem(smallint, int, boolean),
  public.pat_avaliar(uuid, numeric, date, numeric, date), public.pat_conferir(uuid, boolean), public.pat_lista(jsonb),
  public.pat_usuarios_lista(), public.pat_liberar_usuario(uuid, boolean, text, smallint[]) to authenticated;
