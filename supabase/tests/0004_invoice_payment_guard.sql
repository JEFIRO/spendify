-- Pagar a mesma fatura duas vezes não pode debitar a conta duas vezes.
--
-- Encontrado rodando no aparelho: a tela de fatura segurava uma cópia velha
-- do objeto, continuava mostrando "Pagar fatura" depois do pagamento, e um
-- segundo toque tirou R$ 1.000 a mais da conta. A despesa do mês não dobrou
-- (a regra de neutralidade segurou), mas o saldo saiu errado.
--
-- A correção põe a tranca na própria linha da fatura: o pagamento só é
-- lançado se o UPDATE condicional conseguir quitá-la. Este teste prova esse
-- mecanismo, que é no que TransactionRepository.payInvoice se apoia.

create temp table if not exists guarda_resultados
  (nome text, esperado numeric, obtido numeric, passou boolean);
truncate guarda_resultados;
grant all on guarda_resultados to authenticated;

insert into auth.users (id, email, aud, role)
values ('77777777-7777-7777-7777-777777777777', 'guarda@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, name, role)
values ('77777777-7777-7777-7777-777777777777', 'guarda@teste.local', 'Teste Guarda', 'client')
on conflict (id) do nothing;

insert into public.accounts (id, user_id, name, kind, initial_balance)
values ('aa000000-0000-0000-0000-0000000000a1', '77777777-7777-7777-7777-777777777777',
        'Conta', 'checking', 1000)
on conflict (id) do nothing;

insert into public.cards (id, user_id, name, closing_day, due_day)
values ('aa000000-0000-0000-0000-0000000000c1', '77777777-7777-7777-7777-777777777777',
        'Cartão', 20, 28)
on conflict (id) do nothing;

insert into public.card_invoices (id, user_id, card_id, reference_month, closing_date, due_date, status)
values ('aa000000-0000-0000-0000-0000000000f1', '77777777-7777-7777-7777-777777777777',
        'aa000000-0000-0000-0000-0000000000c1', '2026-05-01', '2026-05-20', '2026-05-28', 'closed')
on conflict (id) do nothing;

-- A compra que forma a fatura.
insert into public.transactions
  (user_id, amount, description, type, category, date, card_id, card_invoice_id,
   payment_method, source, confirmation_status)
values
  ('77777777-7777-7777-7777-777777777777', 150, 'Compra', 'expense', 'Compras', '2026-05-10',
   'aa000000-0000-0000-0000-0000000000c1', 'aa000000-0000-0000-0000-0000000000f1',
   'credit', 'manual', 'confirmed');

-- Duas tentativas de pagamento, como o repositório faz: quita primeiro,
-- condicionalmente, e só lança a saída se a quitação pegou.
do $$
declare
  quitou uuid;
  tentativa int;
begin
  for tentativa in 1..2 loop
    update public.card_invoices
       set status = 'paid', paid_at = now()
     where id = 'aa000000-0000-0000-0000-0000000000f1'
       and status <> 'paid'
    returning id into quitou;

    if quitou is not null then
      insert into public.transactions
        (user_id, amount, description, type, category, date, account_id,
         card_invoice_id, transfer_group_id, flow, payment_method, source,
         confirmation_status)
      values
        ('77777777-7777-7777-7777-777777777777', 150, 'Pagamento de fatura', 'transfer',
         'Transferência', '2026-05-28', 'aa000000-0000-0000-0000-0000000000a1',
         'aa000000-0000-0000-0000-0000000000f1', gen_random_uuid(), 'out', 'transfer',
         'invoice_payment', 'confirmed');
    end if;

    quitou := null;
  end loop;
end $$;

insert into guarda_resultados
select 'pagou_uma_vez_so', 1, count(*), count(*) = 1
from public.transactions
where user_id = '77777777-7777-7777-7777-777777777777'
  and source = 'invoice_payment';

insert into guarda_resultados
select 'debitou_a_conta_uma_vez_so', 850, balance, balance = 850
from public.account_balances
where account_id = 'aa000000-0000-0000-0000-0000000000a1';

insert into guarda_resultados
select 'despesa_do_mes_intacta', 150, coalesce(expense, 0), coalesce(expense, 0) = 150
from public.monthly_summary
where user_id = '77777777-7777-7777-7777-777777777777' and month = '2026-05-01';

insert into guarda_resultados
select 'fatura_quitada', 1,
       case when status = 'paid' then 1 else 0 end,
       status = 'paid'
from public.card_invoices where id = 'aa000000-0000-0000-0000-0000000000f1';

-- Esperado: 4 linhas, todas com passou = true.
select nome, esperado, obtido, passou from guarda_resultados order by passou, nome;
