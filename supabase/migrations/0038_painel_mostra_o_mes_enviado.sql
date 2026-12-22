-- O profissional só via o mês corrente, e o mês se encerra depois que acaba.
--
-- Quem encerrava novembro em dezembro aparecia no painel como "aberto": a view
-- procurava o fechamento de dezembro. Não havia como aprovar novembro pelo
-- app, e sem aprovação não há relatório.
--
-- Agora a view escolhe o mês: o mais antigo que espera revisão ou, se nenhum
-- espera, o corrente. `closure_month` diz qual foi, para a tela não adivinhar.
--
-- "Corrente" no fuso daqui: em UTC, o painel virava o mês três horas antes.
--
-- `pending_count` passa a parar no fim desse mês. Um aluguel de janeiro ainda
-- por confirmar não deixa novembro incompleto.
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
  coalesce(rec.pending_recommendations, 0) as pending_recommendations,
  f.mes                                 as closure_month
from public.users u
left join lateral (
  select coalesce(
    (select min(x.month) from public.month_closures x
      where x.user_id = u.id and x.status = 'submitted'),
    date_trunc('month', now() at time zone 'America/Sao_Paulo')::date) as mes
) f on true
left join public.user_balances b
  on b.user_id = u.id
left join public.month_closures c
  on c.user_id = u.id
 and c.month = f.mes
left join public.monthly_summary m
  on m.user_id = u.id
 and m.month = f.mes
left join lateral (
  select sum(remaining_amount) as total_debt
  from public.debts
  where user_id = u.id and status = 'active'
) d on true
left join lateral (
  select sum(greatest(por_cartao.falta, 0)) as open_invoices
  from (
    select sum(total - paid) as falta
    from public.card_invoice_totals
    where user_id = u.id
    group by card_id
  ) por_cartao
) i on true
left join lateral (
  select count(*) as pending_count
  from public.transactions
  where user_id = u.id and confirmation_status = 'pending'
    and date < (f.mes + interval '1 month')::date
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
  'Resumo dos clientes vinculados, para o painel profissional: o mês mais antigo à espera de revisão ou, sem nenhum, o corrente (closure_month). security_invoker: a RLS de cada tabela continua valendo; o where is_my_client é significado, não proteção.';
