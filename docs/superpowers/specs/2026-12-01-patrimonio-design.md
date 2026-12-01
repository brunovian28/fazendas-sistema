# Sistema das Fazendas – Módulo Patrimônio (design)

Data: 01/12/2026 · Dono: Bruno · Status: aprovado pelo Bruno em 01/12/2026

## 1. Para que serve

Cadastro do **patrimônio** das fazendas (Vó Moisés e Toca da Vaca, outras no futuro): máquinas, veículos, implementos, equipamentos e benfeitorias. A diretoria precisa saber **tudo o que existe, quanto custou e quanto vale hoje**. O teste de fogo: "vamos vender a fazenda, manda a lista para o comprador". O sistema gera essa lista pronta, com fotos.

Hoje esse cadastro não existe. O **primeiro levantamento** (Circular 001/2026, prazo 10/12/2026) será feito pelos funcionários de cada fazenda, andando e lançando item por item no celular. Depois vem o dia a dia: entrou, saiu, vendeu, quebrou, mudou de fazenda.

É a primeira peça de um sistema próprio das fazendas que pode crescer (financeiro, quem sabe substituir partes do JetBov).

## 2. Objetivos, não objetivos e o que seria fracasso

**Objetivos**
- Funcionário com pouca prática em computador consegue lançar 20 itens seguidos no celular, com foto, sem ajuda.
- Diretoria vê o patrimônio por fazenda e categoria, com valor de compra, valor hoje e total.
- Relatório "Lista para o comprador" por fazenda, com fotos, imprimível/PDF.
- Nada é apagado: baixa e mudanças ficam no histórico.

**Não objetivos (agora)**
- Estoque de consumo (sal, ração, remédio, combustível) e animais: ficam no JetBov.
- Depreciação automática: o valor de hoje é **posto à mão** pela diretoria (decisão do Bruno, 01/12/2026).
- Financeiro, manutenção, abastecimento: módulos futuros.

**Seria fracasso se**
- O funcionário desistir porque é lento, confuso ou não funciona sem sinal no campo.
- O funcionário enxergar os valores da diretoria.
- Foto ou lançamento se perder sem ninguém saber.

## 3. Restrições

- Mesmo jeito do sistema da Dom Gabriel (decisão do Bruno): página HTML única + Supabase, publicada no GitHub Pages.
- Banco: projeto Supabase pessoal do Bruno (`ksniedeilzwngtsjnvev`, "brunovian28@gmail.com's Project"), numa área separada das tabelas de vendas que já estão lá (decisão do Bruno). Os dois projetos gratuitos estão em uso. Dá para mudar de lugar no futuro.
- Repositório público (GitHub Pages gratuito): nenhum dado, valor, senha ou chave secreta no repositório. Fotos e valores ficam só no Supabase, protegidos por login e RLS.
- Sedes têm Wi-Fi; no campo o sinal é fraco ou não existe.

## 4. Caminhos considerados

| Caminho | Prós | Contras | Escolha |
|---|---|---|---|
| **A) Sistema próprio (HTML + Supabase + GitHub Pages), igual à Dom Gabriel** | Cara de app no celular, login e papéis, fotos, relatório, cresce para financeiro; o Bruno já conhece | Mais trabalho para construir | **Escolhido pelo Bruno** |
| B) Google (Apps Script + Sheets + Drive) | Rápido, tudo em planilha | Lento no celular, difícil crescer, segunda tecnologia para manter | Descartado |
| C) AppSheet | App pronto de inventário | Pago por usuário para equipe, limita o crescimento | Descartado |
| (Já tentado) Google Forms | — | Um envio inteiro por item; o Bruno achou horrível de usar | Abandonado |

## 5. O que foi decidido pelo Bruno

- Escopo: máquinas, veículos, implementos, equipamentos e benfeitorias. Consumo e animais fora.
- O funcionário faz o primeiro lançamento.
- O funcionário **pode** informar valor (ex.: compra autorizada em que ele tem a nota), mas não é obrigatório.
- O valor de hoje é posto pela diretoria, item por item.
- Banco no projeto pessoal, área separada.

## 6. Como funciona (proposta; itens marcados [call da Clau] são decisões minhas que o Bruno pode mudar)

### Papéis
- **Funcionário**: lança itens da(s) fazenda(s) dele, edita o que ele lançou enquanto não foi conferido, dá baixa (pedido). Vê só o próprio campo "valor que eu sei" (não vê valor de compra nem valor hoje da diretoria).
- **Diretoria**: vê e edita tudo, confere lançamentos, põe valores, aprova baixas, gera relatórios, libera usuários.
- [call da Clau] Usuário novo entra inativo; diretoria libera e escolhe papel e fazenda (igual Dom Gabriel).

### Entrar no sistema
- [call da Clau] Login com **nome de usuário + senha** (nada de e-mail, que muito funcionário não usa). Por dentro vira um e-mail interno do Supabase. O celular fica logado; não precisa entrar toda vez.
- Link salvo na tela inicial do celular (vira ícone, como um app).

### Tela do funcionário (celular)

Decisão do Bruno (01/12/2026): **a fazenda é escolhida uma vez, no alto** (fica lembrada no celular), e **a categoria é escolhida antes**, como as abas da planilha do Claude: dentro de "Benfeitorias" todo item novo já é benfeitoria. Não se repete fazenda nem categoria em cada item.

```
┌──────────────────────────────┐
│ Fazenda: [Toca da Vaca ▾]    │
│                  ☁ 2 na fila │
│ 🚜 Máquinas e veículos (6) › │
│ 🔧 Implementos (4)         › │
│ 🧰 Equipamentos (3)        › │
│ 🏠 Benfeitorias (14)       › │
└──────────────────────────────┘
```
Dentro de uma categoria (ex.: Benfeitorias):
```
┌──────────────────────────────┐
│ ‹ Benfeitorias · Toca da Vaca│
│ ROTEIRO – o que costuma ter  │
│ ✔ Casa sede (1)              │
│ ✔ Curral (2)                 │
│ ○ Casa de funcionário  [＋]  │
│ ○ Galpão / barracão    [＋]  │
│ ○ Cocho                [＋]  │
│ ○ Não tem nesta fazenda      │
│ ...                          │
│ [ ＋ OUTRO ITEM ]            │
└──────────────────────────────┘
```
- [call da Clau] **Roteiro**: cada categoria mostra a lista do que costuma ter (a mesma da planilha do Claude, que ajudou o Bruno a pensar). O funcionário vai descendo: toca ＋ no que existe, ou marca "não tem". Assim nada é esquecido e a diretoria vê o que falta percorrer.

Novo item, numa tela só, de cima para baixo (fazenda e categoria já vêm preenchidas):
1. **📷 Foto** (abre a câmera; até 3 fotos).
2. **Tipo** em botões (já vem marcado quando veio do roteiro; ex. Benfeitoria → Curral, Cerca, Casa, Galpão, Cocho, Bebedouro, Represa, Poço, Porteira, Ponte, Rede elétrica, Outro).
4. **Nome / descrição** curta (ex.: "Trator New Holland TL75").
5. **Estado**: Bom · Regular · Ruim · Não presta (botões coloridos).
6. **Funciona?** Sim · Parcial · Não.
7. **Mais detalhes** (fechado por padrão): marca, modelo, ano, placa/série, km/horímetro, quantidade e unidade (ex.: 800 m de cerca), onde fica (pasto/local), valor que eu sei (R$), observação.
8. **Salvar e lançar outro** (botão grande) / Salvar e voltar.

- [call da Clau] **Funciona sem sinal**: o item e as fotos ficam guardados no celular e sobem sozinhos quando pegar internet (Wi-Fi da sede). O topo mostra "☁ 2 na fila" e "✔ tudo enviado". Nada se perde se fechar o app.
- [call da Clau] Fotos reduzidas no celular antes de enviar (~1600 px) para subir rápido.

### Ver o inventário e atualizar o mesmo item (decisão do Bruno, 01/12/2026)
- O funcionário vê **o inventário inteiro da fazenda** (sem os valores da diretoria): cada categoria lista os itens já lançados, com foto, nome, estado e data da última foto. Tem busca por nome/placa/série.
- Tocar num item abre a ficha com o botão **Atualizar**: nova foto, estado, funciona?, km/horímetro, observação. A foto nova entra no histórico do **mesmo item** (as antigas ficam guardadas). Objetivo: "vai lá e tira foto atualizada do trator X" sem virar um trator novo.
- [call da Clau] **Trava contra duplicado**: ao lançar um item novo de um tipo que já existe na fazenda (ex.: Trator), o sistema mostra antes "Já tem estes tratores aqui: é um deles?" com foto, e só cria novo se ele disser "não, é outro".
- [call da Clau] Diretoria pode **juntar dois itens** que viraram duplicados (o histórico e as fotos vão para um só; o outro fica marcado como duplicado, sem apagar).
- [call da Clau, 2ª etapa] **Pedidos da diretoria**: no item, a diretoria toca "Pedir foto atualizada"; o pedido aparece no alto da tela do funcionário daquela fazenda ("📌 Tirar foto do Trator TL75") e some quando ele atualiza.

### Baixa e mudanças
- No item: botão **Dar baixa** → motivo (Vendido · Quebrou sem conserto · Roubado/sumiu · Desmanchado · Doado · Outro), data, valor de venda (se houver), observação.
- **Mudou de fazenda**: botão **Transferir** → fazenda de destino.
- [call da Clau] Baixa lançada pelo funcionário fica "aguardando diretoria"; a diretoria confirma. Nada é apagado: item baixado sai das listas e do total, mas fica no histórico.
- Todo lançamento e mudança grava quem, quando e o que mudou.

### Tela da diretoria (computador ou celular)
- Lista com filtros (fazenda, categoria, estado, conferido ou não, ativo ou baixado) e totais: quantidade, **valor de compra**, **valor hoje**.
- No item: valor de compra, data de compra, **valor hoje** + data da avaliação. Cada avaliação nova fica no histórico (dá para ver como o valor caiu).
- Marcar "conferido".
- Fila de baixas para aprovar.
- **Lista para o comprador**: escolhe a fazenda → relatório por categoria, com foto, descrição, ano, estado, se funciona e (opção) valor hoje e total. Botão imprimir / salvar PDF.
- Exportar para planilha (Excel/CSV).
- Usuários: liberar, papel, fazenda.

### Dados que já existem
- [call da Clau] Importar para o sistema o que já foi preenchido na planilha do Claude ("Levantamento das Fazendas 2026"): as máquinas da aba Máquinas e Veículos e as benfeitorias que tiverem quantidade/estado. Linhas vazias do modelo não entram.
- Cercas da Toca da Vaca entram como uma benfeitoria "Cercas – 97,3 km", com a observação de como foi medido.
- [call da Clau] Quando o sistema estiver no ar: fechar o Google Forms (para de aceitar respostas, não apaga) e tirar o lembrete semanal da agenda. A planilha do Claude fica como histórico (aba Rebanho e Cercas seguem úteis).

## 7. O que fica para quem constrói

- Estrutura das tabelas (sugestão: `pat_fazendas`, `pat_itens`, `pat_fotos`, `pat_eventos`, `pat_avaliacoes`, `pat_usuarios`), RLS e RPCs, seguindo os padrões da Dom Gabriel (sem DELETE, histórico, RPC `security definer` checando papel, grant só para `authenticated`).
- Separar das tabelas de vendas do mesmo projeto (prefixo `pat_` ou schema próprio).
- Fotos no Supabase Storage em bucket **privado**, lidas com URL assinada.
- Fila offline (IndexedDB) e reenvio.
- Testes no celular (390 px), sem rolagem horizontal.
- Manual curto para o funcionário (com figuras) e para a diretoria.
- Repositório novo no GitHub do Bruno (ex.: `fazendas-sistema`), com CLAUDE.md, HANDOFF, ALTERAÇÕES como na Dom Gabriel.

## 8. Perguntas em aberto
- Quem são os funcionários que vão lançar (quantos, de qual fazenda)? Necessário só na hora de liberar os usuários.
