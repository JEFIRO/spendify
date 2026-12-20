-- Parcela de dívida É despesa — e é a única saída deste app que é.
--
-- Transferência, pagamento de fatura e contribuição para meta não entram no
-- mês, cada uma por um motivo. A parcela de dívida entra, porque a dívida
-- chegou pelo diagnóstico: é um passivo que já existia antes do app e nunca
-- passou por mês nenhum. Contá-la é o que mostra o peso real da dívida no
-- orçamento. Este teste fixa essa diferença, para ninguém "consertar" depois
-- achando que é incoerência.

create temp table if not exists divida_resultados
  (nome text, esperado numeric, obtido numeric, passou boolean);
truncate divida_resultados;
grant all on divida_resultados to authenticated;

insert into auth.users (id, email, aud, role)
values ('88888888-8888-8888-8888-888888888888', 'divida@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, name, role)
values ('88888888-8888-8888-8888-888888888888', 'divida@teste.local', 'Teste Dívida', 'client')
on conflict (id) do nothing;

insert into public.accounts (id, user_id, name, kind, initial_balance)
values ('bb000000-0000-0000-0000-0000000000a1', '88888888-8888-8888-8888-888888888888',
        'Conta', 'checking', 1000)
on conflict (id) do nothing;

-- Dívida de 1.000 em 4 parcelas de 250.
insert into public.debts
  (id, user_id, name, creditor, original_amount, remaining_amount,
   installment_amount, installments_total, installments_paid, status)
values
  ('bb000000-0000-0000-0000-0000000000d1', '88888888-8888-8888-8888-888888888888',
   'Empréstimo', 'Banco', 1000, 1000, 250, 4, 0, 'active')
on conflict (id) do nothing;

-- Paga uma parcela, como payDebtInstallment faz.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id, debt_id,
   payment_method, source, confirmation_status)
values
  ('88888888-8888-8888-8888-888888888888', 250, 'Parcela — Empréstimo', 'expense',
   'Dívidas', '2026-07-10', 'bb000000-0000-0000-0000-0000000000a1',
   'bb000000-0000-0000-0000-0000000000d1', 'debit', 'debt_payment', 'confirmed');

update public.debts
   set remaining_amount = 750, installments_paid = 1
 where id = 'bb000000-0000-0000-0000-0000000000d1';

insert into divida_resultados
select 'parcela_vira_despesa_do_mes', 250, coalesce(expense, 0), coalesce(expense, 0) = 250
from public.monthly_summary
where user_id = '88888888-8888-8888-8888-888888888888' and month = '2026-07-01';

insert into divida_resultados
select 'parcela_sai_da_conta', 750, balance, balance = 750
from public.account_balances
where account_id = 'bb000000-0000-0000-0000-0000000000a1';

insert into divida_resultados
select 'saldo_devedor_cai', 750, remaining_amount, remaining_amount = 750
from public.debts where id = 'bb000000-0000-0000-0000-0000000000d1';

insert into divida_resultados
select 'conta_as_parcelas_pagas', 1, installments_paid, installments_paid = 1
from public.debts where id = 'bb000000-0000-0000-0000-0000000000d1';

-- Quitar o restante encerra a dívida.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id, debt_id,
   payment_method, source, confirmation_status)
values
  ('88888888-8888-8888-8888-888888888888', 750, 'Parcela — Empréstimo', 'expense',
   'Dívidas', '2026-08-10', 'bb000000-0000-0000-0000-0000000000a1',
   'bb000000-0000-0000-0000-0000000000d1', 'debit', 'debt_payment', 'confirmed');

update public.debts
   set remaining_amount = 0, installments_paid = 2, status = 'settled'
 where id = 'bb000000-0000-0000-0000-0000000000d1';

insert into divida_resultados
select 'quita_e_encerra', 1,
       case when status = 'settled' and remaining_amount = 0 then 1 else 0 end,
       status = 'settled' and remaining_amount = 0
from public.debts where id = 'bb000000-0000-0000-0000-0000000000d1';

insert into divida_resultados
select 'julho_nao_mudou_em_agosto', 250, coalesce(expense, 0), coalesce(expense, 0) = 250
from public.monthly_summary
where user_id = '88888888-8888-8888-8888-888888888888' and month = '2026-07-01';

insert into divida_resultados
select 'agosto_conta_o_resto', 750, coalesce(expense, 0), coalesce(expense, 0) = 750
from public.monthly_summary
where user_id = '88888888-8888-8888-8888-888888888888' and month = '2026-08-01';

-- Esperado: 7 linhas, todas com passou = true.
select nome, esperado, obtido, passou from divida_resultados order by passou, nome;

-- ── limpeza ──
delete from public.transactions where user_id = '88888888-8888-8888-8888-888888888888';
delete from public.debts         where user_id = '88888888-8888-8888-8888-888888888888';
delete from public.accounts      where user_id = '88888888-8888-8888-8888-888888888888';
delete from auth.users where email = 'divida@teste.local';
