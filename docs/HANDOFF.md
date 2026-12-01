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

## Tela (`index.html`, uma página, JS puro)
- Seções no código: BASE, ENTRAR, INICIO, ROTEADOR, FOTO, FILA, CATEGORIA, ITEM, FORMULÁRIO, DIRETORIA, USUARIOS.
- Rotas: `#/` início · `#/cat/<categoria>` · `#/item/<id>` · `#/novo/<categoria>?tipo=` · `#/editar/<id>` · `#/diretoria` · `#/usuarios`.
- Login: usuário vira e-mail interno `brunovian28+<usuario>@gmail.com` (`emailDe`; o Supabase recusa domínio falso como .local — decisão do Bruno 01/12/2026). O Auth precisa aceitar cadastro sem confirmação de e-mail.
- Fazenda escolhida fica em `localStorage.pat_fazenda`. Último `pat_eu` e roteiro/itens de cada categoria ficam guardados para abrir sem sinal.
- **Sem sinal:** todo salvar passa pela fila (IndexedDB `pat_fila`: `itens` e `fotos`). `enviarFila()` manda item → foto (Storage `<fazenda>/<item>/<foto>.jpg`, upsert) → `pat_registrar_foto`. Roda ao abrir, no evento `online` e a cada 60 s. Selo no topo: ✔ tudo enviado / ☁ N na fila / ⚠ erro.
- `sw.js` guarda `index.html` e `vendor/supabase.js` (rede primeiro, cache sem rede). Ao mudar arquivos do app não precisa mexer no `sw.js`; ao acrescentar arquivo novo, pôr em `ARQUIVOS` e trocar `CACHE`.
- `vendor/supabase.js` = @supabase/supabase-js 2.118.0 (UMD), copiado do npm.
- Envio seguro: a fila só apaga o item se ele não mudou durante o envio (campo `em`, `idbSeIgual`); edição feita no meio do envio vai na volta seguinte.
- Chamadas com tempo limite (`rpc(nome, args, ms)`, padrão 10 s; duplicados/categoria 4–5 s). Sessão vencida sem sinal: abre com o último `pat_eu` guardado (espera no máximo 4 s pela renovação).
- Ao entrar, `preCarregar()` guarda todas as categorias de todas as fazendas do usuário (para funcionar sem sinal).
- Rascunho do formulário (IndexedDB `rascunho`, chave `atual`, com as fotos) volta se a página recarregar (Android ao abrir a câmera); some ao salvar.
- Selo ⚠: tocar abre a lista do que o servidor recusou ("Tentar de novo" / "Descartar" com confirmação). Foto recusada 5 vezes para de ser reenviada sozinha.
- Login que ficou sem cadastro: a tela pede só o nome (`pat_cadastrar`). O usuário é tirado do e-mail do login no servidor (migration 04).
- Fotos reduzidas no celular (`reduzirFoto`: JPEG, lado maior 1600 px, qualidade 0,8).

## Testes
- SQL: `sql/teste_NN_*.sql` rodados pelo `execute_sql`. Terminam com `raise exception 'OK-ROLLBACK'` (nada grava). Sucesso = só essa mensagem.
- Tela: Playwright em `Documents/Claude/Faz. Toca da Vaca/_testes/patrimonio/` (fora do repositório). `node teste_tela.mjs [t3 t4 t5 t6]`. Sobe um servidor local com o repositório e simula o Supabase (rotas `*.supabase.co`); `db.offline = true` + `ctx.setOffline(true)` simula sem sinal.

## Decisões
- 01/12/2026 (Bruno): o projeto Supabase é compartilhado com tabelas de vendas que estão abertas para a chave pública (anon). A chave publicável no site expõe essas tabelas. Bruno avisado; decidiu seguir assim por ora ("não tem dados sensíveis por hora"). Rever antes de pôr dados sensíveis.
- 01/12/2026: itens sem fazenda na planilha do levantamento (aba Máquinas, linhas 8–22) foram carregados na Toca da Vaca.
- 01/12/2026 (Bruno): valor de hoje é posto à mão pela diretoria; funcionário pode informar valor, opcional; fazenda escolhida no alto, categoria antes do item; funcionário vê o inventário inteiro (sem valores) e atualiza o mesmo item.
