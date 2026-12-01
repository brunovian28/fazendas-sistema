# Como o sistema funciona

## Banco (Supabase `ksniedeilzwngtsjnvev`, tabelas `pat_*`)
- `pat_fazendas` (1 Toca da Vaca, 2 Vó Moisés) · `pat_usuarios` (papel `funcionario`/`diretoria`, entra inativo) · `pat_usuario_fazenda`.
- `pat_roteiro`: o que costuma ter em cada categoria (`maquinas`, `implementos`, `equipamentos`, `benfeitorias`). `pat_roteiro_nao_tem`: o funcionário marcou "não tem nesta fazenda".
- `pat_itens`: o patrimônio. `id` é gerado no celular (fila sem sinal reenvia sem duplicar). `situacao` ativo/baixado/duplicado. Valores da diretoria: `valor_compra`, `data_compra`, `valor_hoje`, `data_avaliacao`. Do funcionário: `valor_informado`.
- `pat_fotos` (Storage, bucket privado `pat-fotos`, caminho `<fazenda>/<item>/<foto>.jpg`) · `pat_eventos` (histórico: criado, atualizado, foto, avaliado, conferido).
- RLS ligada sem policy: a tela só usa RPCs `security definer`. Funções de apoio em `pat_interno`: `papel()`, `ativo()`, `fazendas()`.

## RPCs (todas `security definer`, só `authenticated`)
- Erros padrão: "Usuário aguardando liberação da diretoria", "Sem acesso a esta fazenda", "Só a diretoria pode fazer isso".
- Usuário: `pat_cadastrar(nome, usuario)` (logo após o signUp, entra inativo) · `pat_eu()`.
- Funcionário e diretoria: `pat_resumo(fazenda)` · `pat_categoria(fazenda, categoria)` (roteiro + itens) · `pat_item(id)` (fotos; diretoria também eventos) · `pat_salvar_item(jsonb)` (upsert pelo id; reenvio igual não muda nada; funcionário só grava campos livres) · `pat_registrar_foto(id, item, caminho, tirada_em)` (idempotente) · `pat_duplicados(fazenda, categoria, tipo)` · `pat_nao_tem(fazenda, roteiro_id, marcar)`.
- Só diretoria: `pat_avaliar(item, valor_compra, data_compra, valor_hoje, data_avaliacao)` · `pat_conferir(item, ok)` · `pat_lista(filtros)` (itens + totais, só `situacao='ativo'` por padrão) · `pat_usuarios_lista()` · `pat_liberar_usuario(id, ativo, papel, fazendas[])`.
- Funcionário nunca recebe `valor_compra`, `data_compra`, `valor_hoje`, `data_avaliacao` (`pat_interno.completo`/`curto`).
- Advisors: o aviso "authenticated pode executar SECURITY DEFINER" é intencional (mesmo padrão da Dom Gabriel). Nenhuma função `pat_*` pode ficar executável por `anon`.

## Testes
- SQL: `sql/teste_NN_*.sql` rodados pelo `execute_sql`. Terminam com `raise exception 'OK-ROLLBACK'` (nada grava). Sucesso = só essa mensagem.
- Tela: Playwright em `Documents/Claude/Faz. Toca da Vaca/_testes/patrimonio/` (fora do repositório), supabase mockado. `node teste_tela.mjs`.

## Decisões
- 01/12/2026 (Bruno): valor de hoje é posto à mão pela diretoria; funcionário pode informar valor, opcional; fazenda escolhida no alto, categoria antes do item; funcionário vê o inventário inteiro (sem valores) e atualiza o mesmo item.
