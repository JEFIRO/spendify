-- 0004_financial_core.sql
-- Contas, cartões, faturas, dívidas, recorrências e compras parceladas.
-- Entidades que o PRD exige e que o esqueleto do Spendify não tinha.

-- Dono da linha, ou profissional vinculado a ele. Usada em todas as políticas
-- financeiras: o cliente escreve, o profissional só lê.
create or replace function public.owns_or_advises(uid uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select uid = auth.uid() or public.is_my_client(uid);
$$;

revoke all on function public.owns_or_advises(uuid) from public, anon;
grant execute on function public.owns_or_advises(uuid) to authenticated;

-- ============================================================ contas

create table if not exists public.accounts (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users(id) on delete cascade,
  name            text not null,
  kind            text not null default 'checking'
                  check (kind in ('checking','savings','cash','investment','other')),
  initial_balance numeric(14,2) not null default 0,
  archived        boolean not null default false,
  created_at      timestamptz not null default now()
);

create index if not exists accounts_user_idx on public.accounts (user_id) where not archived;

-- ============================================================ cartões

create table if not exists public.cards (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references auth.users(id) on delete cascade,
  name               text not null,
  credit_limit       numeric(14,2),
  closing_day        smallint not null check (closing_day between 1 and 31),
  due_day            smallint not null check (due_day between 1 and 31),
  payment_account_id uuid references public.accounts(id) on delete set null,
  archived           boolean not null default false,
  created_at         timestamptz not null default now()
);

create index if not exists cards_user_idx on public.cards (user_id) where not archived;

-- Fatura: uma por cartão por mês de referência.
create table if not exists public.card_invoices (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users(id) on delete cascade,
  card_id         uuid not null references public.cards(id) on delete cascade,
  reference_month date not null,
  closing_date    date not null,
  due_date        date not null,
  status          text not null default 'open'
                  check (status in ('open','closed','paid')),
  paid_at         timestamptz,
  created_at      timestamptz not null default now(),
  unique (card_id, reference_month)
);

create index if not exists invoices_user_due_idx
  on public.card_invoices (user_id, due_date);

-- ============================================================ dívidas

create table if not exists public.debts (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references auth.users(id) on delete cascade,
  name               text not null,
  creditor           text not null default '',
  original_amount    numeric(14,2) not null default 0,
  remaining_amount   numeric(14,2) not null default 0,
  installment_amount numeric(14,2),
  installments_total smallint,
  installments_paid  smallint not null default 0,
  interest_rate      numeric(6,3),
  due_day            smallint check (due_day between 1 and 31),
  started_on         date,
  status             text not null default 'active'
                     check (status in ('active','settled','renegotiated')),
  created_at         timestamptz not null default now()
);

create index if not exists debts_user_idx on public.debts (user_id) where status = 'active';

-- ============================================================ recorrências

create table if not exists public.recurrences (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  description  text not null,
  amount       numeric(14,2) not null,
  type         text not null check (type in ('income','expense')),
  category     text not null default 'Outros',
  account_id   uuid references public.accounts(id) on delete set null,
  card_id      uuid references public.cards(id) on delete set null,
  day_of_month smallint not null check (day_of_month between 1 and 31),
  start_date   date not null default current_date,
  end_date     date,
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

create index if not exists recurrences_user_idx on public.recurrences (user_id) where active;

-- ============================================================ compras parceladas
-- A compra é o cabeçalho; as N parcelas viram linhas em transactions
-- apontando para installment_purchase_id.

create table if not exists public.installment_purchases (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users(id) on delete cascade,
  description     text not null,
  total_amount    numeric(14,2) not null,
  installments    smallint not null check (installments between 1 and 120),
  first_due_date  date not null,
  category        text not null default 'Outros',
  card_id         uuid references public.cards(id) on delete set null,
  account_id      uuid references public.accounts(id) on delete set null,
  purchased_on    date not null default current_date,
  created_at      timestamptz not null default now(),
  constraint installment_needs_source check (card_id is not null or account_id is not null)
);

create index if not exists installments_user_idx
  on public.installment_purchases (user_id);

-- ============================================================ RLS
-- Mesma forma em todas: o dono faz tudo, o profissional vinculado só lê.
-- O administrador não aparece aqui — por decisão do PRD ele não vê detalhe
-- financeiro de ninguém.

alter table public.accounts              enable row level security;
alter table public.cards                 enable row level security;
alter table public.card_invoices         enable row level security;
alter table public.debts                 enable row level security;
alter table public.recurrences           enable row level security;
alter table public.installment_purchases enable row level security;

create policy accounts_read on public.accounts
  for select using (public.owns_or_advises(user_id));
create policy accounts_write on public.accounts
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy cards_read on public.cards
  for select using (public.owns_or_advises(user_id));
create policy cards_write on public.cards
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy invoices_read on public.card_invoices
  for select using (public.owns_or_advises(user_id));
create policy invoices_write on public.card_invoices
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy debts_read on public.debts
  for select using (public.owns_or_advises(user_id));
create policy debts_write on public.debts
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy recurrences_read on public.recurrences
  for select using (public.owns_or_advises(user_id));
create policy recurrences_write on public.recurrences
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy installments_read on public.installment_purchases
  for select using (public.owns_or_advises(user_id));
create policy installments_write on public.installment_purchases
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
