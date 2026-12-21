-- A meta de poupança aponta para a conta onde o dinheiro realmente fica.
--
-- Sem isso, guardar era só incrementar saved_amount: o contador da meta
-- crescia sem o dinheiro sair de lugar nenhum, e o saldo das contas não
-- refletia o que estava guardado. Com a conta ligada, a contribuição vira
-- transferência conta → poupança: neutra na despesa do mês, como o PRD pede,
-- e visível no saldo das duas pontas.

alter table public.savings_goals
  add column if not exists savings_account_id uuid
    references public.accounts(id) on delete set null;

comment on column public.savings_goals.savings_account_id is
  'Conta onde o dinheiro guardado fica. Nula: a contribuição só sai da conta de origem, sem destino registrado.';
