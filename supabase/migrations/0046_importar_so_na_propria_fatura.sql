-- A importação de planilha (0045) conferia o dono da conta e do cartão, mas não o
-- da fatura: quem soubesse o id da fatura de outra pessoa punha compras nela, e o
-- profissional que acompanha as duas via o total errado.
--
-- É a função da 0045 com essa conferência a mais; o resto não muda. As permissões
-- dela continuam as mesmas, porque `create or replace` as mantém.

create or replace function public.importar_planilha(
  p_id uuid, p_arquivo text, p_modelo text, p_linhas jsonb, p_fora integer default 0
) returns jsonb
language plpgsql security invoker set search_path = ''
as $$
declare
  eu        uuid := (select auth.uid());
  lote      public.csv_imports;
  novas     jsonb;
  entraram  integer;
  repetidas integer;
begin
  if eu is null then
    raise exception 'Entre na sua conta para importar.' using errcode = '42501';
  end if;
  -- O servidor corta em 8 s o pedido de quem está logado, e 20 mil linhas chegam
  -- perto disso. O app recusa antes, com o mesmo limite.
  if p_id is null or jsonb_typeof(p_linhas) is distinct from 'array'
     or jsonb_array_length(p_linhas) not between 1 and 10000 then
    raise exception 'Importação inválida.' using errcode = '22023';
  end if;

  -- Duas importações da mesma pessoa ao mesmo tempo esperam uma pela outra: sem
  -- isto, as duas olhariam as marcas antes de qualquer uma gravar.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('importar_planilha:' || eu, 0));

  select * into lote from public.csv_imports where id = p_id and user_id = eu;
  if found then
    return jsonb_build_object('importadas', lote.row_count,
                              'repetidas', lote.skipped_count);
  end if;

  -- A chave estrangeira só confere que existe, não que é da pessoa.
  if exists (
    select 1 from (select distinct (l ->> 'account_id')::uuid as id
                   from jsonb_array_elements(p_linhas) l) x
    where x.id is not null and not exists (
      select 1 from public.accounts a where a.id = x.id and a.user_id = eu))
  or exists (
    select 1 from (select distinct (l ->> 'card_id')::uuid as id
                   from jsonb_array_elements(p_linhas) l) x
    where x.id is not null and not exists (
      select 1 from public.cards c where c.id = x.id and c.user_id = eu))
  or exists (
    select 1 from (select distinct (l ->> 'card_invoice_id')::uuid as id
                   from jsonb_array_elements(p_linhas) l) x
    where x.id is not null and not exists (
      select 1 from public.card_invoices i where i.id = x.id and i.user_id = eu)) then
    raise exception 'Conta, cartão ou fatura não encontrado.' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(l), '[]'::jsonb), count(*) into novas, entraram
  from jsonb_array_elements(p_linhas) l
  where (l ->> 'forcar')::boolean is true or not exists (
    select 1 from public.sms_imported_hashes h
    where h.user_id = eu
      and h.sms_hash in (l ->> 'marca', l ->> 'marca_antiga'));
  repetidas := jsonb_array_length(p_linhas) - entraram + greatest(p_fora, 0);

  -- Nada novo não é uma importação: não gasta o limite do mês nem suja o
  -- histórico.
  if entraram > 0 then
    insert into public.csv_imports
      (id, user_id, file_name, model_name, row_count, skipped_count)
    values (p_id, eu, left(p_arquivo, 255), left(p_modelo, 120), entraram,
            repetidas);

    insert into public.transactions (
      id, user_id, amount, description, type, category, subcategory, date,
      due_date, settled_date, account_id, card_id, card_invoice_id,
      payment_method, confirmation_status, transfer_group_id, flow, notes, tags,
      source, import_id)
    select coalesce(l.id, gen_random_uuid()), eu, l.amount,
      coalesce(l.description, ''), l.type, coalesce(l.category, 'Outros'),
      l.subcategory, l.date, l.due_date, l.settled_date, l.account_id,
      l.card_id, l.card_invoice_id, l.payment_method,
      -- Na dúvida, espera a pessoa conferir.
      coalesce(l.confirmation_status, 'pending'),
      l.transfer_group_id, l.flow, l.notes, coalesce(l.tags, '{}'), 'csv', p_id
    from jsonb_to_recordset(novas) as l(
      id uuid, amount numeric(14,2), description text, type text, category text,
      subcategory text, date date, due_date date, settled_date date,
      account_id uuid, card_id uuid, card_invoice_id uuid, payment_method text,
      confirmation_status text, transfer_group_id uuid, flow text, notes text,
      tags text[]);

    insert into public.sms_imported_hashes (user_id, sms_hash, import_id)
    select distinct eu, l ->> 'marca', p_id
    from jsonb_array_elements(novas) l where l ->> 'marca' is not null
    on conflict (user_id, sms_hash) do nothing;
  end if;

  return jsonb_build_object('importadas', entraram, 'repetidas', repetidas);
end;
$$;
