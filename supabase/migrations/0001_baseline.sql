-- 0001_baseline.sql
-- Schema que o código atual do Spendify espera (derivado das 12 tabelas usadas em lib/).
-- Este é o ponto de partida. O modelo financeiro do PRD (contas, cartões, faturas,
-- parcelas, recorrências, dívidas, fechamento) entra em migrations posteriores.

create extension if not exists "pgcrypto";

-- ============================================================ perfil / usuário

create table if not exists public.users (
  id         uuid primary key references auth.users(id) on delete cascade,
  email      text not null default '',
  name       text not null default '',
  balance    numeric(14,2) not null default 0,
  url        text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.user_profiles (
  user_id             uuid primary key references auth.users(id) on delete cascade,
  currency            text not null default 'BRL',
  currency_symbol     text not null default 'R$',
  occupation          text not null default '',
  monthly_budget      numeric(14,2) not null default 0,
  selected_categories text[] not null default '{}',
  onboarding_complete boolean not null default false,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

-- ============================================================ movimentações

create table if not exists public.transactions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  amount      numeric(14,2) not null,
  description text not null default '',
  type        text not null check (type in ('income','expense')),
  category    text not null default 'Others',
  date        date not null,
  source      text,            -- manual | sms | split | settlement | audio | csv
  split_id    uuid,
  created_at  timestamptz not null default now()
);

create index if not exists transactions_user_date_idx
  on public.transactions (user_id, date desc);

-- ============================================================ metas

create table if not exists public.spending_goals (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  category     text not null,
  limit_amount numeric(14,2) not null,
  period       text not null check (period in ('weekly','monthly')),
  created_at   timestamptz not null default now()
);

create table if not exists public.savings_goals (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users(id) on delete cascade,
  name          text not null,
  target_amount numeric(14,2) not null,
  saved_amount  numeric(14,2) not null default 0,
  emoji         text not null default '🎯',
  target_date   date,
  created_at    timestamptz not null default now()
);

-- ============================================================ grupos / rateio

create table if not exists public.groups (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  emoji       text not null default '🧳',
  invite_code text not null unique,
  created_by  uuid not null references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now()
);

create table if not exists public.group_members (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.groups(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  display_name text not null default '',
  joined_at    timestamptz not null default now(),
  unique (group_id, user_id)
);

create table if not exists public.splits (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.groups(id) on delete cascade,
  title        text not null,
  total_amount numeric(14,2) not null,
  paid_by      uuid not null references auth.users(id) on delete cascade,
  category     text not null default 'Others',
  date         date not null,
  notes        text,
  created_by   uuid not null references auth.users(id) on delete cascade,
  created_at   timestamptz not null default now()
);

create table if not exists public.split_shares (
  id          uuid primary key default gen_random_uuid(),
  split_id    uuid not null references public.splits(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  amount_owed numeric(14,2) not null,
  is_settled  boolean not null default false,
  settled_at  timestamptz,
  created_at  timestamptz not null default now()
);

create table if not exists public.settlements (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references public.groups(id) on delete cascade,
  from_user  uuid not null references auth.users(id) on delete cascade,
  to_user    uuid not null references auth.users(id) on delete cascade,
  amount     numeric(14,2) not null,
  note       text,
  created_at timestamptz not null default now()
);

-- ============================================================ importação / suporte

create table if not exists public.sms_imported_hashes (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  sms_hash   text,
  tx_key     text,
  created_at timestamptz not null default now(),
  unique (user_id, sms_hash)
);

create table if not exists public.support_messages (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid references auth.users(id) on delete set null,
  email      text,
  category   text,
  subject    text,
  message    text not null,
  created_at timestamptz not null default now()
);

-- ============================================================ RLS

-- Função SECURITY DEFINER: sem ela, uma policy de group_members que consulta
-- group_members causa recursão infinita no Postgres.
create or replace function public.is_group_member(gid uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.group_members
    where group_id = gid and user_id = auth.uid()
  );
$$;

alter table public.users               enable row level security;
alter table public.user_profiles       enable row level security;
alter table public.transactions        enable row level security;
alter table public.spending_goals      enable row level security;
alter table public.savings_goals       enable row level security;
alter table public.groups              enable row level security;
alter table public.group_members       enable row level security;
alter table public.splits              enable row level security;
alter table public.split_shares        enable row level security;
alter table public.settlements         enable row level security;
alter table public.sms_imported_hashes enable row level security;
alter table public.support_messages    enable row level security;

-- dados próprios
drop policy if exists users_own on public.users;
create policy users_own on public.users
  for all using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists user_profiles_own on public.user_profiles;
create policy user_profiles_own on public.user_profiles
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists transactions_own on public.transactions;
create policy transactions_own on public.transactions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists spending_goals_own on public.spending_goals;
create policy spending_goals_own on public.spending_goals
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists savings_goals_own on public.savings_goals;
create policy savings_goals_own on public.savings_goals
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists sms_hashes_own on public.sms_imported_hashes;
create policy sms_hashes_own on public.sms_imported_hashes
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists support_insert_own on public.support_messages;
create policy support_insert_own on public.support_messages
  for insert with check (user_id = auth.uid() or user_id is null);

drop policy if exists support_select_own on public.support_messages;
create policy support_select_own on public.support_messages
  for select using (user_id = auth.uid());

-- grupos: leitura por código de convite exige SELECT aberto em groups.
-- Aceitável no piloto (o convite é o segredo); revisar antes do lançamento público.
drop policy if exists groups_select on public.groups;
create policy groups_select on public.groups for select using (true);

drop policy if exists groups_insert on public.groups;
create policy groups_insert on public.groups
  for insert with check (created_by = auth.uid());

drop policy if exists groups_modify on public.groups;
create policy groups_modify on public.groups
  for update using (created_by = auth.uid());

drop policy if exists groups_delete on public.groups;
create policy groups_delete on public.groups
  for delete using (created_by = auth.uid());

drop policy if exists members_select on public.group_members;
create policy members_select on public.group_members
  for select using (user_id = auth.uid() or public.is_group_member(group_id));

drop policy if exists members_insert on public.group_members;
create policy members_insert on public.group_members
  for insert with check (user_id = auth.uid());

drop policy if exists members_delete on public.group_members;
create policy members_delete on public.group_members
  for delete using (user_id = auth.uid());

drop policy if exists splits_member on public.splits;
create policy splits_member on public.splits
  for all using (public.is_group_member(group_id))
  with check (public.is_group_member(group_id) and created_by = auth.uid());

drop policy if exists shares_member on public.split_shares;
create policy shares_member on public.split_shares
  for all using (
    exists (select 1 from public.splits s
            where s.id = split_id and public.is_group_member(s.group_id))
  )
  with check (
    exists (select 1 from public.splits s
            where s.id = split_id and public.is_group_member(s.group_id))
  );

drop policy if exists settlements_member on public.settlements;
create policy settlements_member on public.settlements
  for all using (public.is_group_member(group_id))
  with check (public.is_group_member(group_id));
