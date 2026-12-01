# Sistema das Fazendas — instruções para a Claude

Dono: **Bruno** (direção). Mesmo jeito do sistema da Dom Gabriel (`Documents/Claude/Dom Gabriel/dom-gabriel-sistema`): uma página HTML + Supabase + GitHub Pages.

## Ao começar qualquer conversa
1. `git pull` do `main`.
2. Ler `docs/ALTERACOES.md`, `docs/HANDOFF.md` e o plano/design em `docs/superpowers/`.
3. Conferir no Supabase (projeto `ksniedeilzwngtsjnvev`) as migrations aplicadas e comparar com `sql/`.

## Ao terminar qualquer alteração
1. Testar (ver "Testes" em `docs/HANDOFF.md`).
2. Commit e push no `main` (GitHub Pages publica em ~1 min).
3. Linha **no topo** da tabela de `docs/ALTERACOES.md`: data · o que mudou · migration · commit.
4. Mudou regra, tabela, RPC ou tela: atualizar `docs/HANDOFF.md`. Mudou o que a pessoa vê: atualizar `docs/manual/`.

## Regras
- **Faça, não mostre.** Edite, teste, commit, push; banco pelo conector (`apply_migration`). Nunca pedir para o Bruno copiar e colar código ou SQL.
- **O projeto Supabase é compartilhado** com tabelas de vendas da Dom Gabriel (`vendas_*`, `metas_*`, `fluxo_*`...). **Nunca mexer nelas.** Tudo deste sistema usa o prefixo `pat_` (e o schema `pat_interno`).
- Migrations em `sql/migration_NN_nome.sql`, em sequência.
- Regra de negócio nova é decisão do Bruno: perguntar antes e registrar em "Decisões" do HANDOFF.
- **Repositório público.** Nunca commitar dados das fazendas, valores, nomes de funcionários, senhas ou a chave `service_role`. A chave publishable no HTML é pública por desenho; a segurança está no RLS e nas RPCs.
- Sem DELETE: gravar com histórico (`pat_eventos`), marcar `situacao`/`ativo`.
- Funcionário nunca recebe valores da diretoria (`valor_compra`, `data_compra`, `valor_hoje`, `data_avaliacao`): o filtro é no banco.
