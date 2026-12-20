-- 0007_drop_denormalized_balance.sql
-- O saldo agora vem da view user_balances, derivada do ledger.
-- Manter users.balance ao lado criaria duas fontes de verdade: era exatamente
-- esse campo que ficava defasado depois de editar ou excluir lançamento.
alter table public.users drop column if exists balance;
