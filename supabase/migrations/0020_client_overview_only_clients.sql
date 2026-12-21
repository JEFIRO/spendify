-- O profissional aparecia na própria lista de clientes.
--
-- A view se apoiava só na RLS de `public.users`, que — corretamente — deixa
-- qualquer um ler a própria linha. Resultado: "Meus clientes" trazia o
-- profissional junto dos clientes dele.
--
-- O filtro `is_my_client` que entra aqui **não é proteção**, e é importante
-- não o ler como tal: quem impede o profissional de ver cliente alheio
-- continua sendo a RLS de cada tabela, via security_invoker. Este `where` é
-- significado — a view se chama "visão do cliente" e precisa conter clientes.
-- Confundir os dois papéis é como se perde a conta de onde mora a regra: se
-- alguém amanhã apagar este `where`, volta o bug de listagem, não um
-- vazamento.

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
  coalesce(p.pending_count, 0)          as pending_count,
  r.next_meeting_at,
  coalesce(rec.pending_recommendations, 0) as pending_recommendations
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
) p on true
left join lateral (
  select min(scheduled_at) as next_meeting_at
  from public.meetings
  where client_id = u.id
    and status = 'scheduled'
    and scheduled_at >= now()
) r on true
left join lateral (
  select count(*) as pending_recommendations
  from public.recommendations
  where client_id = u.id and status = 'pending'
) rec on true
where public.is_my_client(u.id);

comment on view public.client_overview is
  'Resumo do mês corrente dos clientes vinculados, para o painel profissional. security_invoker: a RLS de cada tabela continua valendo; o where is_my_client é significado, não proteção.';
