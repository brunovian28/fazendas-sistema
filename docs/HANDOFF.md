# Como o sistema funciona

## Banco (Supabase `ksniedeilzwngtsjnvev`, tabelas `pat_*`)
- `pat_fazendas` (1 Toca da Vaca, 2 Vó Moisés) · `pat_usuarios` (papel `funcionario`/`diretoria`, entra inativo) · `pat_usuario_fazenda`.
- `pat_roteiro`: o que costuma ter em cada categoria (`maquinas`, `implementos`, `equipamentos`, `benfeitorias`). `pat_roteiro_nao_tem`: o funcionário marcou "não tem nesta fazenda".
- `pat_itens`: o patrimônio. `id` é gerado no celular (fila sem sinal reenvia sem duplicar). `situacao` ativo/baixado/duplicado. Valores da diretoria: `valor_compra`, `data_compra`, `valor_hoje`, `data_avaliacao`. Do funcionário: `valor_informado`.
- `pat_fotos` (Storage, bucket privado `pat-fotos`, caminho `<fazenda>/<item>/<foto>.jpg`) · `pat_eventos` (histórico: criado, atualizado, foto, avaliado, conferido).
- RLS ligada sem policy: a tela só usa RPCs `security definer`. Funções de apoio em `pat_interno`: `papel()`, `ativo()`, `fazendas()`.

## Testes
- SQL: `sql/teste_NN_*.sql` rodados pelo `execute_sql`. Terminam com `raise exception 'OK-ROLLBACK'` (nada grava). Sucesso = só essa mensagem.
- Tela: Playwright em `Documents/Claude/Faz. Toca da Vaca/_testes/patrimonio/` (fora do repositório), supabase mockado. `node teste_tela.mjs`.

## Decisões
- 01/12/2026 (Bruno): valor de hoje é posto à mão pela diretoria; funcionário pode informar valor, opcional; fazenda escolhida no alto, categoria antes do item; funcionário vê o inventário inteiro (sem valores) e atualiza o mesmo item.
