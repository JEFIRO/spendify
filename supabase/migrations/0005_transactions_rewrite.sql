-- 0005_transactions_rewrite.sql
-- Movimentação passa a carregar conta/cartão, forma de pagamento, origem,
-- situação de confirmação, parcelamento e grupo de transferência.
--
-- Regras do PRD que este desenho resolve:
--   * Compra no cartão é despesa na DATA DA COMPRA e não mexe no saldo da conta;
--     ela entra na fatura (card_invoice_id).
--   * Pagamento de fatura é TRANSFERÊNCIA (type='transfer'), nunca despesa nova —
--     é assim que a despesa não é contada duas vezes.
--   * Transferência entre contas próprias é neutra em receita e despesa: são duas
--     linhas com o mesmo transfer_group_id, uma com flow='out' e outra 'in'.

alter table public.transactions
  add column if not exists account_id              uuid references public.accounts(id) on delete set null,
  add column if not exists card_id                 uuid references public.cards(id) on delete set null,
  add column if not exists card_invoice_id         uuid references public.card_invoices(id) on delete set null,
  add column if not exists installment_purchase_id uuid references public.installment_purchases(id) on delete cascade,
  add column if not exists recurrence_id           uuid references public.recurrences(id) on delete set null,
  add column if not exists debt_id                 uuid references public.debts(id) on delete set null,
  add column if not exists payment_method          text,
  add column if not exists confirmation_status     text not null default 'confirmed',
  add column if not exists installment_number      smallint,
  add column if not exists installments_total      smallint,
  add column if not exists transfer_group_id       uuid,
  add column if not exists flow                    text,
  add column if not exists updated_at              timestamptz not null default now();

-- type ganha 'transfer'
alter table public.transactions drop constraint if exists transactions_type_check;
alter table public.transactions
  add constraint transactions_type_check
  check (type in ('income','expense','transfer'));

alter table public.transactions drop constraint if exists transactions_source_check;
alter table public.transactions
  add constraint transactions_source_check
  check (source is null or source in
    ('manual','sms','csv','audio','split','settlement','recurrence','installment','invoice_payment'));

alter table public.transactions drop constraint if exists transactions_payment_method_check;
alter table public.transactions
  add constraint transactions_payment_method_check
  check (payment_method is null or payment_method in
    ('cash','debit','credit','pix','boleto','transfer','other'));

alter table public.transactions drop constraint if exists transactions_confirmation_check;
alter table public.transactions
  add constraint transactions_confirmation_check
  check (confirmation_status in ('pending','confirmed'));

-- Transferência precisa de grupo e direção; receita/despesa não usam flow.
alter table public.transactions drop constraint if exists transactions_transfer_shape;
alter table public.transactions
  add constraint transactions_transfer_shape
  check (
    (type = 'transfer' and transfer_group_id is not null and flow in ('in','out'))
    or (type <> 'transfer' and flow is null)
  );

-- Compra no cartão não sai da conta; movimento de conta não tem cartão.
alter table public.transactions drop constraint if exists transactions_source_of_money;
alter table public.transactions
  add constraint transactions_source_of_money
  check (not (card_id is not null and account_id is not null));

-- Parcela: número e total andam juntos.
alter table public.transactions drop constraint if exists transactions_installment_shape;
alter table public.transactions
  add constraint transactions_installment_shape
  check (
    (installment_number is null and installments_total is null)
    or (installment_number is not null and installments_total is not null
        and installment_number between 1 and installments_total)
  );

create index if not exists transactions_account_idx
  on public.transactions (account_id, date) where account_id is not null;
create index if not exists transactions_invoice_idx
  on public.transactions (card_invoice_id) where card_invoice_id is not null;
create index if not exists transactions_transfer_idx
  on public.transactions (transfer_group_id) where transfer_group_id is not null;
create index if not exists transactions_pending_idx
  on public.transactions (user_id, date) where confirmation_status = 'pending';

-- O profissional vinculado passa a ler as movimentações do cliente.
drop policy if exists transactions_own on public.transactions;

create policy transactions_read on public.transactions
  for select using (public.owns_or_advises(user_id));

create policy transactions_write on public.transactions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Mesma abertura de leitura para metas e limites, que o painel profissional usa.
drop policy if exists spending_goals_own on public.spending_goals;
create policy spending_goals_read on public.spending_goals
  for select using (public.owns_or_advises(user_id));
create policy spending_goals_write on public.spending_goals
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists savings_goals_own on public.savings_goals;
create policy savings_goals_read on public.savings_goals
  for select using (public.owns_or_advises(user_id));
create policy savings_goals_write on public.savings_goals
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
