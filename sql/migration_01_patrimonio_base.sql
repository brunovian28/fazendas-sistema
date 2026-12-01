-- Migration 01 – base do módulo Patrimônio (tabelas pat_*, segurança, bucket de fotos)
-- Projeto Supabase ksniedeilzwngtsjnvev. Não toca nas tabelas de vendas que já existem.

create schema if not exists pat_interno;

create table public.pat_fazendas (
  id smallint primary key,
  nome text not null unique,
  ativo boolean not null default true
);
insert into public.pat_fazendas(id, nome) values (1, 'Toca da Vaca'), (2, 'Vó Moisés');

create table public.pat_usuarios (
  id uuid primary key references auth.users(id),
  nome text not null,
  usuario text not null unique,
  papel text not null default 'funcionario' check (papel in ('funcionario','diretoria')),
  ativo boolean not null default false,
  criado_em timestamptz not null default now()
);

create table public.pat_usuario_fazenda (
  usuario_id uuid not null references public.pat_usuarios(id),
  fazenda_id smallint not null references public.pat_fazendas(id),
  primary key (usuario_id, fazenda_id)
);

create table public.pat_roteiro (
  id serial primary key,
  categoria text not null check (categoria in ('maquinas','implementos','equipamentos','benfeitorias')),
  grupo text,
  tipo text not null,
  unidade text not null default 'un',
  ordem int not null,
  ativo boolean not null default true,
  unique (categoria, tipo)
);

create table public.pat_itens (
  id uuid primary key,
  fazenda_id smallint not null references public.pat_fazendas(id),
  categoria text not null check (categoria in ('maquinas','implementos','equipamentos','benfeitorias')),
  tipo text not null,
  nome text not null,
  estado text check (estado in ('bom','regular','ruim','nao_presta')),
  funciona text check (funciona in ('sim','parcial','nao')),
  marca text, modelo text, ano int, identificacao text, km_horas numeric,
  quantidade numeric, unidade text, local text,
  valor_informado numeric, observacao text,
  valor_compra numeric, data_compra date, valor_hoje numeric, data_avaliacao date,
  conferido boolean not null default false,
  situacao text not null default 'ativo' check (situacao in ('ativo','baixado','duplicado')),
  criado_por uuid references public.pat_usuarios(id),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
create index pat_itens_faz_cat on public.pat_itens(fazenda_id, categoria, tipo);

create table public.pat_fotos (
  id uuid primary key,
  item_id uuid not null references public.pat_itens(id),
  caminho text not null,
  tirada_em timestamptz,
  enviado_por uuid references public.pat_usuarios(id),
  enviado_em timestamptz not null default now(),
  ativo boolean not null default true
);
create index pat_fotos_item on public.pat_fotos(item_id);

create table public.pat_eventos (
  id bigserial primary key,
  item_id uuid not null references public.pat_itens(id),
  tipo text not null,
  antes jsonb, depois jsonb,
  por uuid references public.pat_usuarios(id),
  em timestamptz not null default now()
);
create index pat_eventos_item on public.pat_eventos(item_id);

create table public.pat_roteiro_nao_tem (
  fazenda_id smallint not null references public.pat_fazendas(id),
  roteiro_id int not null references public.pat_roteiro(id),
  por uuid references public.pat_usuarios(id),
  em timestamptz not null default now(),
  primary key (fazenda_id, roteiro_id)
);

-- RLS ligada e sem policy: a tela só usa RPCs security definer
alter table public.pat_fazendas enable row level security;
alter table public.pat_usuarios enable row level security;
alter table public.pat_usuario_fazenda enable row level security;
alter table public.pat_roteiro enable row level security;
alter table public.pat_itens enable row level security;
alter table public.pat_fotos enable row level security;
alter table public.pat_eventos enable row level security;
alter table public.pat_roteiro_nao_tem enable row level security;

-- Funções de apoio
create or replace function pat_interno.papel() returns text
language sql stable security definer set search_path = public as $f$
  select papel from public.pat_usuarios where id = auth.uid() and ativo
$f$;

create or replace function pat_interno.ativo() returns boolean
language sql stable security definer set search_path = public as $f$
  select coalesce((select ativo from public.pat_usuarios where id = auth.uid()), false)
$f$;

create or replace function pat_interno.fazendas() returns smallint[]
language sql stable security definer set search_path = public as $f$
  select case
    when pat_interno.papel() = 'diretoria' then (select array_agg(id order by id) from public.pat_fazendas where ativo)
    when pat_interno.ativo() then (select coalesce(array_agg(fazenda_id order by fazenda_id), '{}') from public.pat_usuario_fazenda where usuario_id = auth.uid())
    else '{}'::smallint[] end
$f$;

grant usage on schema pat_interno to authenticated;
revoke execute on all functions in schema pat_interno from public, anon;
grant execute on all functions in schema pat_interno to authenticated;

-- Bucket privado de fotos: caminho <fazenda_id>/<item_id>/<foto_id>.jpg
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('pat-fotos', 'pat-fotos', false, 5242880, array['image/jpeg']);

create policy pat_fotos_insere on storage.objects for insert to authenticated
  with check (bucket_id = 'pat-fotos' and ((storage.foldername(name))[1])::smallint = any (pat_interno.fazendas()));
create policy pat_fotos_atualiza on storage.objects for update to authenticated
  using (bucket_id = 'pat-fotos' and ((storage.foldername(name))[1])::smallint = any (pat_interno.fazendas()));
create policy pat_fotos_le on storage.objects for select to authenticated
  using (bucket_id = 'pat-fotos' and ((storage.foldername(name))[1])::smallint = any (pat_interno.fazendas()));

-- Roteiro (o que costuma ter em cada categoria)
insert into public.pat_roteiro(categoria, grupo, tipo, unidade, ordem) values
 ('benfeitorias','Casas e alojamentos','Casa sede','un',1),
 ('benfeitorias','Casas e alojamentos','Casa de funcionário','un',2),
 ('benfeitorias','Casas e alojamentos','Alojamento','un',3),
 ('benfeitorias','Escritórios e galpões','Escritório','un',4),
 ('benfeitorias','Escritórios e galpões','Barracão / galpão','un',5),
 ('benfeitorias','Escritórios e galpões','Depósito (sal, ração, insumos)','un',6),
 ('benfeitorias','Currais e manejo','Curral','un',7),
 ('benfeitorias','Currais e manejo','Brete','un',8),
 ('benfeitorias','Currais e manejo','Tronco de contenção','un',9),
 ('benfeitorias','Currais e manejo','Balança','un',10),
 ('benfeitorias','Currais e manejo','Embarcadouro','un',11),
 ('benfeitorias','Currais e manejo','Cochos (sal / ração)','un',12),
 ('benfeitorias','Cercas e pastagens','Cercas','km',13),
 ('benfeitorias','Cercas e pastagens','Porteiras','un',14),
 ('benfeitorias','Cercas e pastagens','Pastos / piquetes','un',15),
 ('benfeitorias','Água','Bebedouros','un',16),
 ('benfeitorias','Água','Caixas d''água','un',17),
 ('benfeitorias','Água','Poços','un',18),
 ('benfeitorias','Energia e abastecimento','Rede elétrica','km',19),
 ('benfeitorias','Energia e abastecimento','Rede de água (encanamento)','m',20),
 ('benfeitorias','Estradas e outras','Estradas internas','km',21),
 ('benfeitorias','Estradas e outras','Pontes / mata-burros','un',22),
 ('maquinas',null,'Trator','un',1),
 ('maquinas',null,'Caminhonete / carro','un',2),
 ('maquinas',null,'Caminhão','un',3),
 ('maquinas',null,'Moto','un',4),
 ('maquinas',null,'Carreta / reboque','un',5),
 ('implementos',null,'Roçadeira','un',1),
 ('implementos',null,'Grade','un',2),
 ('implementos',null,'Plantadeira','un',3),
 ('implementos',null,'Pulverizador','un',4),
 ('implementos',null,'Carreta agrícola','un',5),
 ('implementos',null,'Concha / lâmina','un',6),
 ('equipamentos',null,'Gerador','un',1),
 ('equipamentos',null,'Bomba d''água','un',2),
 ('equipamentos',null,'Motosserra','un',3),
 ('equipamentos',null,'Solda','un',4),
 ('equipamentos',null,'Compressor','un',5),
 ('equipamentos',null,'Placa solar','un',6);
