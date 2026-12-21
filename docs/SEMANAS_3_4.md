# Semanas 3-4 — o que falta

Estado em 21/12/2026, conferido no código e no banco, não no plano.

## Já fechado

| Item | Situação |
|---|---|
| 1. Movimentação manual completa | Conta e cartão na tela de despesa (`87bfc29`) |
| 3. Cartões e faturas | Telas, fechamento, vencimento, despesa na data da compra (`c8abe24`) |
| 4. Pagamento de fatura sem duplicar | Guarda no banco + leitura viva na tela (`ea4480f`), teste 0004 |
| 5. Transferências neutras | Tela e teste 0003 |
| 10. Metas de poupança | Contribuição virou transferência (`74aab17`, `c6df107`), teste 0007 |
| — Confirmação de pendentes | Tela, trava de destino e teste 0006 (`1aa10dd`) |

Testes de banco: 0001 a 0007, 56 asserções. Testes Dart: 21.

## O que falta, na ordem que eu faria

### 1. Importação de SMS — **é um bug, não um recurso** (item 9)

`sms_import_screen.dart:80` insere direto em `transactions` **sem
`account_id`, sem `source`, sem `confirmation_status`**. Ou seja:

- a movimentação entra já confirmada, sem o cliente ver — o PRD exige
  confirmação (critério 4);
- entra **sem conta**, que é exatamente o bug do lançamento solto
  corrigido em `87bfc29`: conta no mês, não sai de lugar nenhum, saldo
  para de bater.

É a mesma classe de erro que `addResource` tinha. Enquanto estiver assim,
importar SMS corrompe o saldo em silêncio.

**Trabalho:** rotear a importação para `confirmation_status: 'pending'` e
`source: 'sms'`, pedir a conta na prévia (ou deixar a tela de pendentes
pedir), e aproveitar o dedupe que já existe. O parser brasileiro já foi
reescrito; a prévia já existe. É ligação, não construção.

**Teste:** importar dois SMS, confirmar um, conferir que o mês e o saldo
só mudam depois da confirmação, e que reimportar não duplica.

### 2. Geração mensal das recorrências (item 6)

Hoje só existe "Lançar neste mês", manual. Falta gerar sozinho.

**Decisão a tomar:** onde roda. Um `pg_cron` no Supabase gera para todo
mundo todo dia 1º, mesmo com o app fechado — é o certo a prazo, e é o que
o PRD pressupõe. Alternativa barata: gerar ao abrir o app, comparando a
última geração com o mês corrente. Recomendo a segunda agora e a primeira
quando houver mais de um cliente, porque o Carlos é um só e `pg_cron`
exige cuidado com fuso e com reentrância.

**Cuidado:** a geração tem de ser idempotente. Abrir o app três vezes no
dia 1º não pode criar três pendentes. Chave: recorrência + mês.

**Teste:** rodar a geração duas vezes para o mesmo mês e conferir que sai
uma pendente só.

### 3. Parcelamento na tela (item 2)

`createInstallmentPurchase` existe e o rateio de centavos está testado
(8 testes), mas **não há como comprar em 10× pelo app** — procurei em
`lib/view/` e `lib/controller/` e não há uma chamada.

**Trabalho:** campo "em quantas vezes" na despesa de cartão, prévia das
parcelas antes de confirmar, e o aviso de que cada parcela cai na fatura
do seu mês.

### 4. Importação de CSV (item 8)

É o maior dos quatro e o único que começa do zero: não há pacote `csv`
nem `file_picker` no `pubspec.yaml`.

**Trabalho:** escolher arquivo, mapear colunas (data, valor, descrição),
prévia editável, dedupe por hash reaproveitando `sms_imported_hashes`,
confirmação, e o limite de 1 por mês no plano grátis (critério 5).

**Observação:** a prévia editável e a confirmação são a tela de pendentes
que já existe. O que falta de verdade é ler o arquivo e mapear as
colunas — o resto desemboca em algo pronto.

### 5. Áudio — provavelmente já está pronto (item 7)

`localeId: 'pt_BR'` está em `add_transaction_screen.dart:1063`, o parser
foi reescrito, nenhum arquivo de áudio é salvo (o `speech_to_text`
transcreve em streaming) e o resultado cai **no formulário**, que o
cliente revisa e confirma com todos os campos editáveis — incluindo conta
e cartão, desde `87bfc29`.

O PRD pede "tela de confirmação obrigatória com todos os campos
editáveis". O formulário preenchido é isso, com uma diferença: ele não
diz ao cliente **o que o app entendeu e com que confiança**.

**Trabalho mínimo:** mostrar a frase transcrita e marcar os campos que
vieram do parser, para o cliente saber o que conferir. Meia hora, não um
dia. E documentar que nenhum áudio é persistido.

## Ordem e porquê

1 primeiro porque é um bug que corrompe saldo. 2 depois porque fecha a
recorrência, que já tem tela e teste. 3 em seguida porque a lógica já
está pronta e testada — é só expor. 4 por último entre os grandes, porque
é o único que começa do zero. 5 em qualquer momento, é pequeno.

## Pronto quando

Critérios 2, 3, 4, 5, 7 e 8 do PRD passam. Hoje passam 2, 7 e 8
(movimentação completa, parcelamento no banco, fatura sem duplicar). 3, 4
e 5 dependem dos itens acima.

## Fora do plano, ainda aberto

- **`LICENSE` ausente** enquanto `README.md:170` afirma MIT. Autor
  original: Ankit180898. Decisão do cliente.
- `HomeController` sobrescreve o saldo derivado — bug aberto por escolha.
- Proteção contra senha vazada desligada no Supabase (chave no painel).
