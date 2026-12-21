-- Efetivar e desfazer: o que a tela de Receitas precisa guardar e a
-- operação que o app não consegue fazer inteira pelo REST.
--
-- O saldo da conta continua derivado (0006_derived_balances.sql): confirmar
-- uma linha já muda o saldo. Nada aqui grava saldo.

alter table public.transactions
  add column if not exists is_refund        boolean not null default false,
  add column if not exists auto_settle      boolean not null default false,
  add column if not exists count_in_stats   boolean not null default true,
  add column if not exists count_in_total   boolean not null default true,
  add column if not exists count_in_budget  boolean not null default true,
  add column if not exists count_in_savings boolean not null default true,
  -- Quando o cliente escolhe contabilizar no mês corrente, a ocorrência do
  -- mês de vencimento sai e nasce esta linha no lugar. Guardar a origem é o
  -- que permite desfazer: dela voltam os dados da ocorrência apagada.
  add column if not exists settled_from     jsonb;

comment on column public.transactions.is_refund is
  'Reembolso: não soma nas estatísticas de receita.';
comment on column public.transactions.auto_settle is
  'Efetiva sozinha quando o vencimento passa, com data de efetivação = vencimento.';
comment on column public.transactions.settled_from is
  'A ocorrência apagada que esta linha substitui, inteira, para o desfazer repô-la.';

-- ───────────────────────────────────────────────────────────── efetivar

-- Efetiva uma movimentação. Três caminhos, um só commit:
--   'vencimento'  → efetiva onde está, data de efetivação = vencimento.
--   'agora'       → efetiva onde está, data de efetivação = hoje.
--   'mover'       → apaga a ocorrência e cria uma efetivada no mês corrente,
--                   guardando a apagada em settled_from.
-- Devolve a linha que ficou valendo.
create or replace function public.settle_transaction(
  p_id    uuid,
  p_modo  text,
  p_hoje  date default current_date
)
returns public.transactions
language plpgsql
security invoker
as $$
declare
  origem public.transactions;
  nova   public.transactions;
  quando date;
begin
  select * into origem from public.transactions
   where id = p_id and user_id = auth.uid()
   for update;

  if not found then
    raise exception 'Movimentação % não encontrada', p_id;
  end if;
  if origem.confirmation_status = 'confirmed' then
    raise exception 'Movimentação % já está efetivada', p_id;
  end if;

  quando := coalesce(origem.due_date, origem.date);

  if p_modo = 'vencimento' then
    update public.transactions
       set confirmation_status = 'confirmed',
           settled_date = quando,
           date = quando,
           updated_at = now()
     where id = p_id
     returning * into nova;
    return nova;

  elsif p_modo = 'agora' then
    update public.transactions
       set confirmation_status = 'confirmed',
           settled_date = p_hoje,
           date = p_hoje,
           updated_at = now()
     where id = p_id
     returning * into nova;
    return nova;

  elsif p_modo = 'mover' then
    -- A ocorrência do mês de vencimento sai; a série (recurrences) fica.
    delete from public.transactions where id = p_id;

    insert into public.transactions (
      user_id, amount, description, type, category, subcategory,
      date, due_date, settled_date, account_id, card_id,
      confirmation_status, source, notes, tags,
      installment_number, installments_total,
      is_refund, count_in_stats, count_in_total,
      count_in_budget, count_in_savings, settled_from
    ) values (
      origem.user_id, origem.amount, origem.description, origem.type,
      origem.category, origem.subcategory,
      p_hoje, origem.due_date, p_hoje, origem.account_id, origem.card_id,
      'confirmed', origem.source, origem.notes, origem.tags,
      origem.installment_number, origem.installments_total,
      origem.is_refund, origem.count_in_stats, origem.count_in_total,
      origem.count_in_budget, origem.count_in_savings,
      to_jsonb(origem)
    )
    returning * into nova;
    return nova;
  end if;

  raise exception 'Modo % desconhecido', p_modo;
end;
$$;

-- ───────────────────────────────────────────────────────────── desfazer

-- Desfaz a efetivação. Quando a linha nasceu de um 'mover', ela some e a
-- ocorrência original volta com o id que tinha — quem olhava para ela, como
-- a série da recorrência, continua achando.
create or replace function public.unsettle_transaction(p_id uuid)
returns public.transactions
language plpgsql
security invoker
as $$
declare
  atual  public.transactions;
  antiga public.transactions;
begin
  select * into atual from public.transactions
   where id = p_id and user_id = auth.uid()
   for update;

  if not found then
    raise exception 'Movimentação % não encontrada', p_id;
  end if;

  if atual.settled_from is not null then
    antiga := jsonb_populate_record(null::public.transactions, atual.settled_from);
    delete from public.transactions where id = p_id;
    insert into public.transactions select (antiga).*
      returning * into atual;
    return atual;
  end if;

  update public.transactions
     set confirmation_status = 'pending',
         settled_date = null,
         date = coalesce(due_date, date),
         updated_at = now()
   where id = p_id
   returning * into atual;
  return atual;
end;
$$;

revoke all on function public.settle_transaction(uuid, text, date) from public;
revoke all on function public.unsettle_transaction(uuid) from public;
grant execute on function public.settle_transaction(uuid, text, date) to authenticated;
grant execute on function public.unsettle_transaction(uuid) to authenticated;
