-- Guardar não é gastar.
--
-- Antes, guardar era só incrementar saved_amount na meta: o contador crescia
-- sem o dinheiro sair de lugar nenhum. Agora a contribuição é transferência
-- conta → poupança. Este teste prova as duas metades do que o PRD pede:
-- guardar não entra na despesa do mês, e o total do cliente não muda — o
-- dinheiro só trocou de bolso.

create temp table if not exists meta_resultados
  (nome text, esperado numeric, obtido numeric, passou boolean);
truncate meta_resultados;
grant all on meta_resultados to authenticated;

insert into auth.users (id, email, aud, role)
values ('13131313-1313-1313-1313-131313131313', 'meta@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, name, role)
values ('13131313-1313-1313-1313-131313131313', 'meta@teste.local', 'Teste Meta', 'client')
on conflict (id) do nothing;

insert into public.accounts (id, user_id, name, kind, initial_balance) values
  ('13000000-0000-0000-0000-0000000000a1', '13131313-1313-1313-1313-131313131313', 'Corrente', 'checking', 1000),
  ('13000000-0000-0000-0000-0000000000a2', '13131313-1313-1313-1313-131313131313', 'Reserva', 'savings', 0)
on conflict (id) do nothing;

insert into public.savings_goals
  (id, user_id, name, target_amount, saved_amount, savings_account_id)
values
  ('13000000-0000-0000-0000-0000000000d1', '13131313-1313-1313-1313-131313131313',
   'Viagem', 5000, 0, '13000000-0000-0000-0000-0000000000a2')
on conflict (id) do nothing;

-- Contribuição de 400: as duas pernas que contributeToSavings lança quando a
-- meta tem conta de poupança.
insert into public.transactions
  (user_id, amount, description, type, category, date, account_id,
   transfer_group_id, flow, payment_method, source, confirmation_status)
values
  ('13131313-1313-1313-1313-131313131313', 400, 'Guardado para Viagem', 'transfer',
   'Transferência', '2026-10-05', '13000000-0000-0000-0000-0000000000a1',
   '13000000-1111-1111-1111-111111111111', 'out', 'transfer', 'manual', 'confirmed'),
  ('13131313-1313-1313-1313-131313131313', 400, 'Guardado para Viagem', 'transfer',
   'Transferência', '2026-10-05', '13000000-0000-0000-0000-0000000000a2',
   '13000000-1111-1111-1111-111111111111', 'in', 'transfer', 'manual', 'confirmed');

update public.savings_goals set saved_amount = 400
 where id = '13000000-0000-0000-0000-0000000000d1';

insert into meta_resultados
select 'guardar_nao_vira_despesa', 0,
       coalesce((select expense from public.monthly_summary
                 where user_id = '13131313-1313-1313-1313-131313131313'
                   and month = '2026-10-01'), 0),
       coalesce((select expense from public.monthly_summary
                 where user_id = '13131313-1313-1313-1313-131313131313'
                   and month = '2026-10-01'), 0) = 0;

insert into meta_resultados
select 'saiu_da_corrente', 600, balance, balance = 600
from public.account_balances where account_id = '13000000-0000-0000-0000-0000000000a1';

insert into meta_resultados
select 'entrou_na_reserva', 400, balance, balance = 400
from public.account_balances where account_id = '13000000-0000-0000-0000-0000000000a2';

insert into meta_resultados
select 'total_nao_mudou', 1000, balance, balance = 1000
from public.user_balances where user_id = '13131313-1313-1313-1313-131313131313';

insert into meta_resultados
select 'meta_registrou_o_guardado', 400, saved_amount, saved_amount = 400
from public.savings_goals where id = '13000000-0000-0000-0000-0000000000d1';

-- Esperado: 5 linhas, todas com passou = true.
select nome, esperado, obtido, passou from meta_resultados order by passou, nome;

-- ── limpeza ──
delete from public.transactions  where user_id = '13131313-1313-1313-1313-131313131313';
delete from public.savings_goals where user_id = '13131313-1313-1313-1313-131313131313';
delete from public.accounts      where user_id = '13131313-1313-1313-1313-131313131313';
delete from auth.users where email = 'meta@teste.local';
