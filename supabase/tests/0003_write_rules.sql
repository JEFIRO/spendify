-- Regras de escrita financeira — risco nº 4 do PRD.
--
-- O risco: pagamento de fatura e contribuição para meta aparecerem como
-- despesa, inflando o mês e tornando a margem do cliente errada. É o tipo
-- de erro que ninguém percebe olhando a tela — só fechando a conta na mão.
--
-- Cada bloco reproduz exatamente as linhas que lib/data/repositories/
-- transaction_repository.dart insere, e confere o efeito nas views.

create temp table if not exists reg_resultados (nome text, esperado numeric, obtido numeric, passou boolean);
truncate reg_resultados;

-- ── fixtures ──
insert into auth.users (id, email, aud, role)
values ('66666666-6666-6666-6666-666666666666', 'regras@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, name, role)
values ('66666666-6666-6666-6666-666666666666', 'regras@teste.local', 'Teste Regras', 'client')
on conflict (id) do nothing;

insert into public.accounts (id, user_id, name, kind, initial_balance) values
  ('cc000000-0000-0000-0000-00000000000a', '66666666-6666-6666-6666-666666666666', 'Conta A', 'checking', 1000),
  ('cc000000-0000-0000-0000-00000000000b', '66666666-6666-6666-6666-666666666666', 'Conta B', 'savings', 0)
on conflict (id) do nothing;

insert into public.cards (id, user_id, name, closing_day, due_day)
values ('dd000000-0000-0000-0000-00000000000c', '66666666-6666-6666-6666-666666666666', 'Cartão Teste', 20, 28)
on conflict (id) do nothing;

insert into public.card_invoices (id, user_id, card_id, reference_month, closing_date, due_date)
values ('ee000000-0000-0000-0000-00000000000f', '66666666-6666-6666-6666-666666666666',
        'dd000000-0000-0000-0000-00000000000c', '2026-03-01', '2026-03-20', '2026-03-28')
on conflict (id) do nothing;

-- ╔══ 1. Transferência entre contas é neutra ══╗
-- Duas pernas, mesmo grupo, type 'transfer'.
insert into public.transactions
  (user_id, amount, description, type, category, date, transfer_group_id, payment_method, source, confirmation_status, account_id, flow)
values
  ('66666666-6666-6666-6666-666666666666', 200, 'Transferência', 'transfer', 'Transferência', '2026-03-10',
   'aaaaaaaa-1111-1111-1111-111111111111', 'transfer', 'manual', 'confirmed', 'cc000000-0000-0000-0000-00000000000a', 'out'),
  ('66666666-6666-6666-6666-666666666666', 200, 'Transferência', 'transfer', 'Transferência', '2026-03-10',
   'aaaaaaaa-1111-1111-1111-111111111111', 'transfer', 'manual', 'confirmed', 'cc000000-0000-0000-0000-00000000000b', 'in');

insert into reg_resultados
select 'transferencia_nao_vira_despesa', 0, coalesce(expense, 0), coalesce(expense, 0) = 0
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'transferencia_nao_vira_receita', 0, coalesce(income, 0), coalesce(income, 0) = 0
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'transferencia_debita_a_origem', 800, balance, balance = 800
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000a';

insert into reg_resultados
select 'transferencia_credita_o_destino', 200, balance, balance = 200
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000b';

insert into reg_resultados
select 'transferencia_nao_muda_o_total', 1000, balance, balance = 1000
from public.user_balances where user_id='66666666-6666-6666-6666-666666666666';

-- ╔══ 2. Compra no crédito ══╗
-- Despesa na data da compra, ligada à fatura, sem tocar em conta nenhuma.
insert into public.transactions
  (user_id, amount, description, type, category, date, card_id, card_invoice_id, payment_method, source, confirmation_status)
values
  ('66666666-6666-6666-6666-666666666666', 150, 'Compra no crédito', 'expense', 'Compras', '2026-03-12',
   'dd000000-0000-0000-0000-00000000000c', 'ee000000-0000-0000-0000-00000000000f', 'credit', 'manual', 'confirmed');

insert into reg_resultados
select 'compra_no_credito_vira_despesa', 150, coalesce(expense, 0), coalesce(expense, 0) = 150
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'compra_no_credito_nao_mexe_na_conta', 800, balance, balance = 800
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000a';

insert into reg_resultados
select 'compra_no_credito_entra_na_fatura', 150, total, total = 150
from public.card_invoice_totals where invoice_id='ee000000-0000-0000-0000-00000000000f';

-- ╔══ 3. Pagamento de fatura NÃO duplica a despesa ══╗
-- Este é o critério 8 do PRD e o risco nº 4. Se o pagamento entrasse como
-- despesa, o mês fecharia com 300 em vez de 150 — a compra contada duas vezes.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id, card_invoice_id, transfer_group_id, flow, payment_method, source, confirmation_status)
values
  ('66666666-6666-6666-6666-666666666666', 150, 'Pagamento de fatura', 'transfer', 'Transferência', '2026-03-28',
   'cc000000-0000-0000-0000-00000000000a', 'ee000000-0000-0000-0000-00000000000f',
   'bbbbbbbb-2222-2222-2222-222222222222', 'out', 'transfer', 'invoice_payment', 'confirmed');

update public.card_invoices set status='paid' where id='ee000000-0000-0000-0000-00000000000f';

insert into reg_resultados
select 'pagamento_de_fatura_nao_duplica_despesa', 150, coalesce(expense, 0), coalesce(expense, 0) = 150
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'pagamento_de_fatura_sai_da_conta', 650, balance, balance = 650
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000a';

insert into reg_resultados
select 'pagamento_nao_infla_a_fatura', 150, total, total = 150
from public.card_invoice_totals where invoice_id='ee000000-0000-0000-0000-00000000000f';

-- ╔══ 4. Contribuição para meta ══╗
-- Sem conta de poupança destino, o repositório registra só a saída. Então
-- ela é neutra na DESPESA, mas o dinheiro sai do saldo consolidado — o que
-- é coerente: foi separado para fora das contas acompanhadas.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id, transfer_group_id, flow, payment_method, source, confirmation_status)
values
  ('66666666-6666-6666-6666-666666666666', 100, 'Contribuição para meta', 'transfer', 'Transferência', '2026-03-15',
   'cc000000-0000-0000-0000-00000000000a', 'cccccccc-3333-3333-3333-333333333333', 'out', 'transfer', 'manual', 'confirmed');

insert into reg_resultados
select 'contribuicao_de_meta_nao_vira_despesa', 150, coalesce(expense, 0), coalesce(expense, 0) = 150
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'contribuicao_de_meta_sai_da_conta', 550, balance, balance = 550
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000a';

-- ╔══ 5. Pendente não conta ══╗
-- Recorrência materializada nasce pendente e só vale depois de confirmada.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id, payment_method, source, confirmation_status)
values
  ('66666666-6666-6666-6666-666666666666', 999, 'Aluguel (pendente)', 'expense', 'Contas', '2026-03-05',
   'cc000000-0000-0000-0000-00000000000a', 'debit', 'recurrence', 'pending');

insert into reg_resultados
select 'pendente_nao_entra_na_despesa', 150, coalesce(expense, 0), coalesce(expense, 0) = 150
from public.monthly_summary where user_id='66666666-6666-6666-6666-666666666666' and month='2026-03-01';

insert into reg_resultados
select 'pendente_nao_mexe_no_saldo', 550, balance, balance = 550
from public.account_balances where account_id='cc000000-0000-0000-0000-00000000000a';

-- Falhas primeiro. Resultado esperado: 15 linhas, todas com passou = true.
select nome, esperado, obtido, passou from reg_resultados order by passou, nome;

-- ── limpeza ──
delete from public.transactions  where user_id = '66666666-6666-6666-6666-666666666666';
delete from public.card_invoices where user_id = '66666666-6666-6666-6666-666666666666';
delete from public.cards         where user_id = '66666666-6666-6666-6666-666666666666';
delete from public.accounts      where user_id = '66666666-6666-6666-6666-666666666666';
delete from auth.users where email = 'regras@teste.local';
