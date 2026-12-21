-- Confirmar é o que faz a movimentação valer.
--
-- 0003 já prova que pendente não entra no mês nem no saldo. Aqui o outro
-- lado: ao confirmar, ela passa a contar — nos dois, no mesmo instante.
-- É a promessa que a tela "A confirmar" faz ao cliente.

create temp table if not exists conf_resultados
  (nome text, esperado numeric, obtido numeric, passou boolean);
truncate conf_resultados;
grant all on conf_resultados to authenticated;

insert into auth.users (id, email, aud, role)
values ('99999999-9999-9999-9999-999999999999', 'confirma@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, name, role)
values ('99999999-9999-9999-9999-999999999999', 'confirma@teste.local', 'Teste Confirma', 'client')
on conflict (id) do nothing;

insert into public.accounts (id, user_id, name, kind, initial_balance)
values ('ff000000-0000-0000-0000-0000000000a1', '99999999-9999-9999-9999-999999999999',
        'Conta', 'checking', 1000)
on conflict (id) do nothing;

-- Pendente, como a recorrência cria.
insert into public.transactions
  (id, user_id, amount, description, type, category, date, account_id,
   payment_method, source, confirmation_status)
values
  ('ff000000-0000-0000-0000-00000000000b', '99999999-9999-9999-9999-999999999999',
   300, 'Aluguel', 'expense', 'Contas', '2026-09-05',
   'ff000000-0000-0000-0000-0000000000a1', 'debit', 'recurrence', 'pending');

insert into conf_resultados
select 'pendente_nao_conta_no_mes', 0,
       coalesce((select expense from public.monthly_summary
                 where user_id = '99999999-9999-9999-9999-999999999999'
                   and month = '2026-09-01'), 0),
       coalesce((select expense from public.monthly_summary
                 where user_id = '99999999-9999-9999-9999-999999999999'
                   and month = '2026-09-01'), 0) = 0;

insert into conf_resultados
select 'pendente_nao_mexe_no_saldo', 1000, balance, balance = 1000
from public.account_balances where account_id = 'ff000000-0000-0000-0000-0000000000a1';

-- Confirma.
update public.transactions
   set confirmation_status = 'confirmed'
 where id = 'ff000000-0000-0000-0000-00000000000b';

insert into conf_resultados
select 'confirmada_conta_no_mes', 300, coalesce(expense, 0), coalesce(expense, 0) = 300
from public.monthly_summary
where user_id = '99999999-9999-9999-9999-999999999999' and month = '2026-09-01';

insert into conf_resultados
select 'confirmada_sai_do_saldo', 700, balance, balance = 700
from public.account_balances where account_id = 'ff000000-0000-0000-0000-0000000000a1';

-- Descartar uma pendente não deixa rastro: ela nunca valeu.
insert into public.transactions
  (id, user_id, amount, description, type, category, date, account_id,
   payment_method, source, confirmation_status)
values
  ('ff000000-0000-0000-0000-00000000000c', '99999999-9999-9999-9999-999999999999',
   999, 'Errado', 'expense', 'Contas', '2026-09-20',
   'ff000000-0000-0000-0000-0000000000a1', 'debit', 'sms', 'pending');

delete from public.transactions where id = 'ff000000-0000-0000-0000-00000000000c';

insert into conf_resultados
select 'descartar_nao_deixa_rastro', 300, coalesce(expense, 0), coalesce(expense, 0) = 300
from public.monthly_summary
where user_id = '99999999-9999-9999-9999-999999999999' and month = '2026-09-01';

insert into conf_resultados
select 'saldo_apos_descarte', 700, balance, balance = 700
from public.account_balances where account_id = 'ff000000-0000-0000-0000-0000000000a1';

-- Esperado: 6 linhas, todas com passou = true.
select nome, esperado, obtido, passou from conf_resultados order by passou, nome;

-- ── limpeza ──
delete from public.transactions where user_id = '99999999-9999-9999-9999-999999999999';
delete from public.accounts      where user_id = '99999999-9999-9999-9999-999999999999';
delete from auth.users where email = 'confirma@teste.local';
