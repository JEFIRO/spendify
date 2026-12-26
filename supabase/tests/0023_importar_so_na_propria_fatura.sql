-- A planilha só entra na fatura de quem importa (0046).
--
-- Roda sob `set local role authenticated`: a service role ignora a RLS e isto
-- passaria sem provar nada. Desfaz tudo no fim. Leia a coluna do resultado.
begin;

insert into auth.users(id, email, aud, role) values
 ('00000000-0000-0000-0000-0000000f1001','ana@exemplo.com','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000f1002','beto@exemplo.com','authenticated','authenticated');
insert into public.cards(id, user_id, name, closing_day, due_day) values
 ('00000000-0000-0000-0000-0000000fa001','00000000-0000-0000-0000-0000000f1001','Cartão A',20,28),
 ('00000000-0000-0000-0000-0000000fb001','00000000-0000-0000-0000-0000000f1002','Cartão B',20,28);
insert into public.card_invoices(id, user_id, card_id, reference_month, closing_date, due_date) values
 ('00000000-0000-0000-0000-0000000fa002','00000000-0000-0000-0000-0000000f1001',
  '00000000-0000-0000-0000-0000000fa001','2026-11-01','2026-11-20','2026-11-28'),
 ('00000000-0000-0000-0000-0000000fb002','00000000-0000-0000-0000-0000000f1002',
  '00000000-0000-0000-0000-0000000fb001','2026-11-01','2026-11-20','2026-11-28');

create temp table r(n serial, etapa text, ok boolean, obtido text);
grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;

-- Uma compra no cartão da Ana, na fatura que vier.
create function pg_temp.compra(p_marca text, p_fatura uuid) returns jsonb language sql as $$
  select jsonb_build_object('amount', 10, 'description', 'Compra', 'type', 'expense',
    'date', '2026-11-05', 'card_id', '00000000-0000-0000-0000-0000000fa001',
    'card_invoice_id', p_fatura, 'marca', p_marca) $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000f1001","role":"authenticated"}';

-- Uma linha boa junto: a recusa vale para a planilha inteira.
do $$ begin
  perform public.importar_planilha('00000000-0000-0000-0000-00000000f001', 'fatura.csv', null,
    jsonb_build_array(pg_temp.compra('a', '00000000-0000-0000-0000-0000000fa002'),
                      pg_temp.compra('b', '00000000-0000-0000-0000-0000000fb002')));
  insert into r(etapa,ok,obtido) values ('1. não importa para a fatura de outra pessoa', false, 'importou');
exception when others then
  insert into r(etapa,ok,obtido) values ('1. não importa para a fatura de outra pessoa', sqlstate = '42501', sqlerrm);
end $$;
insert into r(etapa,ok,obtido) select '2. e nada da planilha fica',
  (select count(*) from public.transactions) = 0
  and (select count(*) from public.csv_imports) = 0
  and (select count(*) from public.sms_imported_hashes) = 0,
  (select count(*) from public.transactions)::text;

do $$ declare j jsonb; begin
  j := public.importar_planilha('00000000-0000-0000-0000-00000000f002', 'fatura.csv', null,
    jsonb_build_array(pg_temp.compra('c', '00000000-0000-0000-0000-0000000fa002'),
                      pg_temp.compra('d', null)));
  insert into r(etapa,ok,obtido) values ('3. na própria fatura e sem fatura, entra', j->>'importadas' = '2', j::text);
exception when others then
  insert into r(etapa,ok,obtido) values ('3. na própria fatura e sem fatura, entra', false, sqlerrm);
end $$;
insert into r(etapa,ok,obtido) select '4. e fica ligada à fatura certa', count(*) = 1, count(*)::text
from public.transactions where card_invoice_id = '00000000-0000-0000-0000-0000000fa002'
  and import_id = '00000000-0000-0000-0000-00000000f002';

reset role;
insert into r(etapa,ok,obtido) select '5. só quem entrou na conta chama a função',
  not has_function_privilege('anon', oid, 'execute')
  and has_function_privilege('authenticated', oid, 'execute'), null
  from pg_proc where proname = 'importar_planilha';

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, left(obtido, 90) as obtido from r order by n;

rollback;
