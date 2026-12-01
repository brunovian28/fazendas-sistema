# Patrimônio das Fazendas – Etapa 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Funcionário lança e atualiza o patrimônio da fazenda pelo celular (com foto, roteiro, sem sinal) e a diretoria vê tudo com valores, a tempo do levantamento de 10/12/2026.

**Architecture:** Uma página `index.html` (JS puro + supabase-js via CDN) publicada no GitHub Pages; banco no Supabase pessoal do Bruno, tabelas `pat_*` com RLS, a tela só fala com RPCs `security definer`. Fotos em bucket privado do Storage. Fila offline em IndexedDB com id gerado no celular (reenvio idempotente).

**Tech Stack:** HTML/CSS/JS sem build · @supabase/supabase-js@2 (jsdelivr, versão fixa) · Postgres 17 (Supabase `ksniedeilzwngtsjnvev`) · Playwright (testes de tela, fora do repositório, como na Dom Gabriel).

**Spec:** `docs/superpowers/specs/2026-12-01-patrimonio-design.md`

## Global Constraints

- Mesmo padrão da Dom Gabriel (`Documents/Claude/Dom Gabriel/dom-gabriel-sistema`: `CLAUDE.md`, `docs/HANDOFF.md` seção Testes e regras de RPC). Ler antes de começar.
- Projeto Supabase `ksniedeilzwngtsjnvev`. **Não tocar** nas tabelas existentes (`vendas_*`, `metas_*`, `fluxo_*` etc.). Tudo novo com prefixo `pat_`.
- Sem DELETE: baixar/mudar grava histórico; flags `ativo`.
- Toda função `public.pat_*` nova: `security definer`, `set search_path = public`, termina com `revoke execute ... from anon, public;` + `grant execute ... to authenticated;`. Depois de cada migration, `get_advisors(security)` sem aviso de `anon`.
- Repositório público: nunca commitar dados, valores, nomes de funcionários, senhas, `service_role`. A chave publishable no HTML é pública por desenho.
- Funcionário **nunca** recebe `valor_compra`, `data_compra`, `valor_hoje` nas respostas das RPCs (o filtro é no banco, não na tela).
- Português simples na tela, botões grandes (mín. 48 px de altura), 390 px de largura sem rolagem horizontal.
- Categorias (código → rótulo): `maquinas` → "Máquinas e veículos", `implementos` → "Implementos", `equipamentos` → "Equipamentos", `benfeitorias` → "Benfeitorias".
- Estado: `bom`/`regular`/`ruim`/`nao_presta` → Bom/Regular/Ruim/Não presta. Funciona: `sim`/`parcial`/`nao`.
- Login: usuário + senha; e-mail interno = `<usuario minúsculo sem acento>@fazendas.local`. Usuário novo entra inativo.
- Migrations em `sql/migration_NN_nome.sql`, numeradas a partir de 01.

## Review Focus

1. **Envio repetido sem sinal**: o mesmo item reenviado 2× (internet caiu no meio) não pode virar 2 itens → RPC idempotente pelo `id` gerado no celular (teste na Task 2).
2. **Funcionário tenta ler valores** chamando a RPC direto ou a tabela → nada de valor volta (teste na Task 2; RLS fechada na Task 1).
3. **Foto grande do celular (8–12 MB) ou várias seguidas** → reduzida antes de guardar/enviar, fila não trava (teste na Task 5).
4. **Fechar o app com itens na fila** → ao abrir de novo, a fila continua e envia (teste na Task 5).
5. **Funcionário de uma fazenda vendo/lançando na outra** → só fazendas liberadas para ele (teste na Task 2).

---

### Task 1: Repositório, banco e segurança

**Files:**
- Create: `sistema-fazendas/README.md`, `CLAUDE.md`, `docs/HANDOFF.md`, `docs/ALTERACOES.md`, `.nojekyll`
- Create: `sql/migration_01_patrimonio_base.sql`
- Test: `sql/teste_01_base.sql`

**Interfaces:**
- Produces tabelas:
  - `pat_fazendas(id smallint pk, nome text unique, ativo bool)` com seed: 1 'Toca da Vaca', 2 'Vó Moisés'.
  - `pat_usuarios(id uuid pk → auth.users, nome text, usuario text unique, papel text check in ('funcionario','diretoria'), ativo bool default false, criado_em timestamptz)`.
  - `pat_usuario_fazenda(usuario_id uuid, fazenda_id smallint, pk(usuario_id,fazenda_id))`.
  - `pat_roteiro(id serial pk, categoria text, tipo text, ordem int, ativo bool)` — seed da Task 1 Step 3.
  - `pat_itens(id uuid pk /*gerado no celular*/, fazenda_id, categoria, tipo, nome, estado, funciona, marca, modelo, ano int, identificacao text /*placa/série*/, km_horas numeric, quantidade numeric, unidade text, local text, valor_informado numeric, observacao text, valor_compra numeric, data_compra date, valor_hoje numeric, data_avaliacao date, conferido bool default false, situacao text default 'ativo' check in ('ativo','baixado','duplicado'), criado_por uuid, criado_em, atualizado_em)`.
  - `pat_fotos(id uuid pk, item_id uuid, caminho text /*storage*/, tirada_em timestamptz, enviado_por uuid, ativo bool)`.
  - `pat_eventos(id bigserial, item_id uuid, tipo text /*criado, atualizado, foto, avaliado, conferido*/, antes jsonb, depois jsonb, por uuid, em timestamptz)`.
  - `pat_roteiro_nao_tem(fazenda_id, roteiro_id, por, em, pk(fazenda_id, roteiro_id))`.
  - Funções `interno`-like (schema `pat_interno`): `pat_interno.papel() → text`, `pat_interno.ativo() → bool`, `pat_interno.fazendas() → smallint[]` (diretoria = todas).
  - Bucket Storage `pat-fotos` privado; policy: `authenticated` ativo insere em `<fazenda_id>/<item_id>/<foto_id>.jpg` se a fazenda está nas dele; lê se a fazenda está nas dele.
- RLS ligada em todas as `pat_*`, **sem** policy de select/insert/update para `authenticated` (tudo via RPC).

- [ ] **Step 1:** Criar a pasta como repositório git (`git init`, branch `main`) com README (links), CLAUDE.md (copiar regras da Dom Gabriel adaptando nomes/projeto) e docs vazios com cabeçalho.
- [ ] **Step 2: Teste que falha** `sql/teste_01_base.sql`: bloco `do $$ ... raise exception 'OK-ROLLBACK' $$` que confere: existem 2 fazendas; `pat_itens` tem RLS ligada; um JWT `authenticated` (`set_config('request.jwt.claims', ...)`) que faz `select count(*) from pat_itens` recebe 0 linhas mesmo com 1 item inserido pelo bloco; bucket `pat-fotos` existe com `public=false`.
- [ ] **Step 3:** Rodar via `execute_sql` → falha (tabelas não existem).
- [ ] **Step 4:** Escrever e aplicar `migration_01` (`apply_migration`). Seed do roteiro: benfeitorias = os itens da aba Infraestrutura da Claude Sheet `X6vwQvsgnuMyEZyQ8XN19Q` (ler C2:C23 e B2:B23 com o conector Claude Docs, workbook `ac96b6c3-95e9`); máquinas = Trator, Caminhonete/carro, Caminhão, Moto, Carreta/reboque; implementos = Roçadeira, Grade, Plantadeira, Pulverizador, Carreta agrícola, Concha/lâmina; equipamentos = Gerador, Bomba d'água, Motosserra, Balança, Tronco de contenção, Solda, Compressor, Placa solar.
- [ ] **Step 5:** Rodar o teste → só `OK-ROLLBACK`. Rodar `get_advisors(security)` → sem aviso novo de `pat_*`.
- [ ] **Step 6:** Commit `feat: base do banco do patrimônio` + linha em ALTERACOES.

### Task 2: RPCs do funcionário e da diretoria

**Files:**
- Create: `sql/migration_02_rpcs.sql`, Test: `sql/teste_02_rpcs.sql`

**Interfaces (todas `public`, `jsonb` de retorno, checam `pat_interno.ativo()` e a fazenda):**
- `pat_cadastrar(p_nome text, p_usuario text) → void` — chamada logo após o `signUp`; cria `pat_usuarios` inativo, papel `funcionario`.
- `pat_eu() → {nome, papel, ativo, fazendas:[{id,nome}]}`.
- `pat_resumo(p_fazenda smallint) → {categorias:[{categoria, itens int}]}`.
- `pat_categoria(p_fazenda, p_categoria) → {roteiro:[{roteiro_id, tipo, itens int, nao_tem bool}], itens:[ITEM_CURTO]}`; ITEM_CURTO = `{id, tipo, nome, estado, funciona, identificacao, foto_caminho, foto_em}` (+ `valor_hoje`, `conferido` só para diretoria).
- `pat_item(p_id uuid) → ITEM` (campos da tabela; funcionário sem `valor_compra/data_compra/valor_hoje/data_avaliacao`) + `fotos:[{id,caminho,tirada_em}]` + `eventos` (só diretoria).
- `pat_salvar_item(p_item jsonb) → {id, criado bool}` — upsert por `id`: não existe → cria (`criado_em`, evento `criado`); existe → atualiza só as chaves presentes (funcionário não pode gravar chaves de valor da diretoria nem `conferido`/`situacao`), evento `atualizado` com `antes/depois`. Mesmo payload 2× = sem mudança e sem evento novo.
- `pat_registrar_foto(p_id uuid, p_item uuid, p_caminho text, p_tirada_em timestamptz) → void` — idempotente por `p_id`.
- `pat_duplicados(p_fazenda, p_categoria, p_tipo) → [ITEM_CURTO]` (ativos do mesmo tipo).
- `pat_nao_tem(p_fazenda, p_roteiro_id, p_marcar bool) → void`.
- Diretoria: `pat_avaliar(p_item, p_valor_compra, p_data_compra, p_valor_hoje, p_data_avaliacao) → void` (evento `avaliado`), `pat_conferir(p_item, p_ok bool)`, `pat_usuarios_lista() → [...]`, `pat_liberar_usuario(p_id uuid, p_ativo bool, p_papel text, p_fazendas smallint[])`, `pat_lista(p_filtros jsonb) → {itens:[...], totais:{qtd, valor_compra, valor_hoje}}` (filtros: fazenda, categoria, estado, conferido, situacao).

- [ ] **Step 1: Testes que falham** em `teste_02_rpcs.sql` (um bloco com rollback, 3 usuários falsos inseridos no bloco: diretoria, funcionário da fazenda 1, funcionário inativo):
  - funcionário salva o mesmo item 2× → 1 linha em `pat_itens`, 1 evento `criado`, `criado`=true depois false.
  - funcionário chama `pat_item` de item com `valor_hoje=50000` → chave `valor_hoje` ausente; diretoria → 50000.
  - funcionário manda `valor_hoje` no `pat_salvar_item` → valor não muda.
  - funcionário da fazenda 1 chama `pat_categoria(2, ...)` → erro "Sem acesso a esta fazenda".
  - inativo chama `pat_resumo(1)` → erro "Usuário aguardando liberação".
  - `pat_duplicados(1,'maquinas','Trator')` devolve os 2 tratores ativos e não o baixado.
  - `pat_lista` da diretoria soma `valor_hoje` só de `situacao='ativo'`.
- [ ] **Step 2:** Rodar → falha. **Step 3:** Escrever/aplicar `migration_02`. **Step 4:** Rodar → `OK-ROLLBACK`; advisors limpo.
- [ ] **Step 5:** Commit + HANDOFF (lista de RPCs e regras) + ALTERACOES.

### Task 3: Tela – entrar, fazenda e categorias

**Files:**
- Create: `index.html` (seções `// ---------- BASE ----------`, `// ---------- ENTRAR ----------`, `// ---------- INICIO ----------`)
- Test: `_testes/` fora do repositório (`Documents/Claude/Faz. Toca da Vaca/_testes/patrimonio/`), Playwright com supabase mockado como na Dom Gabriel (HANDOFF › Testes).

**Interfaces:**
- Consumes: RPCs da Task 2.
- Produces: `sb` (cliente), `EU` (retorno de `pat_eu`), `fazendaAtual()`/`trocarFazenda(id)` (localStorage `pat_fazenda`, com try/catch), roteador por hash (`#/`, `#/cat/<categoria>`, `#/item/<id>`, `#/novo/<categoria>?tipo=`, `#/diretoria`, `#/usuarios`), `rpc(nome, args)` que mostra erro amigável.

- [ ] **Step 1: Testes que falham:** login com usuário "João Silva" chama `signInWithPassword` com `joao.silva@fazendas.local`; usuário inativo vê "Aguardando liberação da diretoria"; seletor de fazenda no alto mostra só as fazendas dele e lembra a escolha após recarregar; tela inicial mostra as 4 categorias com contagem; em 390 px `scrollWidth <= 390`.
- [ ] **Step 2:** Rodar → falha. **Step 3:** Implementar (Cadastrar = nome, usuário, senha 2×; senha mínima 6). **Step 4:** Rodar → passa.
- [ ] **Step 5:** Commit.

### Task 4: Categoria, roteiro, ficha do item e lançar/atualizar

**Files:** Modify `index.html` (seções `CATEGORIA`, `ITEM`, `FOTO`); Test `_testes/patrimonio/item.spec.js`

**Interfaces:**
- Produces: `reduzirFoto(file: File) → Promise<Blob>` (JPEG, lado maior 1600 px, qualidade 0.8), `novoId() → string` (`crypto.randomUUID`), `salvarItem(item, fotos: Blob[]) → Promise` (entrega para a fila da Task 5).

- [ ] **Step 1: Testes que falham:**
  - Categoria Benfeitorias mostra roteiro com ✔ e contagem nos tipos que têm item, ○ + botão ＋ nos que não têm, e "Não tem nesta fazenda".
  - ＋ em "Curral" abre o novo item com tipo Curral marcado e categoria fixa; campos: Foto, Tipo (botões), Nome, Estado (4 botões), Funciona (3 botões), "Mais detalhes" fechado.
  - Novo "Trator" quando já existem 2 tratores → aparece "Já tem estes tratores aqui: é um deles?". **No alto, primeiro botão, grande e verde: "＋ É OUTRO TRATOR (novo)"** (pedido do Bruno: o mais fácil possível); abaixo, os 2 com foto. Tocar em "É outro" abre o novo item; tocar num deles abre a ficha dele (Atualizar) e não cria item.
  - Ficha → Atualizar → foto nova + estado → salva no **mesmo** id (mock recebe `pat_salvar_item` com o id existente).
  - "Salvar e lançar outro" limpa o formulário e mantém categoria/tipo.
  - Busca na categoria filtra por nome e identificação.
  - `reduzirFoto` com imagem 4000×3000 devolve Blob com lado maior 1600.
- [ ] **Step 2–4:** falha → implementar → passa. **Step 5:** Commit.

### Task 5: Fila sem sinal

**Files:** Modify `index.html` (seção `FILA`); Test `_testes/patrimonio/fila.spec.js`

**Interfaces:**
- Produces: IndexedDB `pat_fila` (stores `itens` {id, payload, tentativas, erro} e `fotos` {id, item_id, blob, tirada_em}); `enfileirar(item, fotos)`, `enviarFila() → Promise<{enviados, faltam}>` (ordem: item → upload foto `pat-fotos/<fazenda>/<item>/<foto>.jpg` com `upsert:true` → `pat_registrar_foto`), dispara em `online`, ao abrir e a cada 60 s; selo no topo "☁ N na fila" / "✔ tudo enviado" / "⚠ erro ao enviar – tocar para tentar".
- Lista da categoria mostra os itens da fila junto (marcados "aguardando envio").

- [ ] **Step 1: Testes que falham:** offline (`context.setOffline(true)`) lança 3 itens com foto → selo "☁ 3 na fila", nenhum RPC chamado; recarregar a página offline → continua 3; voltar online → RPCs chamadas, selo "✔ tudo enviado"; servidor responde erro na 1ª tentativa → reenvia com o mesmo id e não duplica; 5 fotos de 10 MB seguidas não travam (cada uma reduzida antes de guardar).
- [ ] **Step 2–4:** falha → implementar → passa. **Step 5:** Commit.

### Task 6: Diretoria e usuários

**Files:** Modify `index.html` (seções `DIRETORIA`, `USUARIOS`); Test `_testes/patrimonio/diretoria.spec.js`

- [ ] **Step 1: Testes que falham:** só papel diretoria vê o menu "Diretoria"; lista com filtros (fazenda, categoria, estado, conferido) e totais Qtd / Valor de compra / Valor hoje em R$ (pt-BR); ficha do item mostra campos de valor editáveis + data da avaliação, histórico de eventos e fotos antigas; "Conferido" alterna; "Exportar planilha" baixa CSV (`;`, UTF-8 com BOM) com a lista filtrada; Usuários: liberar, papel e fazendas.
- [ ] **Step 2–4:** falha → implementar → passa. **Step 5:** Commit.

### Task 7: Dados existentes, publicação e entrega

**Files:** Create `sql/migration_03_carga_inicial.sql` (gerada por script local com os dados lidos da Claude Sheet — **não commitar** se tiver valores: a carga vai pelo conector e o arquivo no repositório guarda só a estrutura/comentário), `docs/manual/funcionario.md`, `docs/manual/diretoria.md`

- [ ] **Step 1:** Ler a Claude Sheet (abas Máquinas e Veículos A:L e Infraestrutura A:K) e inserir como itens: só linhas com descrição/qtd/estado preenchidos; Cercas Toca da Vaca = benfeitoria "Cercas – 97,3 km", quantidade 97.3, unidade km, observação "Medido pelo mapa do JetBov + corredor desenhado no Google Earth, 01/12/2026". Conferir contagem lida × inserida.
- [ ] **Step 2:** Criar repositório no GitHub do Bruno (`gh repo create fazendas-sistema --public`), push, ligar Pages (branch `main`, raiz). Conferir que o link abre.
- [ ] **Step 3:** Teste de fumaça no link publicado: tela de entrar carrega sem erro no console.
- [ ] **Step 4:** Criar o usuário diretoria do Bruno (ele cadastra pela tela; promover a `diretoria` via SQL no conector, as duas fazendas).
- [ ] **Step 5:** Manuais curtos (linguagem de quem usa, com passo "salvar na tela inicial do celular").
- [ ] **Step 6:** Fechar o Google Forms (`setAcceptingResponses(false)` via Apps Script do Bruno) e apagar o lembrete semanal "Atualizar inventário das fazendas (pedir à Clau)" da agenda — **pedir ok ao Bruno antes** dos dois.
- [ ] **Step 7:** Atualizar memória (`sistema-fazendas-patrimonio.md`) com link publicado; commit final.

## Fora desta etapa (Etapa 2)
Lista para o comprador (relatório com fotos/PDF), baixa com aprovação, transferência entre fazendas, juntar duplicados, pedidos da diretoria ("Pedir foto atualizada").
