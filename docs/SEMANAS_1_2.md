# Semanas 1-2 — Fundação (perfis, permissões e modelo financeiro)

Estado em 19/12/2026. Referência: `docs/PLANO_MVP.md`, seção "Semanas 1-2".

## Migrations aplicadas

| Arquivo | O que entrega |
|---|---|
| `0003_roles_links_plans.sql` | Papel cliente/profissional/administrador, vínculo, planos, assinatura, RLS por perfil |
| `0004_financial_core.sql` | `accounts`, `cards`, `card_invoices`, `debts`, `recurrences`, `installment_purchases` |
| `0005_transactions_rewrite.sql` | `transactions` com conta/cartão, forma de pagamento, origem, confirmação, parcelamento, transferência |
| `0006_derived_balances.sql` | Views de saldo por conta, saldo consolidado, total de fatura e resumo mensal |
| `0007_drop_denormalized_balance.sql` | Remove `users.balance` |
| `0008_harden_active_plan.sql` | `active_plan` deixa de responder sobre terceiros |

## Decisões de modelagem

**O papel ficou em `users.role`, não numa tabela `profiles`.** O projeto já tinha
`users` (identidade) e `user_profiles` (preferências do onboarding). Uma terceira
tabela de usuário só aumentaria a confusão. O plano original previa `profiles`;
esta é uma divergência consciente.

**Compra no cartão não tem `account_id`.** Uma constraint impede que uma
movimentação tenha conta e cartão ao mesmo tempo. A compra no crédito é despesa
na data da compra, entra na fatura (`card_invoice_id`) e não mexe em saldo de
conta nenhuma. O dinheiro só sai quando a fatura é paga.

**Pagamento de fatura é transferência.** `type = 'transfer'`, `source =
'invoice_payment'`. A view `monthly_summary` ignora transferências, então o
pagamento não aparece como despesa — a despesa já foi contada na compra. É a
mitigação do risco nº 4 do PRD.

**Contribuição para meta também é transferência.** Guardar dinheiro não é gastar.
Se entrasse como despesa, inflaria o mês e a margem do cliente ficaria errada.

**Transferência entre contas tem duas pernas.** Mesmo `transfer_group_id`, uma com
`flow = 'out'` e outra `'in'`. Uma constraint exige grupo e direção em toda
movimentação do tipo transferência.

**Parcelamento gera N compromissos.** R$ 1.200 em 6x vira seis movimentações nos
meses correspondentes. O resto dos centavos vai na primeira parcela, para que a
soma feche exatamente com o total.

**Saldo é derivado.** `users.balance` foi removido. A view `user_balances` soma os
saldos de conta, que por sua vez partem do saldo inicial mais as movimentações
confirmadas. As views usam `security_invoker = true` — sem isso rodariam com os
direitos do dono e furariam o RLS.

## Testes de privacidade executados

Simulação de JWT via `request.jwt.claims` com `set local role authenticated`.

| Cenário | Resultado |
|---|---|
| Profissional **sem** vínculo | 0 contas, 0 lançamentos, só o próprio usuário visível |
| Profissional **com** vínculo | Lê contas, lançamentos e saldo do cliente (R$ 750,00, conferindo com 1.000 − 250) |
| Profissional tentando **escrever** no cliente | Bloqueado: `new row violates row-level security policy` |
| Administrador sem vínculo | Vê os 3 usuários, **0** contas, **0** lançamentos, **0** saldos, **0** resumos |

Conta de teste criada: `profissional.teste@appcarlos.dev`.

## Concluído depois da primeira redação deste documento

- **Wizard de diagnóstico inicial** (item 7) — seis passos: renda, contas,
  cartões, dívidas, recorrências e objetivo. Migration `0009_diagnosis.sql`,
  `lib/controller/diagnosis/` e `lib/view/diagnosis/`. Verificado no aparelho:
  o diagnóstico gravou e a view `user_balances` derivou o saldo da conta.
- `voice_parser_service.dart` **reescrito para pt-BR** — números por extenso,
  gírias de valor e categorias brasileiras.
- **Testes das regras financeiras**, que o plano marcava como obrigatórios:
  - `test/installment_split_test.dart` — 8 testes do rateio de parcelas,
    incluindo 130 combinações de valor e número de parcelas.
  - `supabase/tests/0003_write_rules.sql` — 15 testes de neutralidade.
    Provam o critério 8 e o risco nº 4: pagamento de fatura e contribuição
    para meta **não** viram despesa, e pendente não entra no mês.

## Pendente desta fase

- **Telas** de conta, cartão, fatura, dívida e recorrência. O banco e os
  repositórios existem; nenhuma interface foi construída ainda. É o próximo
  passo das Semanas 3-4.
- **`LICENSE` ausente.** O `README` afirma MIT e aponta para um arquivo que
  não existe, e nunca existiu em nenhum dos 86 commits do upstream. O autor
  original é Ankit180898. Precisa ser resolvido antes de entregar ao cliente.

## Alerta de segurança aberto

O advisor do Supabase aponta **proteção contra senhas vazadas desativada**
(verificação no HaveIBeenPwned). É um botão no painel, em Authentication, e vale
ligar antes do piloto.
