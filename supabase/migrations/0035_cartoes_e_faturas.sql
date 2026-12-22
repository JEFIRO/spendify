-- Cartões e faturas: o que o formulário do cartão pede, o pagamento parcial e
-- o desfazer.
--
-- A regra que manda aqui: o status da fatura e o que falta pagar são DERIVADOS
-- dos lançamentos, nunca gravados. Era a coluna `status` que dizia "paga", e
-- com pagamento parcial e desfazer ela passaria a mentir a cada passo
-- esquecido. A conta de tela (saldo que rola de uma fatura para a outra) mora
-- em lib/model/finance/card_invoice.dart.

-- ───────────────────────────────────────────────────────────── cartão

alter table public.cards
  add column if not exists color            text,
  add column if not exists image_id         text,
  add column if not exists image_path       text,
  add column if not exists last4            text,
  add column if not exists notes            text,
  add column if not exists is_default       boolean not null default false,
  add column if not exists show_in_summary  boolean not null default true,
  add column if not exists ignore_in_totals boolean not null default false,
  add column if not exists sort_order       integer not null default 0;

-- Só os quatro últimos dígitos cabem. O check é o que impede um número
-- completo de entrar aqui, seja qual for a tela.
alter table public.cards drop constraint if exists cards_last4_shape;
alter table public.cards
  add constraint cards_last4_shape check (last4 is null or last4 ~ '^[0-9]{4}$');

alter table public.cards drop constraint if exists cards_color_shape;
alter table public.cards
  add constraint cards_color_shape check (color is null or color ~ '^#[0-9a-fA-F]{6}$');

create unique index if not exists cards_one_default_idx
  on public.cards (user_id)
  where is_default and not archived;

create index if not exists cards_user_order_idx
  on public.cards (user_id, sort_order);

-- ───────────────────────────────────────────────────────────── fatura

-- O mínimo é o que o banco imprimiu na fatura; o app não o calcula.
alter table public.card_invoices
  add column if not exists minimum_payment numeric(14,2);
alter table public.card_invoices drop constraint if exists card_invoices_minimum_positive;
alter table public.card_invoices
  add constraint card_invoices_minimum_positive
  check (minimum_payment is null or minimum_payment > 0);

comment on column public.card_invoices.status is
  'Legado. O status que vale é o de card_invoice_totals, derivado dos lançamentos.';

-- `total` passa a descontar estorno e a contar só o confirmado, como o resto do
-- app. Uma fatura também está paga quando o pagamento da seguinte cobriu o que
-- tinha rolado dela: é o que o `acumulado` responde.
create or replace view public.card_invoice_totals
with (security_invoker = true) as
with somas as (
  select
    i.id, i.user_id, i.card_id, i.reference_month,
    i.closing_date, i.due_date, i.minimum_payment,
    coalesce(sum(t.amount) filter (where t.type = 'expense'), 0)  as compras,
    coalesce(sum(t.amount) filter (where t.type = 'income'), 0)   as estornos,
    coalesce(sum(t.amount) filter (where t.type = 'transfer' and t.flow = 'out'), 0) as pago
  from public.card_invoices i
  left join public.transactions t
    on t.card_invoice_id = i.id
   and t.confirmation_status = 'confirmed'
  group by i.id
), corridas as (
  select s.*,
    sum(s.compras - s.estornos - s.pago)
      over (partition by s.card_id order by s.closing_date, s.reference_month) as acumulado
  from somas s
)
select
  c.id as invoice_id,
  c.user_id,
  c.card_id,
  c.reference_month,
  c.closing_date,
  c.due_date,
  case
    when c.compras - c.estornos > 0
     and (c.pago >= c.compras - c.estornos
          or bool_or(c.pago > 0 and c.acumulado <= 0)
             over (partition by c.card_id order by c.closing_date, c.reference_month
                   rows between current row and unbounded following))
      then 'paid'
    when c.closing_date >= (now() at time zone 'America/Sao_Paulo')::date
      then 'open'
    else 'closed'
  end as status,
  c.compras - c.estornos as total,
  c.estornos as refunds,
  c.pago as paid,
  c.minimum_payment
from corridas c;

grant select on public.card_invoice_totals to authenticated;

-- Painel do profissional: o que falta pagar, e não o total cheio de uma fatura
-- que já recebeu parte. O resto da view é o da 0020, sem mudança.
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
  select sum(greatest(falta, 0)) as open_invoices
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

-- ───────────────────────────────────────────────────────── pagar e desfazer

-- Pagar é TRANSFERÊNCIA: tira da conta e abate a fatura. Nunca é despesa — as
-- compras já foram, na data de cada uma.
--
-- `p_id` é o id do lançamento, escolhido pelo app ao abrir a folha. Repetir a
-- chamada (toque duplo, rede que caiu na volta) devolve o mesmo pagamento em
-- vez de criar outro.
create or replace function public.pay_card_invoice(
  p_id         uuid,
  p_invoice_id uuid,
  p_account_id uuid,
  p_amount     numeric,
  p_date       date
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  fatura public.card_invoices;
  valor  numeric := round(p_amount, 2);
  falta  numeric;
begin
  select * into fatura from public.card_invoices
   where id = p_invoice_id and user_id = auth.uid();
  if not found then
    raise exception 'Fatura não encontrada';
  end if;

  -- Um pagamento por vez em cada cartão: é a tranca que impede duas telas de
  -- conferirem o mesmo saldo devedor ao mesmo tempo.
  perform 1 from public.cards where id = fatura.card_id for update;

  if exists (select 1 from public.transactions
              where id = p_id and user_id = auth.uid()
                and card_invoice_id = p_invoice_id) then
    return p_id;
  end if;

  if valor is null or valor <= 0 then
    raise exception 'Informe um valor maior que zero';
  end if;
  if p_date is null or p_date > (now() at time zone 'America/Sao_Paulo')::date then
    raise exception 'O pagamento não pode ter data futura';
  end if;
  if not exists (select 1 from public.accounts
                  where id = p_account_id and user_id = auth.uid() and not archived) then
    raise exception 'Conta não encontrada';
  end if;

  -- O que falta até esta fatura, contando o que rolou das anteriores e
  -- descontando o que uma fatura seguinte já tiver coberto por ela.
  select coalesce(sum(total - paid) filter (where closing_date <= fatura.closing_date), 0)
       - coalesce(sum(greatest(paid - total, 0)) filter (where closing_date > fatura.closing_date), 0)
    into falta
    from public.card_invoice_totals
   where card_id = fatura.card_id;

  if falta <= 0 then
    raise exception 'Esta fatura já está paga';
  end if;
  if valor > falta then
    raise exception 'O valor passa do que falta pagar';
  end if;

  insert into public.transactions (
    id, user_id, amount, description, type, category, date, account_id,
    card_invoice_id, transfer_group_id, flow, payment_method, source,
    confirmation_status
  ) values (
    p_id, auth.uid(), valor, 'Pagamento de fatura', 'transfer', 'Transferência',
    p_date, p_account_id, p_invoice_id, gen_random_uuid(), 'out', 'transfer',
    'invoice_payment', 'confirmed'
  );
  return p_id;
end;
$$;

-- O desfazer é apagar o pagamento: saldo da conta, status e saldo que rolou são
-- todos derivados dele, então voltam juntos.
create or replace function public.undo_invoice_payment(p_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  cartao uuid;
begin
  select i.card_id into cartao
    from public.transactions t
    join public.card_invoices i on i.id = t.card_invoice_id
   where t.id = p_id and t.user_id = auth.uid()
     and t.type = 'transfer' and t.source = 'invoice_payment';
  if cartao is null then
    raise exception 'Pagamento não encontrado';
  end if;
  perform 1 from public.cards where id = cartao for update;
  delete from public.transactions where id = p_id and user_id = auth.uid();
end;
$$;

-- ───────────────────────────────────────────────────── mudar os dias do cartão

-- Troca fechamento e vencimento e refaz as faturas abertas numa tacada só. O
-- plano vem calculado do app (replanejarFaturas), para a regra de atribuição
-- existir num lugar só; aqui ele é aplicado ou recusado inteiro.
--
-- p_plan: [{"reference_month","closing_date","due_date","transaction_ids":[…]}]
create or replace function public.change_card_cycle(
  p_card_id     uuid,
  p_closing_day smallint,
  p_due_day     smallint,
  p_plan        jsonb
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  item   jsonb;
  fatura uuid;
  usadas date[] := '{}';
begin
  update public.cards
     set closing_day = p_closing_day, due_day = p_due_day
   where id = p_card_id and user_id = auth.uid();
  if not found then
    raise exception 'Cartão não encontrado';
  end if;

  for item in select * from jsonb_array_elements(coalesce(p_plan, '[]'::jsonb)) loop
    fatura := null;
    insert into public.card_invoices as i
      (user_id, card_id, reference_month, closing_date, due_date)
    values
      (auth.uid(), p_card_id, (item->>'reference_month')::date,
       (item->>'closing_date')::date, (item->>'due_date')::date)
    on conflict (card_id, reference_month) do update
      set closing_date = excluded.closing_date, due_date = excluded.due_date
      where i.closing_date >= hoje
    returning i.id into fatura;
    if fatura is null then
      raise exception 'Uma fatura já fechada não pode mudar de data';
    end if;
    usadas := usadas || (item->>'reference_month')::date;

    update public.transactions t
       set card_invoice_id = fatura, updated_at = now()
     where t.user_id = auth.uid()
       and t.card_id = p_card_id
       and t.type <> 'transfer'
       and t.card_invoice_id is distinct from fatura
       and t.id in (select x::uuid
                      from jsonb_array_elements_text(item->'transaction_ids') x);
  end loop;

  -- Fatura aberta que ficou sem nada: a regra a recria quando houver compra.
  delete from public.card_invoices i
   where i.card_id = p_card_id
     and i.user_id = auth.uid()
     and i.closing_date >= hoje
     and i.reference_month <> all (usadas)
     and not exists (select 1 from public.transactions t where t.card_invoice_id = i.id);
end;
$$;

-- ───────────────────────────────────────────────────────── excluir o cartão

-- As compras ficam: elas aconteceram, e sumir com elas mudaria o gasto de
-- meses passados. Só perdem o cartão e a fatura. O cabeçalho do parcelamento
-- sai porque exige uma origem; as parcelas dele continuam, com o selo "3/10".
create or replace function public.delete_card(p_card_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  perform 1 from public.cards
    where id = p_card_id and user_id = auth.uid() for update;
  if not found then
    raise exception 'Cartão não encontrado';
  end if;

  update public.transactions t
     set installment_purchase_id = null, updated_at = now()
   where t.user_id = auth.uid()
     and t.installment_purchase_id in
         (select id from public.installment_purchases where card_id = p_card_id);
  delete from public.installment_purchases
   where card_id = p_card_id and user_id = auth.uid();
  delete from public.cards where id = p_card_id and user_id = auth.uid();
end;
$$;

revoke all on function public.pay_card_invoice(uuid, uuid, uuid, numeric, date) from public, anon;
revoke all on function public.undo_invoice_payment(uuid) from public, anon;
revoke all on function public.change_card_cycle(uuid, smallint, smallint, jsonb) from public, anon;
revoke all on function public.delete_card(uuid) from public, anon;
grant execute on function public.pay_card_invoice(uuid, uuid, uuid, numeric, date) to authenticated;
grant execute on function public.undo_invoice_payment(uuid) to authenticated;
grant execute on function public.change_card_cycle(uuid, smallint, smallint, jsonb) to authenticated;
grant execute on function public.delete_card(uuid) to authenticated;
