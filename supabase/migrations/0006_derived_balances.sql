-- 0006_derived_balances.sql
-- Saldo deixa de ser campo gravado em users e passa a ser derivado do ledger.
--
-- security_invoker = true faz a view respeitar o RLS das tabelas de origem:
-- sem isso a view rodaria com os direitos do dono e furaria o isolamento.

-- Efeito de cada movimentação no saldo, com sinal.
-- Transferência entra com o sinal da direção; compra no cartão não tem
-- account_id, então não mexe em saldo de conta nenhuma.
create or replace view public.transaction_effects
with (security_invoker = true) as
select
  t.id,
  t.user_id,
  t.account_id,
  t.card_id,
  t.card_invoice_id,
  t.date,
  t.type,
  t.category,
  t.confirmation_status,
  case t.type
    when 'income'  then  t.amount
    when 'expense' then -t.amount
    when 'transfer' then case t.flow when 'in' then t.amount else -t.amount end
  end as signed_amount
from public.transactions t;

-- Saldo por conta: saldo inicial + movimentações confirmadas da conta.
create or replace view public.account_balances
with (security_invoker = true) as
select
  a.id   as account_id,
  a.user_id,
  a.name,
  a.kind,
  a.initial_balance,
  a.initial_balance + coalesce(sum(e.signed_amount), 0) as balance
from public.accounts a
left join public.transaction_effects e
  on e.account_id = a.id
 and e.confirmation_status = 'confirmed'
where not a.archived
group by a.id, a.user_id, a.name, a.kind, a.initial_balance;

-- Saldo consolidado do usuário.
create or replace view public.user_balances
with (security_invoker = true) as
select
  b.user_id,
  coalesce(sum(b.balance), 0) as balance
from public.account_balances b
group by b.user_id;

-- Fatura: o acumulado é a soma das compras ligadas a ela.
create or replace view public.card_invoice_totals
with (security_invoker = true) as
select
  i.id as invoice_id,
  i.user_id,
  i.card_id,
  i.reference_month,
  i.closing_date,
  i.due_date,
  i.status,
  coalesce(sum(t.amount), 0) as total
from public.card_invoices i
left join public.transactions t
  on t.card_invoice_id = i.id
 and t.type = 'expense'
group by i.id, i.user_id, i.card_id, i.reference_month, i.closing_date, i.due_date, i.status;

-- Resumo mensal: receita, despesa e margem.
-- Transferências ficam de fora de propósito — é o que as torna neutras.
create or replace view public.monthly_summary
with (security_invoker = true) as
select
  t.user_id,
  date_trunc('month', t.date)::date as month,
  sum(t.amount) filter (where t.type = 'income')  as income,
  sum(t.amount) filter (where t.type = 'expense') as expense,
  coalesce(sum(t.amount) filter (where t.type = 'income'), 0)
    - coalesce(sum(t.amount) filter (where t.type = 'expense'), 0) as margin
from public.transactions t
where t.confirmation_status = 'confirmed'
group by t.user_id, date_trunc('month', t.date);

grant select on public.transaction_effects  to authenticated;
grant select on public.account_balances     to authenticated;
grant select on public.user_balances        to authenticated;
grant select on public.card_invoice_totals  to authenticated;
grant select on public.monthly_summary      to authenticated;
