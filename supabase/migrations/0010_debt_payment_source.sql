-- Origem própria para pagamento de parcela de dívida.
--
-- invoice_payment já tinha a sua, pelo mesmo motivo: saber de onde a
-- movimentação veio muda como ela é lida no relatório. Parcela de dívida é
-- a única saída deste app que conta como despesa sem ser compra, então
-- distingui-la importa.
--
-- Descoberto por supabase/tests/0005_debt_payment.sql: o código em Dart já
-- gravava 'debt_payment' e o check do banco recusava.

alter table public.transactions
  drop constraint if exists transactions_source_check;

alter table public.transactions
  add constraint transactions_source_check
  check (
    source is null
    or source = any (array[
      'manual', 'sms', 'csv', 'audio', 'split', 'settlement',
      'recurrence', 'installment', 'invoice_payment', 'debt_payment'
    ])
  );
