-- Fechamento mensal: a máquina de estados, e a tranca de verdade.
--
-- Quatro estados, tirados do fluxo que o PRD descreve (encerrar o mês →
-- revisar → pedir complementação → aprovar):
--
--   open               o cliente ainda está lançando; edita à vontade
--   submitted          encerrou e mandou revisar; NÃO edita mais
--   changes_requested  o profissional pediu complementação; volta a editar
--   approved           aprovado; fechado para sempre, libera o relatório
--
-- A tranca mora aqui e não no app. Bloquear só na tela é conselho, não
-- regra: qualquer caminho que escreva em transactions — importação de CSV,
-- geração de recorrência, confirmação de pendente, o próprio profissional —
-- furaria a trava sem querer. No banco, nenhum deles fura.

create table if not exists public.month_closures (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  -- Sempre o dia 1º: o mês é a chave, não a data.
  month date not null,
  status text not null default 'open'
    check (status in ('open', 'submitted', 'changes_requested', 'approved')),
  submitted_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  approved_at timestamptz,
  -- O que o profissional pediu, quando pede complementação.
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint month_closures_month_is_first_day check (extract(day from month) = 1),
  constraint month_closures_user_month_unique unique (user_id, month)
);

create index if not exists month_closures_user_idx
  on public.month_closures (user_id, month desc);

alter table public.month_closures enable row level security;

-- O cliente vê e mexe no seu. O profissional vinculado vê e revisa.
drop policy if exists month_closures_select on public.month_closures;
create policy month_closures_select on public.month_closures
  for select using (auth.uid() = user_id or public.is_my_client(user_id));

drop policy if exists month_closures_insert on public.month_closures;
create policy month_closures_insert on public.month_closures
  for insert with check (auth.uid() = user_id);

drop policy if exists month_closures_update on public.month_closures;
create policy month_closures_update on public.month_closures
  for update using (auth.uid() = user_id or public.is_my_client(user_id));

-- Nunca se apaga um fechamento: é histórico. Sem política de delete.

-- ── a tranca ────────────────────────────────────────────────────────────────

create or replace function public.month_is_locked(uid uuid, d date)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.month_closures c
    where c.user_id = uid
      and c.month = date_trunc('month', d)::date
      and c.status in ('submitted', 'approved')
  );
$$;

revoke execute on function public.month_is_locked(uuid, date) from authenticated;

create or replace function public.block_writes_in_closed_month()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  alvo uuid;
begin
  -- Numa troca de data, as duas pontas contam: tirar uma movimentação de um
  -- mês fechado também é editar aquele mês.
  if tg_op in ('INSERT', 'UPDATE') then
    alvo := new.user_id;
    if public.month_is_locked(alvo, new.date) then
      raise exception
        'O mês de % está fechado para edição.', to_char(new.date, 'MM/YYYY')
        using errcode = 'check_violation';
    end if;
  end if;

  if tg_op in ('UPDATE', 'DELETE') then
    alvo := old.user_id;
    if public.month_is_locked(alvo, old.date) then
      raise exception
        'O mês de % está fechado para edição.', to_char(old.date, 'MM/YYYY')
        using errcode = 'check_violation';
    end if;
  end if;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists transactions_respect_closed_month on public.transactions;
create trigger transactions_respect_closed_month
  before insert or update or delete on public.transactions
  for each row execute function public.block_writes_in_closed_month();
