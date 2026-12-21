-- O que o profissional precisa ver de cada cliente, em uma consulta.
--
-- Sem isto o painel faria cinco chamadas por cliente — saldo, mês, dívida,
-- fatura, pendências — e com dez clientes seriam cinquenta. A view resolve
-- em uma, e a RLS continua valendo porque ela é security_invoker: quem
-- consulta vê exatamente as linhas que já poderia ver pelas tabelas.
--
-- Não traz as anotações privadas de propósito. Elas são do profissional, não
-- do cliente, e misturá-las aqui faria uma view sobre o cliente carregar
-- dado que não é dele.

create or replace view public.client_overview
with (security_invoker = true) as
select
  u.id                                  as client_id,
  u.name                                as client_name,
  u.email                               as client_email,
  coalesce(b.balance, 0)                as balance,
  coalesce(c.status, 'open')            as closure_status,
  c.submitted_at,
  c.review_note,
  coalesce(m.income, 0)                 as month_income,
  coalesce(m.expense, 0)                as month_expense,
  coalesce(m.margin, 0)                 as month_margin,
  coalesce(d.total_debt, 0)             as total_debt,
  coalesce(i.open_invoices, 0)          as open_invoices,
  coalesce(p.pending_count, 0)          as pending_count
from public.users u
left join public.user_balances b
  on b.user_id = u.id
left join public.month_closures c
  on c.user_id = u.id
 and c.month = date_trunc('month', current_date)::date
left join public.monthly_summary m
  on m.user_id = u.id
 and m.month = date_trunc('month', current_date)::date
left join lateral (
  select sum(remaining_amount) as total_debt
  from public.debts
  where user_id = u.id and status = 'active'
) d on true
left join lateral (
  select sum(total) as open_invoices
  from public.card_invoice_totals
  where user_id = u.id and status <> 'paid'
) i on true
left join lateral (
  select count(*) as pending_count
  from public.transactions
  where user_id = u.id and confirmation_status = 'pending'
) p on true;

comment on view public.client_overview is
  'Resumo do mês corrente por cliente, para o painel profissional. security_invoker: a RLS de cada tabela continua valendo.';
