# Semanas 3-4 — o que falta

Fechada em 21/12/2026. Os dez itens entraram; o que segue registra como,
e o que ficou para depois.

## Já fechado

| Item | Situação |
|---|---|
| 1. Movimentação manual completa | Conta e cartão na tela de despesa (`87bfc29`) |
| 3. Cartões e faturas | Telas, fechamento, vencimento, despesa na data da compra (`c8abe24`) |
| 4. Pagamento de fatura sem duplicar | Guarda no banco + leitura viva na tela (`ea4480f`), teste 0004 |
| 5. Transferências neutras | Tela e teste 0003 |
| 10. Metas de poupança | Contribuição virou transferência (`74aab17`, `c6df107`), teste 0007 |
| — Confirmação de pendentes | Tela, trava de destino e teste 0006 (`1aa10dd`) |
| 2. Parcelamento na tela | Folha de parcelas no crédito, até 24× (`68123fc`) |
| 6. Geração mensal | Roda na abertura, idempotente pelo banco (`eee9fa3`) |
| 7. Áudio pt-BR | Mostra a frase e o que entendeu (`68123fc`) |
| 8. Importação de CSV | Mapeamento, prévia, dedupe, limite (`afeb0b9`) |
| 9. Importação de SMS | Era um bug: gravava sem conta e sem confirmar (`5eee95d`) |

Testes de banco: 0001 a 0007, 56 asserções. Testes Dart: 52.

## O que esta semana ensinou

### O SMS não era um item pendente, era um vazamento

`sms_import_screen.dart` gravava direto em `transactions` sem
`account_id`, sem `source` e sem `confirmation_status`. A movimentação
valia sem o cliente ver e não saía de conta nenhuma. O plano o listava em
nono, como "parser mantido"; na verdade era o mais urgente dos dez, e o
conserto foi pequeno — rotear para pendente e perguntar a conta.

A lição não é sobre SMS. É que um item descrito como "manter o que já
existe" merece ser lido antes de ser acreditado.

### Idempotência por estado, não por flag

A geração mensal não guarda "já rodei este mês". Ela pergunta ao banco
quais recorrências o mês já tem. Uma flag mente em três situações reais:
a geração falha no meio, o cliente troca de aparelho, ou ele apaga uma
ocorrência de propósito e ela ressuscita. Perguntar pelo que existe
acerta nas três.

### Três dígitos depois da vírgula são milhar

A primeira versão do leitor de CSV transformava `1.500` em `1,50`. Mil e
quinhentos reais viravam um e cinquenta, e o cliente só descobriria
conferindo o saldo. O teste pegou antes de o código rodar uma vez.

Centavo tem dois dígitos; três são um grupo de milhar. É a única pista
que separa a notação brasileira da americana quando só há um separador.

### Uma regra, uma tela

CSV, SMS, áudio e recorrência convergem todos para "A confirmar". Nenhum
deles tem prévia própria. A tentação era dar a cada um a sua — cada
prévia é fácil sozinha, e o erro só aparece quando duas discordam sobre o
que significa confirmar.

## Decisões a revisitar

- **Geração na abertura do app, não `pg_cron`.** Certa para um cliente.
  Quando houver muitos, vira função agendada no Supabase; a consulta de
  idempotência já serve aos dois casos.
- **Limite do grátis conferido no cliente.** `csv_imports` registra, e a
  tela respeita, mas nada no banco impede. Com um cliente, tudo bem; com
  cobrança de verdade, vira política de RLS ou trigger.
- **Categoria do CSV entra como "Outros"** (resolvido em `IMPORTACAO_CSV.md`). Dá para adivinhar pela
  descrição, reaproveitando o que o parser de SMS já faz. Não entrou
  porque adivinhar errado em lote é pior do que não adivinhar.

## Fora do plano, ainda aberto

- **`LICENSE` ausente** enquanto `README.md:170` afirma MIT. Autor
  original: Ankit180898. Decisão do cliente.
- `HomeController` sobrescreve o saldo derivado — bug aberto por escolha.
- Proteção contra senha vazada desligada no Supabase (chave no painel).
- Cinco funções `SECURITY DEFINER` chamáveis por qualquer usuário
  autenticado. Elas sustentam as políticas de RLS e precisam ser
  `definer`, mas `is_my_client` e `owns_or_advises` respondem sobre
  qualquer uuid que lhes passem. Com um cliente não expõe nada; vale
  revogar o `EXECUTE` antes de haver muitos.
