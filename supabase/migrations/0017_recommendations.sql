-- Recomendações do profissional, e a decisão do cliente.
--
-- Quatro estados (critério 12), derivados do que uma recomendação pode ser na
-- vida real:
--
--   pending   proposta, esperando o cliente decidir
--   accepted  o cliente topou; vira compromisso dele
--   declined  o cliente não quis — e isso é resposta legítima, não falha
--   done      feito
--
-- O ponto da tabela não é guardar conselho: é guardar **quem decidiu**. Por
-- isso a decisão é do cliente e só dele. Se o profissional pudesse marcar
-- "aceita", a tabela viraria a lista de desejos de quem atende, e o histórico
-- deixaria de dizer o que o cliente de fato escolheu.

create table if not exists public.recommendations (
  id uuid primary key default gen_random_uuid(),
  professional_id uuid not null references auth.users(id) on delete cascade,
  client_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text,
  -- Mês a que se refere, quando se refere a um.
  reference_month date,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'done')),
  -- O que o cliente respondeu ao decidir.
  client_note text,
  decided_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists recommendations_client_idx
  on public.recommendations (client_id, created_at desc);

alter table public.recommendations enable row level security;

-- Os dois lados veem: é uma conversa, não uma nota privada.
drop policy if exists recommendations_select on public.recommendations;
create policy recommendations_select on public.recommendations
  for select using (
    auth.uid() = client_id or auth.uid() = professional_id
  );

-- Só o profissional propõe, e só para cliente que é seu.
drop policy if exists recommendations_insert on public.recommendations;
create policy recommendations_insert on public.recommendations
  for insert with check (
    auth.uid() = professional_id and public.is_my_client(client_id)
  );

drop policy if exists recommendations_update on public.recommendations;
create policy recommendations_update on public.recommendations
  for update using (
    auth.uid() = client_id or auth.uid() = professional_id
  );

-- Só o profissional retira o que propôs, e só enquanto ninguém decidiu.
drop policy if exists recommendations_delete on public.recommendations;
create policy recommendations_delete on public.recommendations
  for delete using (
    auth.uid() = professional_id and status = 'pending'
  );

-- ── quem pode decidir o quê ─────────────────────────────────────────────────

create or replace function public.check_recommendation_transition()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  cliente boolean;
  prof boolean;
begin
  cliente := (auth.uid() = old.client_id);
  prof    := (auth.uid() = old.professional_id);

  -- Texto da recomendação: só quem a escreveu, e só antes de ser decidida.
  if (new.title is distinct from old.title
      or new.body is distinct from old.body) then
    if not prof then
      raise exception 'Só quem recomendou pode mudar o texto.'
        using errcode = 'insufficient_privilege';
    end if;
    if old.status <> 'pending' then
      raise exception 'Esta recomendação já foi decidida; não dá para reescrevê-la.'
        using errcode = 'check_violation';
    end if;
  end if;

  if new.status = old.status then
    new.updated_at := now();
    return new;
  end if;

  -- A decisão é do cliente, e de mais ninguém.
  if old.status = 'pending' and new.status in ('accepted', 'declined') then
    if not cliente then
      raise exception 'Quem decide é o cliente.'
        using errcode = 'insufficient_privilege';
    end if;
    new.decided_at := now();

  -- Concluir: pode ser qualquer um dos dois, porque quem percebe que acabou
  -- tanto pode ser quem fez quanto quem acompanha.
  elsif old.status = 'accepted' and new.status = 'done' then
    if not (cliente or prof) then
      raise exception 'Fora do seu alcance.'
        using errcode = 'insufficient_privilege';
    end if;
    new.completed_at := now();

  -- Mudar de ideia depois de recusar: é do cliente.
  elsif old.status = 'declined' and new.status = 'accepted' then
    if not cliente then
      raise exception 'Quem decide é o cliente.'
        using errcode = 'insufficient_privilege';
    end if;
    new.decided_at := now();

  else
    raise exception 'Passo inválido na recomendação: % → %.',
      old.status, new.status
      using errcode = 'check_violation';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists recommendations_check_transition on public.recommendations;
create trigger recommendations_check_transition
  before update on public.recommendations
  for each row execute function public.check_recommendation_transition();

create or replace function public.recommendation_starts_pending()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.status is distinct from 'pending' then
    raise exception 'Uma recomendação começa esperando a decisão do cliente.'
      using errcode = 'check_violation';
  end if;
  new.decided_at := null;
  new.completed_at := null;
  return new;
end;
$$;

drop trigger if exists recommendations_starts_pending on public.recommendations;
create trigger recommendations_starts_pending
  before insert on public.recommendations
  for each row execute function public.recommendation_starts_pending();
