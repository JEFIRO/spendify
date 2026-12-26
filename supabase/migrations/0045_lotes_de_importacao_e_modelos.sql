-- Importação de planilha em lote, e os modelos de CSV do cliente.
--
-- Antes eram três gravações soltas (lançamentos, marcas e registro): se a rede
-- caísse no meio, sobrava parte. Agora tudo entra numa transação só, com um id de
-- lote, e o lote inteiro sai do mesmo jeito.
--
-- Aplique antes de publicar o app novo: ele chama as funções daqui.

-- ─────────────────────────────────────────────────────────────── o lote

alter table public.csv_imports
  -- O modelo que leu o arquivo, para o histórico. Do arquivo só fica o nome.
  add column if not exists model_name    text check (length(model_name) <= 120),
  add column if not exists skipped_count integer not null default 0,
  add column if not exists undone_at     timestamptz;

-- `set null` e não `cascade`: apagar o registro não pode levar dinheiro junto.
-- Quem desfaz é `desfazer_importacao`.
alter table public.transactions
  add column if not exists import_id uuid
    references public.csv_imports(id) on delete set null;
create index if not exists transactions_import_idx
  on public.transactions (import_id) where import_id is not null;

alter table public.sms_imported_hashes
  add column if not exists import_id uuid
    references public.csv_imports(id) on delete set null;
create index if not exists sms_imported_hashes_import_idx
  on public.sms_imported_hashes (import_id) where import_id is not null;

-- Uma importação continua sendo um fato passado. A única coisa que muda nela é
-- ter sido desfeita.
revoke update on public.csv_imports from anon, authenticated;
grant update (undone_at) on public.csv_imports to authenticated;
drop policy if exists csv_imports_undo_own on public.csv_imports;
create policy csv_imports_undo_own on public.csv_imports
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Nem se apaga: o lançamento efetivado noutro mês guarda o id do lote, e sem o
-- registro voltar atrás seria recusado. Excluir a conta continua levando tudo.
drop policy if exists csv_imports_delete_own on public.csv_imports;
revoke delete on public.csv_imports from anon, authenticated;

-- Efetivar noutro mês (0022) apaga a ocorrência e cria outra no lugar. Sem isto
-- a nova sairia do lote, e desfazer a importação a deixaria para trás.
create or replace function public.manter_no_lote()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.import_id := (new.settled_from ->> 'import_id')::uuid;
  return new;
end;
$$;
revoke all on function public.manter_no_lote() from public, anon, authenticated;
drop trigger if exists transactions_manter_no_lote on public.transactions;
create trigger transactions_manter_no_lote
  before insert on public.transactions
  for each row
  when (new.import_id is null and new.settled_from is not null)
  execute function public.manter_no_lote();

-- ───────────────────────────────────────────────────────────── importar

-- Cada linha traz os campos de `transactions` e mais:
--   marca         a identidade dela; quem já tem essa marca não entra de novo
--   marca_antiga  a identidade no formato de antes desta migração
--   forcar        a pessoa viu que já existe e quis mesmo assim
--
-- `p_id` nasce no aparelho. Repetir a chamada com o mesmo id devolve o resultado
-- da primeira, então tentar de novo depois de uma queda não duplica.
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
      select 1 from public.cards c where c.id = x.id and c.user_id = eu)) then
    raise exception 'Conta ou cartão não encontrado.' using errcode = '42501';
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

-- ───────────────────────────────────────────────────────────── desfazer

-- Tira o lote inteiro, inclusive o que já foi confirmado ou editado, e as marcas
-- dele: a mesma planilha pode ser importada de novo. Se uma linha estiver num mês
-- fechado, a trava da 0013 recusa e nada sai.
create or replace function public.desfazer_importacao(p_id uuid)
returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
  eu     uuid := (select auth.uid());
  sairam integer;
begin
  perform 1 from public.csv_imports
  where id = p_id and user_id = eu for update;
  if not found then
    raise exception 'Importação não encontrada.' using errcode = 'P0002';
  end if;

  delete from public.transactions where import_id = p_id and user_id = eu;
  get diagnostics sairam = row_count;
  delete from public.sms_imported_hashes where import_id = p_id and user_id = eu;
  update public.csv_imports set undone_at = coalesce(undone_at, now())
  where id = p_id and user_id = eu;
  return sairam;
end;
$$;

-- ──────────────────────────────────────────────── muitas de uma vez

-- Confirmar ou recategorizar centenas de linhas pelo endereço do pedido estoura o
-- tamanho dele, e em pedaços deixaria metade feita. `p_campos` nulo exclui.
create or replace function public.mudar_lancamentos(p_ids uuid[], p_campos jsonb)
returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
  eu    uuid := (select auth.uid());
  foram integer;
begin
  if p_campos is null then
    delete from public.transactions where id = any(p_ids) and user_id = eu;
  elsif p_campos - array['confirmation_status','category','subcategory',
                         'settled_date'] <> '{}'::jsonb then
    raise exception 'Campo que não se muda em lote.' using errcode = '22023';
  else
    update public.transactions t set
      confirmation_status = case when p_campos ? 'confirmation_status'
        then p_campos ->> 'confirmation_status' else t.confirmation_status end,
      category = case when p_campos ? 'category'
        then p_campos ->> 'category' else t.category end,
      subcategory = case when p_campos ? 'subcategory'
        then p_campos ->> 'subcategory' else t.subcategory end,
      settled_date = case when p_campos ? 'settled_date'
        then (p_campos ->> 'settled_date')::date else t.settled_date end,
      updated_at = now()
    where t.id = any(p_ids) and t.user_id = eu;
  end if;
  get diagnostics foram = row_count;
  return foram;
end;
$$;

revoke all on function public.importar_planilha(uuid, text, text, jsonb, integer) from public, anon;
revoke all on function public.desfazer_importacao(uuid) from public, anon;
revoke all on function public.mudar_lancamentos(uuid[], jsonb) from public, anon;
grant execute on function public.importar_planilha(uuid, text, text, jsonb, integer) to authenticated;
grant execute on function public.desfazer_importacao(uuid) to authenticated;
grant execute on function public.mudar_lancamentos(uuid[], jsonb) to authenticated;

-- ─────────────────────────────────────────────────────── modelos de CSV

-- Só o formato da planilha: que coluna é o quê, separador, datas. Nada do que
-- havia dentro dela.
create table if not exists public.csv_models (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null default auth.uid()
                    references auth.users(id) on delete cascade,
  name            text not null check (length(trim(name)) between 1 and 60),
  -- sha256 do cabeçalho com o separador: reconhece o arquivo sem guardar o texto.
  signature       text not null check (signature ~ '^[0-9a-f]{64}$'),
  config          jsonb not null check (
                    jsonb_typeof(config) = 'object'
                    and octet_length(config::text) <= 20000),
  -- Um app antigo ignora o que não sabe ler.
  schema_version  smallint not null default 1 check (schema_version > 0),
  account_id      uuid references public.accounts(id) on delete set null,
  card_id         uuid references public.cards(id) on delete set null,
  account_default boolean not null default false,
  use_count       integer not null default 0 check (use_count >= 0),
  last_used_at    timestamptz,
  created_at      timestamptz not null default now(),
  -- Vem do aparelho: na sincronização, a mudança mais nova vence.
  updated_at      timestamptz not null default now(),
  -- Excluir marca em vez de apagar, para sumir também nos outros aparelhos.
  deleted_at      timestamptz,
  check (account_id is null or card_id is null)
);

create unique index if not exists csv_models_nome_unico
  on public.csv_models (user_id, lower(trim(name))) where deleted_at is null;

alter table public.csv_models enable row level security;
drop policy if exists csv_models_own on public.csv_models;
create policy csv_models_own on public.csv_models
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on public.csv_models from anon;
grant select, insert, update, delete on public.csv_models to authenticated;

-- ─────────────────────────────────────────── auditoria e exportação

-- Qual modelo pronto leu o arquivo, ou se foi um da pessoa. Nunca o nome dela.
insert into diagnostico.campos (campo, formato) values ('modelo', 'nome')
on conflict (campo) do nothing;

-- A exportação dos dados da pessoa passa a trazer o histórico e os modelos.
create or replace function public.export_my_data()
returns jsonb
language sql stable security invoker set search_path = public
as $$
  select jsonb_build_object(
    'gerado_em',     now(),
    'movimentacoes', coalesce((select jsonb_agg(to_jsonb(t)) from public.transactions t where t.user_id = auth.uid()), '[]'::jsonb),
    'contas',        coalesce((select jsonb_agg(to_jsonb(a)) from public.accounts a where a.user_id = auth.uid()), '[]'::jsonb),
    'cartoes',       coalesce((select jsonb_agg(to_jsonb(c)) from public.cards c where c.user_id = auth.uid()), '[]'::jsonb),
    'dividas',       coalesce((select jsonb_agg(to_jsonb(d)) from public.debts d where d.user_id = auth.uid()), '[]'::jsonb),
    'recorrencias',  coalesce((select jsonb_agg(to_jsonb(r)) from public.recurrences r where r.user_id = auth.uid()), '[]'::jsonb),
    'fechamentos',   coalesce((select jsonb_agg(to_jsonb(m)) from public.month_closures m where m.user_id = auth.uid()), '[]'::jsonb),
    'consentimentos',coalesce((select jsonb_agg(to_jsonb(k)) from public.consents k where k.user_id = auth.uid()), '[]'::jsonb),
    'importacoes',   coalesce((select jsonb_agg(to_jsonb(i)) from public.csv_imports i where i.user_id = auth.uid()), '[]'::jsonb),
    'modelos_de_planilha', coalesce((select jsonb_agg(to_jsonb(c)) from public.csv_models c where c.user_id = auth.uid() and c.deleted_at is null), '[]'::jsonb),
    'diagnostico',   public.resumo_dos_meus_diagnosticos(),
    'problemas_relatados', coalesce((select jsonb_agg(to_jsonb(b)) from public.bug_reports b where b.user_pseudo_id = public.meu_pseudonimo()), '[]'::jsonb)
  );
$$;
