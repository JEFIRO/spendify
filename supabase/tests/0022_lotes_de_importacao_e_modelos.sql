-- Importar em lote, desfazer, e os modelos de CSV de cada um.
--
-- Roda sob `set local role authenticated`: a service role ignora a RLS e isto
-- passaria sem provar nada. Desfaz tudo no fim. Leia a coluna do resultado.
begin;

insert into auth.users(id, email, aud, role) values
 ('00000000-0000-0000-0000-0000000c1001','ana@exemplo.com','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000c1002','beto@exemplo.com','authenticated','authenticated');
insert into public.accounts(id, user_id, name) values
 ('00000000-0000-0000-0000-0000000ca001','00000000-0000-0000-0000-0000000c1001','Conta A'),
 ('00000000-0000-0000-0000-0000000cb001','00000000-0000-0000-0000-0000000c1002','Conta B');

create temp table r(n serial, etapa text, ok boolean, obtido text);
grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
-- A chamada vai num comando e a conferência no seguinte: no mesmo, a conferência
-- ainda enxergaria o banco de antes.
create temp table saiu(v integer); create temp table ids(id uuid);
grant all on saiu, ids to authenticated;

-- Três linhas: uma despesa, a mesma despesa de novo, e uma transferência.
create function pg_temp.linhas(p_data date, p_conta uuid) returns jsonb language sql as $$
  select jsonb_build_array(
    jsonb_build_object('id', gen_random_uuid(), 'amount', 5, 'description', 'Passagem',
      'type', 'expense', 'category', 'Transporte', 'date', p_data, 'account_id', p_conta,
      'marca', 'm1' || p_data, 'marca_antiga', 'velha' || p_data),
    jsonb_build_object('amount', 5, 'description', 'Passagem', 'type', 'expense',
      'date', p_data, 'account_id', p_conta, 'marca', 'm2' || p_data, 'marca_antiga', 'velha' || p_data),
    jsonb_build_object('amount', 200, 'description', 'Resgate', 'type', 'transfer',
      'transfer_group_id', gen_random_uuid(), 'flow', 'in', 'date', p_data,
      'account_id', p_conta, 'marca', 'm3' || p_data)) $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000c1001","role":"authenticated"}';

insert into r(etapa, ok, obtido)
select '01. o lote entra inteiro, contando as linhas iguais', j = '{"importadas": 3, "repetidas": 2}', j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c001', 'extrato.csv', 'Modelo',
  pg_temp.linhas('2026-11-05', '00000000-0000-0000-0000-0000000ca001'), 2) j;
insert into r(etapa, ok, obtido)
select '02. tudo pendente, com origem e lote', count(*) = 3, count(*)::text from public.transactions
where import_id = '00000000-0000-0000-0000-00000000c001' and source = 'csv' and confirmation_status = 'pending';
insert into r(etapa, ok, obtido)
select '03. repetir com o mesmo id não duplica', j = '{"importadas": 3, "repetidas": 2}'
  and (select count(*) from public.transactions) = 3, j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c001', 'extrato.csv', 'Modelo',
  pg_temp.linhas('2026-11-05', '00000000-0000-0000-0000-0000000ca001'), 2) j;
insert into r(etapa, ok, obtido)
select '04. o mesmo arquivo com outro id não traz nada nem conta como importação',
  j = '{"importadas": 0, "repetidas": 3}' and (select count(*) from public.csv_imports) = 1, j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c002', 'extrato.csv', 'Modelo',
  pg_temp.linhas('2026-11-05', '00000000-0000-0000-0000-0000000ca001')) j;

insert into public.sms_imported_hashes(user_id, sms_hash) values
 ('00000000-0000-0000-0000-0000000c1001', 'velha2026-10-05');
insert into r(etapa, ok, obtido)
select '05. a marca antiga também segura', j = '{"importadas": 1, "repetidas": 2}', j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c003', 'out.csv', null,
  pg_temp.linhas('2026-10-05', '00000000-0000-0000-0000-0000000ca001')) j;
insert into r(etapa, ok, obtido)
select '06. quem reativou a linha consegue o segundo lançamento', j->>'importadas' = '1', j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c004', 'extrato.csv', null,
  jsonb_build_array(pg_temp.linhas('2026-11-05', '00000000-0000-0000-0000-0000000ca001')->0 || '{"forcar": true}')) j;

-- ── falha no meio ───────────────────────────────────────────────────────────
do $$ declare antes int; begin
  select count(*) into antes from public.transactions;
  begin
    perform public.importar_planilha('00000000-0000-0000-0000-00000000c005', 'ruim.csv', null,
      pg_temp.linhas('2026-09-05', '00000000-0000-0000-0000-0000000ca001')
      || '[{"amount": 1, "type": "transfer", "date": "2026-09-06", "marca": "z"}]');
    insert into r(etapa,ok,obtido) values ('07. falha no meio não deixa nada', false, 'passou');
  exception when others then
    insert into r(etapa,ok,obtido) select '07. falha no meio não deixa nada',
      (select count(*) from public.transactions) = antes
      and not exists (select 1 from public.csv_imports where id = '00000000-0000-0000-0000-00000000c005')
      and not exists (select 1 from public.sms_imported_hashes where sms_hash like '%2026-09-05'), sqlerrm;
  end;
end $$;
do $$ begin
  perform public.importar_planilha('00000000-0000-0000-0000-00000000c006', 'x.csv', null,
    pg_temp.linhas('2026-09-05', '00000000-0000-0000-0000-0000000cb001'));
  insert into r(etapa,ok,obtido) values ('08. não importa para a conta de outra pessoa', false, 'importou');
exception when others then
  insert into r(etapa,ok,obtido) values ('08. não importa para a conta de outra pessoa', sqlstate = '42501', sqlerrm);
end $$;

-- ── desfazer ────────────────────────────────────────────────────────────────
-- Uma foi efetivada noutro mês: a linha é outra, o lote é o mesmo.
do $$ begin
  perform public.settle_transaction((select id from public.transactions
    where import_id = '00000000-0000-0000-0000-00000000c001' and type = 'expense' limit 1),
    'mover', '2026-12-02');
end $$;
insert into r(etapa, ok, obtido)
select '09. efetivar noutro mês não tira do lote', count(*) = 3, count(*)::text
from public.transactions where import_id = '00000000-0000-0000-0000-00000000c001';
insert into ids select id from public.transactions;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000c1002","role":"authenticated"}';
do $$ begin
  perform public.desfazer_importacao('00000000-0000-0000-0000-00000000c001');
  insert into r(etapa,ok,obtido) values ('10. ninguém desfaz a importação de outro', false, 'desfez');
exception when others then
  insert into r(etapa,ok,obtido) values ('10. ninguém desfaz a importação de outro', true, sqlerrm);
end $$;
insert into r(etapa, ok, obtido) select '11. nem muda ou exclui em massa o que não é seu',
  public.mudar_lancamentos((select array_agg(id) from ids), null) = 0
  and public.mudar_lancamentos((select array_agg(id) from ids), '{"category":"x"}') = 0, null;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000c1001","role":"authenticated"}';
insert into saiu select public.desfazer_importacao('00000000-0000-0000-0000-00000000c001');
insert into r(etapa, ok, obtido)
select '12. desfazer tira tudo do lote e só dele', v = 3
  and not exists (select 1 from public.transactions where import_id = '00000000-0000-0000-0000-00000000c001')
  and (select count(*) from public.transactions) = 2, v::text from saiu;
insert into r(etapa, ok, obtido)
select '13. o registro fica, marcado como desfeito', undone_at is not null and row_count = 3, undone_at::text
from public.csv_imports where id = '00000000-0000-0000-0000-00000000c001';
insert into r(etapa, ok, obtido)
select '14. desfeita, a planilha entra de novo', j->>'importadas' = '3', j::text
from public.importar_planilha('00000000-0000-0000-0000-00000000c007', 'extrato.csv', null,
  pg_temp.linhas('2026-11-05', '00000000-0000-0000-0000-0000000ca001')) j;

insert into public.month_closures(user_id, month) values ('00000000-0000-0000-0000-0000000c1001','2026-11-01');
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000c1001';
do $$ begin
  perform public.desfazer_importacao('00000000-0000-0000-0000-00000000c007');
  insert into r(etapa,ok,obtido) values ('15. mês enviado segura o lote inteiro', false, 'desfez');
exception when others then
  insert into r(etapa,ok,obtido) select '15. mês enviado segura o lote inteiro',
    (select count(*) from public.transactions where import_id = '00000000-0000-0000-0000-00000000c007') = 3, sqlerrm;
end $$;
do $$ begin
  update public.csv_imports set row_count = 0;
  insert into r(etapa,ok,obtido) values ('16. do registro só muda ter sido desfeito', false, 'mudou');
exception when insufficient_privilege then
  insert into r(etapa,ok,obtido) values ('16. do registro só muda ter sido desfeito', true, sqlerrm);
end $$;

do $$ begin
  delete from public.csv_imports;
  insert into r(etapa,ok,obtido) values ('16a. nem se apaga o registro', false, 'apagou');
exception when insufficient_privilege then
  insert into r(etapa,ok,obtido) values ('16a. nem se apaga o registro', true, sqlerrm);
end $$;
do $$ begin
  perform public.importar_planilha('00000000-0000-0000-0000-00000000c009', 'extrato.csv', null,
    (select jsonb_agg('{}'::jsonb) from generate_series(1, 10001)));
  insert into r(etapa,ok,obtido) values ('16b. mais de 10 mil linhas não', false, 'entrou');
exception when invalid_parameter_value then
  insert into r(etapa,ok,obtido) values ('16b. mais de 10 mil linhas não', true, sqlerrm);
end $$;

-- ── em massa ────────────────────────────────────────────────────────────────
update saiu set v = public.mudar_lancamentos((select array_agg(id) from public.transactions
  where import_id = '00000000-0000-0000-0000-00000000c003'), '{"confirmation_status":"confirmed","category":"Lazer"}');
insert into r(etapa, ok, obtido)
select '17. confirmar e recategorizar várias', v = 1
  and exists (select 1 from public.transactions where import_id = '00000000-0000-0000-0000-00000000c003'
    and confirmation_status = 'confirmed' and category = 'Lazer' and description = 'Resgate'), v::text
from saiu;
do $$ begin
  perform public.mudar_lancamentos((select array_agg(id) from public.transactions), '{"amount": 0}');
  insert into r(etapa,ok,obtido) values ('18. valor não se muda em massa', false, 'mudou');
exception when others then
  insert into r(etapa,ok,obtido) values ('18. valor não se muda em massa', true, sqlerrm);
end $$;

-- ── modelos ─────────────────────────────────────────────────────────────────
insert into public.csv_models(id, name, signature, config) values
 ('00000000-0000-0000-0000-0000000cd001', 'Meu banco', repeat('a', 64), '{}');
insert into r(etapa, ok, obtido) select '19. o modelo nasce de quem o criou',
  user_id = '00000000-0000-0000-0000-0000000c1001', user_id::text from public.csv_models;
do $$ begin
  insert into public.csv_models(name, signature, config) values (' MEU BANCO ', repeat('b', 64), '{}');
  insert into r(etapa,ok,obtido) values ('20. dois modelos com o mesmo nome não', false, 'criou');
exception when unique_violation then
  insert into r(etapa,ok,obtido) values ('20. dois modelos com o mesmo nome não', true, null);
end $$;
update public.csv_models set deleted_at = now();
insert into public.csv_models(name, signature, config) values ('Meu banco', repeat('b', 64), '{}');
insert into r(etapa, ok, obtido) select '21. o nome de um excluído volta a valer', count(*) = 2, count(*)::text from public.csv_models;
insert into r(etapa, ok, obtido) select '22. a exportação traz histórico e modelos',
  jsonb_array_length(j->'importacoes') = 4 and jsonb_array_length(j->'modelos_de_planilha') = 1,
  (j->'importacoes')::text from public.export_my_data() j;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000c1002","role":"authenticated"}';
update public.csv_models set name = 'invadido';
insert into r(etapa, ok, obtido) select '23. ninguém vê nem muda o modelo de outro', count(*) = 0, count(*)::text from public.csv_models;
do $$ begin
  insert into public.csv_models(user_id, name, signature, config)
  values ('00000000-0000-0000-0000-0000000c1001', 'Plantado', repeat('c', 64), '{}');
  insert into r(etapa,ok,obtido) values ('24. nem cria em nome de outro', false, 'criou');
exception when others then
  insert into r(etapa,ok,obtido) values ('24. nem cria em nome de outro', true, sqlerrm);
end $$;

reset role;
insert into r(etapa,ok,obtido) select '25. visitante sem login não chama nenhuma função nova',
  count(*) = 4 and bool_and(not has_function_privilege('anon', oid, 'execute')), count(*)::text
  from pg_proc where proname in ('importar_planilha','desfazer_importacao','mudar_lancamentos','manter_no_lote');

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, left(obtido, 90) as obtido from r order by n;

rollback;
