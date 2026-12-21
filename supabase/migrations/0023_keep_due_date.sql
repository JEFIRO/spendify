-- Efetivar não pode apagar o vencimento.
--
-- Linhas antigas (anteriores à 0021) não têm due_date. Ao efetivar, `date`
-- passava a ser a data de efetivação e o vencimento original sumia: desfazer
-- devolvia a linha para o dia errado, e uma atrasada voltava como pendente.
-- Agora o vencimento é registrado antes de `date` mudar.
--
-- Só a função muda; a 0022 continua valendo para o resto.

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

  -- O vencimento de quem nunca teve um é a data em que a linha estava.
  quando := coalesce(origem.due_date, origem.date);

  if p_modo = 'vencimento' then
    update public.transactions
       set confirmation_status = 'confirmed',
           due_date = quando,
           settled_date = quando,
           date = quando,
           updated_at = now()
     where id = p_id
     returning * into nova;
    return nova;

  elsif p_modo = 'agora' then
    update public.transactions
       set confirmation_status = 'confirmed',
           due_date = quando,
           settled_date = p_hoje,
           date = p_hoje,
           updated_at = now()
     where id = p_id
     returning * into nova;
    return nova;

  elsif p_modo = 'mover' then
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
      p_hoje, quando, p_hoje, origem.account_id, origem.card_id,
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
