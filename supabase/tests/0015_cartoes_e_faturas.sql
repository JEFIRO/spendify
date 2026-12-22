-- Cartões e faturas (0035): pagar, pagar em parte, desfazer, mudar os dias e
-- excluir. Roda inteiro numa transação que é desfeita no fim.
--
-- Esperado: todas as linhas com PASSOU.

begin;

create temp table r (n serial, etapa text, ok boolean, obtido text) on commit drop;
grant all on r to authenticated;
grant all on sequence r_n_seq to authenticated;

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000fa001', 'fat1@exemplo.com', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000fa002', 'fat2@exemplo.com', 'authenticated', 'authenticated');
insert into public.users (id, email, name, role) values
  ('00000000-0000-0000-0000-0000000fa001', 'fat1@exemplo.com', 'Cliente', 'client'),
  ('00000000-0000-0000-0000-0000000fa002', 'fat2@exemplo.com', 'Outro', 'client');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000fa001","role":"authenticated"}';

insert into public.accounts (id, user_id, name, kind, initial_balance) values
  ('fa000000-0000-0000-0000-0000000000a1', auth.uid(), 'Conta', 'checking', 1000);
insert into public.cards (id, user_id, name, closing_day, due_day, last4, color) values
  ('fa000000-0000-0000-0000-0000000000c1', auth.uid(), 'Cartão', 20, 28, '1234', '#8552FF');

-- Uma fatura fechada há tempo, a seguinte também, e uma que ainda está aberta.
insert into public.card_invoices (id, user_id, card_id, reference_month, closing_date, due_date) values
  ('fa000000-0000-0000-0000-0000000000f1', auth.uid(), 'fa000000-0000-0000-0000-0000000000c1',
   '2026-05-01', '2026-05-20', '2026-05-28'),
  ('fa000000-0000-0000-0000-0000000000f2', auth.uid(), 'fa000000-0000-0000-0000-0000000000c1',
   '2026-06-01', '2026-06-20', '2026-06-28'),
  ('fa000000-0000-0000-0000-0000000000f3', auth.uid(), 'fa000000-0000-0000-0000-0000000000c1',
   date_trunc('month', current_date + 60)::date, current_date + 60, current_date + 68);

insert into public.transactions
  (id, user_id, amount, description, type, category, date, card_id, card_invoice_id, confirmation_status) values
  ('fa000000-0000-0000-0000-000000000001', auth.uid(), 300, 'Compra', 'expense', 'Compras', '2026-05-10',
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000f1', 'confirmed'),
  ('fa000000-0000-0000-0000-000000000002', auth.uid(), 20, 'Estorno', 'income', 'Compras', '2026-05-11',
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000f1', 'confirmed'),
  ('fa000000-0000-0000-0000-000000000003', auth.uid(), 999, 'SMS', 'expense', 'Compras', '2026-05-12',
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000f1', 'pending'),
  ('fa000000-0000-0000-0000-000000000004', auth.uid(), 50, 'Compra', 'expense', 'Compras', '2026-06-10',
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000f2', 'confirmed');

insert into r (etapa, ok, obtido)
select 'total desconta estorno e ignora pendente', total = 280 and status = 'closed', total || ' ' || status
  from public.card_invoice_totals where invoice_id = 'fa000000-0000-0000-0000-0000000000f1';

-- Pagamento parcial.
select public.pay_card_invoice('fa000000-0000-0000-0000-0000000000b1',
  'fa000000-0000-0000-0000-0000000000f1', 'fa000000-0000-0000-0000-0000000000a1', 100, '2026-05-25');
insert into r (etapa, ok, obtido)
select 'parcial: abate a fatura e não a quita', paid = 100 and status = 'closed', paid || ' ' || status
  from public.card_invoice_totals where invoice_id = 'fa000000-0000-0000-0000-0000000000f1';
insert into r (etapa, ok, obtido)
select 'parcial: tira da conta', balance = 900, balance::text
  from public.account_balances where account_id = 'fa000000-0000-0000-0000-0000000000a1';

-- A mesma chamada de novo.
select public.pay_card_invoice('fa000000-0000-0000-0000-0000000000b1',
  'fa000000-0000-0000-0000-0000000000f1', 'fa000000-0000-0000-0000-0000000000a1', 100, '2026-05-25');
insert into r (etapa, ok, obtido)
select 'repetir a chamada não paga duas vezes', count(*) = 1, count(*)::text
  from public.transactions where user_id = auth.uid() and source = 'invoice_payment';

do $$
begin
  perform public.pay_card_invoice(gen_random_uuid(), 'fa000000-0000-0000-0000-0000000000f1',
    'fa000000-0000-0000-0000-0000000000a1', 200, '2026-05-25');
  insert into r (etapa, ok, obtido) values ('pagar além do que falta é recusado', false, 'aceitou');
exception when others then
  insert into r (etapa, ok, obtido) values ('pagar além do que falta é recusado',
    sqlerrm = 'O valor passa do que falta pagar', sqlerrm);
end $$;

do $$
begin
  perform public.pay_card_invoice(gen_random_uuid(), 'fa000000-0000-0000-0000-0000000000f1',
    'fa000000-0000-0000-0000-0000000000a1', 10, current_date + 5);
  insert into r (etapa, ok, obtido) values ('data futura é recusada', false, 'aceitou');
exception when others then
  insert into r (etapa, ok, obtido) values ('data futura é recusada',
    sqlerrm = 'O pagamento não pode ter data futura', sqlerrm);
end $$;

insert into r (etapa, ok, obtido)
select 'pagar fatura não vira despesa', expense = 300, expense::text
  from public.monthly_summary where user_id = auth.uid() and month = '2026-05-01';

-- O resto rolou e é pago com a fatura seguinte: 180 + 50.
select public.pay_card_invoice('fa000000-0000-0000-0000-0000000000b2',
  'fa000000-0000-0000-0000-0000000000f2', 'fa000000-0000-0000-0000-0000000000a1', 230, '2026-06-25');
insert into r (etapa, ok, obtido)
select 'pagar a seguinte quita a que rolou', count(*) = 2, string_agg(status, ',')
  from public.card_invoice_totals
 where card_id = 'fa000000-0000-0000-0000-0000000000c1' and status = 'paid';

do $$
begin
  perform public.pay_card_invoice(gen_random_uuid(), 'fa000000-0000-0000-0000-0000000000f1',
    'fa000000-0000-0000-0000-0000000000a1', 180, '2026-06-26');
  insert into r (etapa, ok, obtido) values ('tela velha não paga de novo o que rolou', false, 'aceitou');
exception when others then
  insert into r (etapa, ok, obtido) values ('tela velha não paga de novo o que rolou',
    sqlerrm = 'Esta fatura já está paga', sqlerrm);
end $$;

-- Desfazer.
select public.undo_invoice_payment('fa000000-0000-0000-0000-0000000000b2');
insert into r (etapa, ok, obtido)
select 'desfazer devolve o dinheiro à conta', balance = 900, balance::text
  from public.account_balances where account_id = 'fa000000-0000-0000-0000-0000000000a1';
insert into r (etapa, ok, obtido)
select 'desfazer reabre as duas faturas', count(*) = 0, count(*)::text
  from public.card_invoice_totals
 where card_id = 'fa000000-0000-0000-0000-0000000000c1' and status = 'paid';

do $$
begin
  perform public.undo_invoice_payment('fa000000-0000-0000-0000-000000000001');
  insert into r (etapa, ok, obtido) values ('desfazer não apaga uma compra', false, 'apagou');
exception when others then
  insert into r (etapa, ok, obtido) values ('desfazer não apaga uma compra',
    sqlerrm = 'Pagamento não encontrado', sqlerrm);
end $$;

-- Formas inválidas.
do $$
begin
  update public.cards set last4 = '1234567812345678'
   where id = 'fa000000-0000-0000-0000-0000000000c1';
  insert into r (etapa, ok, obtido) values ('número completo não cabe no cartão', false, 'aceitou');
exception when check_violation then
  insert into r (etapa, ok, obtido) values ('número completo não cabe no cartão', true, '');
end $$;

do $$
begin
  update public.cards set is_default = true where id = 'fa000000-0000-0000-0000-0000000000c1';
  insert into public.cards (user_id, name, closing_day, due_day, is_default)
  values (auth.uid(), 'Outro', 1, 10, true);
  insert into r (etapa, ok, obtido) values ('só um cartão padrão', false, 'aceitou dois');
exception when unique_violation then
  insert into r (etapa, ok, obtido) values ('só um cartão padrão', true, '');
end $$;

-- Outro usuário não paga nem desfaz.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000fa002","role":"authenticated"}';
do $$
begin
  perform public.pay_card_invoice(gen_random_uuid(), 'fa000000-0000-0000-0000-0000000000f1',
    'fa000000-0000-0000-0000-0000000000a1', 10, '2026-05-25');
  insert into r (etapa, ok, obtido) values ('outro usuário não paga a fatura', false, 'pagou');
exception when others then
  insert into r (etapa, ok, obtido) values ('outro usuário não paga a fatura',
    sqlerrm = 'Fatura não encontrada', sqlerrm);
end $$;
do $$
begin
  perform public.undo_invoice_payment('fa000000-0000-0000-0000-0000000000b1');
  insert into r (etapa, ok, obtido) values ('outro usuário não desfaz', false, 'desfez');
exception when others then
  insert into r (etapa, ok, obtido) values ('outro usuário não desfaz',
    sqlerrm = 'Pagamento não encontrado', sqlerrm);
end $$;
do $$
begin
  perform public.delete_card('fa000000-0000-0000-0000-0000000000c1');
  insert into r (etapa, ok, obtido) values ('outro usuário não exclui', false, 'excluiu');
exception when others then
  insert into r (etapa, ok, obtido) values ('outro usuário não exclui',
    sqlerrm = 'Cartão não encontrado', sqlerrm);
end $$;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000fa001","role":"authenticated"}';

-- Mudar os dias: a aberta é refeita, a vazia some, a fechada não se mexe.
insert into public.transactions
  (id, user_id, amount, description, type, category, date, card_id, card_invoice_id, confirmation_status) values
  ('fa000000-0000-0000-0000-000000000005', auth.uid(), 70, 'Compra', 'expense', 'Compras', current_date,
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000f3', 'confirmed');
select public.change_card_cycle('fa000000-0000-0000-0000-0000000000c1', 5::smallint, 15::smallint,
  jsonb_build_array(jsonb_build_object(
    'reference_month', date_trunc('month', current_date + 95)::date,
    'closing_date', current_date + 95, 'due_date', current_date + 105,
    'transaction_ids', jsonb_build_array('fa000000-0000-0000-0000-000000000005'))));
insert into r (etapa, ok, obtido)
select 'mudar os dias leva a compra para a fatura nova',
       i.closing_date = current_date + 95, i.closing_date::text
  from public.transactions t join public.card_invoices i on i.id = t.card_invoice_id
 where t.id = 'fa000000-0000-0000-0000-000000000005';
insert into r (etapa, ok, obtido)
select 'mudar os dias apaga a aberta que esvaziou e guarda as fechadas', count(*) = 3, count(*)::text
  from public.card_invoices where card_id = 'fa000000-0000-0000-0000-0000000000c1';

do $$
begin
  perform public.change_card_cycle('fa000000-0000-0000-0000-0000000000c1', 6::smallint, 15::smallint,
    '[{"reference_month":"2026-05-01","closing_date":"2026-05-06","due_date":"2026-05-15","transaction_ids":[]}]');
  insert into r (etapa, ok, obtido) values ('fatura fechada não muda de data', false, 'mudou');
exception when others then
  insert into r (etapa, ok, obtido) values ('fatura fechada não muda de data',
    sqlerrm = 'Uma fatura já fechada não pode mudar de data', sqlerrm);
end $$;
insert into r (etapa, ok, obtido)
select 'plano recusado não troca os dias do cartão', closing_day = 5, closing_day::text
  from public.cards where id = 'fa000000-0000-0000-0000-0000000000c1';

-- Excluir com compra parcelada.
insert into public.installment_purchases
  (id, user_id, description, total_amount, installments, first_due_date, card_id) values
  ('fa000000-0000-0000-0000-0000000000d1', auth.uid(), 'TV', 200, 2, current_date,
   'fa000000-0000-0000-0000-0000000000c1');
insert into public.transactions
  (user_id, amount, description, type, category, date, card_id, installment_purchase_id,
   installment_number, installments_total, confirmation_status) values
  (auth.uid(), 100, 'TV (1/2)', 'expense', 'Casa', current_date,
   'fa000000-0000-0000-0000-0000000000c1', 'fa000000-0000-0000-0000-0000000000d1', 1, 2, 'confirmed');
select public.delete_card('fa000000-0000-0000-0000-0000000000c1');
insert into r (etapa, ok, obtido)
select 'excluir o cartão guarda as compras e as parcelas',
       count(*) = 6 and count(card_id) = 0 and count(card_invoice_id) = 0
         and count(*) filter (where installments_total = 2) = 1,
       count(*)::text
  from public.transactions where user_id = auth.uid() and type <> 'transfer';
insert into r (etapa, ok, obtido)
select 'excluir leva cartão, faturas e cabeçalho',
       not exists (select 1 from public.cards where user_id = auth.uid())
       and not exists (select 1 from public.card_invoices where user_id = auth.uid())
       and not exists (select 1 from public.installment_purchases where user_id = auth.uid()), '';

reset role;
insert into r (etapa, ok, obtido)
select 'visitante não chama as funções',
  not has_function_privilege('anon', 'public.pay_card_invoice(uuid,uuid,uuid,numeric,date)', 'execute')
  and not has_function_privilege('anon', 'public.undo_invoice_payment(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.delete_card(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.change_card_cycle(uuid,smallint,smallint,jsonb)', 'execute'), '';

select etapa, case when ok then 'PASSOU' else 'FALHA' end as resultado, obtido from r order by n;
rollback;
