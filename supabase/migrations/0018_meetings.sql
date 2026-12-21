-- Reuniões entre profissional e cliente.
--
-- Data, horário, observações e link externo — a chamada acontece fora daqui
-- (Meet, Zoom, telefone); o app só guarda o combinado.
--
-- Quem marca é o profissional, que é quem tem agenda. O cliente vê e pode
-- escrever a observação dele — o que quer tratar na conversa. Deixar os dois
-- remarcarem faria duas agendas discordando sobre o mesmo horário.

create table if not exists public.meetings (
  id uuid primary key default gen_random_uuid(),
  professional_id uuid not null references auth.users(id) on delete cascade,
  client_id uuid not null references auth.users(id) on delete cascade,
  scheduled_at timestamptz not null,
  notes text,
  client_notes text,
  external_link text,
  status text not null default 'scheduled'
    check (status in ('scheduled', 'done', 'canceled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists meetings_client_idx
  on public.meetings (client_id, scheduled_at desc);
create index if not exists meetings_professional_idx
  on public.meetings (professional_id, scheduled_at desc);

alter table public.meetings enable row level security;

drop policy if exists meetings_select on public.meetings;
create policy meetings_select on public.meetings
  for select using (
    auth.uid() = client_id or auth.uid() = professional_id
  );

drop policy if exists meetings_insert on public.meetings;
create policy meetings_insert on public.meetings
  for insert with check (
    auth.uid() = professional_id and public.is_my_client(client_id)
  );

drop policy if exists meetings_update on public.meetings;
create policy meetings_update on public.meetings
  for update using (
    auth.uid() = professional_id or auth.uid() = client_id
  );

drop policy if exists meetings_delete on public.meetings;
create policy meetings_delete on public.meetings
  for delete using (auth.uid() = professional_id);

-- O cliente só escreve a observação dele.
--
-- A política de update precisa deixar o cliente escrever, senão ele não tem
-- onde dizer o que quer tratar. Mas deixá-la solta permitiria que ele mudasse
-- a data da reunião na agenda do profissional.
create or replace function public.guard_meeting_update()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() = old.professional_id then
    new.updated_at := now();
    return new;
  end if;

  if auth.uid() = old.client_id then
    if new.scheduled_at is distinct from old.scheduled_at
       or new.notes is distinct from old.notes
       or new.external_link is distinct from old.external_link
       or new.status is distinct from old.status then
      raise exception 'Quem marca a reunião é o profissional.'
        using errcode = 'insufficient_privilege';
    end if;
    new.updated_at := now();
    return new;
  end if;

  raise exception 'Fora do seu alcance.'
    using errcode = 'insufficient_privilege';
end;
$$;

drop trigger if exists meetings_guard_update on public.meetings;
create trigger meetings_guard_update
  before update on public.meetings
  for each row execute function public.guard_meeting_update();

-- ── a próxima reunião entra no painel ───────────────────────────────────────

create or replace view public.client_overview
with (security_invoker = true) as
select
  u.id                                  as client_id,
  u.name                                as client_name,
  u.email                               as client_email,
  coalesce(b.balance, 0)                as balance,
  coalesce(c.status, 'open')            as closure_status,
  c.submitted_at,
  c.review_note,
  coalesce(m.income, 0)                 as month_income,
  coalesce(m.expense, 0)                as month_expense,
  coalesce(m.margin, 0)                 as month_margin,
  coalesce(d.total_debt, 0)             as total_debt,
  coalesce(i.open_invoices, 0)          as open_invoices,
  coalesce(p.pending_count, 0)          as pending_count,
  r.next_meeting_at,
  coalesce(rec.pending_recommendations, 0) as pending_recommendations
from public.users u
left join public.user_balances b
  on b.user_id = u.id
left join public.month_closures c
  on c.user_id = u.id
 and c.month = date_trunc('month', current_date)::date
left join public.monthly_summary m
  on m.user_id = u.id
 and m.month = date_trunc('month', current_date)::date
left join lateral (
  select sum(remaining_amount) as total_debt
  from public.debts
  where user_id = u.id and status = 'active'
) d on true
left join lateral (
  select sum(total) as open_invoices
  from public.card_invoice_totals
  where user_id = u.id and status <> 'paid'
) i on true
left join lateral (
  select count(*) as pending_count
  from public.transactions
  where user_id = u.id and confirmation_status = 'pending'
) p on true
left join lateral (
  select min(scheduled_at) as next_meeting_at
  from public.meetings
  where client_id = u.id
    and status = 'scheduled'
    and scheduled_at >= now()
) r on true
left join lateral (
  select count(*) as pending_recommendations
  from public.recommendations
  where client_id = u.id and status = 'pending'
) rec on true;

comment on view public.client_overview is
  'Resumo do mês corrente por cliente, para o painel profissional. security_invoker: a RLS de cada tabela continua valendo.';
