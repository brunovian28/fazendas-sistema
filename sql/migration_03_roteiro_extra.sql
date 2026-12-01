-- Migration 03 – tipos novos no roteiro (vieram da planilha do levantamento, 01/12/2026)
-- A carga inicial dos itens (21 máquinas/implementos/equipamentos + Cercas 97,3 km da Toca da Vaca)
-- foi feita direto pelo conector, sem passar pelo repositório (repositório público, sem dados das fazendas).
insert into public.pat_roteiro(categoria, grupo, tipo, unidade, ordem) values
 ('maquinas',null,'Pá carregadeira','un',6),
 ('implementos',null,'Tanque pipa','un',7),
 ('implementos',null,'Furador de cerca','un',8),
 ('equipamentos',null,'Guincho','un',7),
 ('equipamentos',null,'Tanque de combustível','un',8)
on conflict (categoria, tipo) do nothing;
