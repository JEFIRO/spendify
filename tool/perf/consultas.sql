-- Tempo e blocos lidos das consultas do app, com as regras de acesso valendo.
-- Mediana de 7 vezes, no banco local da medição; nada fica gravado.
--   psql -h 127.0.0.1 -p 55432 -U postgres -d perf -f tool/perf/consultas.sql
\set ON_ERROR_STOP 1
begin;
create or replace function pg_temp.mede(q text, quem uuid, vezes int default 7) returns table(ms numeric, blocos bigint) language plpgsql as $$
declare j json; t numeric[]; b bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', quem, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', quem::text, true);
  set local role authenticated;
  for i in 1..vezes loop
    execute 'explain (analyze, buffers, format json) ' || q into j;
    t := t || ((j->0->>'Execution Time')::numeric + (j->0->>'Planning Time')::numeric);
    b := (j->0->'Plan'->>'Shared Hit Blocks')::bigint + (j->0->'Plan'->>'Shared Read Blocks')::bigint;
  end loop;
  reset role;
  select percentile_cont(0.5) within group (order by x) into ms from unnest(t) x;
  ms := round(ms, 2); blocos := b; return next;
end $$;
create temp table consultas(ordem int, nome text, quem text, q text);
insert into consultas values
 (1,'lançamentos de um mês','cliente',$q$select id,amount,date from public.transactions where user_id=:eu and date>='2026-12-01' and date<'2027-01-01'$q$),
 (2,'todos os lançamentos (1.000 linhas)','cliente',$q$select id,amount,date,type,category from public.transactions where user_id=:eu order by date desc limit 1000$q$),
 (3,'saldo do usuário','cliente',$q$select balance from public.user_balances where user_id=:eu$q$),
 (4,'saldo por conta','cliente',$q$select * from public.account_balances where user_id=:eu$q$),
 (5,'faturas com totais','cliente',$q$select * from public.card_invoice_totals where user_id=:eu$q$),
 (6,'tendência de uma categoria','cliente',$q$select amount,date from public.transactions where user_id=:eu and category='Mercado' and date>='2026-01-01'$q$),
 (7,'a confirmar','cliente',$q$select * from public.transactions where user_id=:eu and confirmation_status='pending' order by date desc$q$),
 (8,'série de uma conta fixa','cliente',$q$select * from public.transactions where user_id=:eu and recurrence_id=(select id from public.recurrences where user_id=:eu limit 1)$q$),
 (9,'movimentos do cartão','cliente',$q$select * from public.transactions where user_id=:eu and card_id is not null limit 1000$q$),
 (10,'resumo mensal','cliente',$q$select * from public.monthly_summary where user_id=:eu$q$),
 (11,'relatório do mês','cliente',$q$select public.month_report(:eu, '2026-08-01'::date)$q$),
 (12,'painel do profissional','pro',$q$select * from public.client_overview$q$),
 (13,'lançamentos do cliente, pelo profissional','pro',$q$select id,amount,date from public.transactions where user_id=:ele and date>='2026-01-01'$q$);
create temp table medidas(ordem int, nome text, ms numeric, blocos bigint);
do $$
declare c record; eu uuid; pro uuid; ele uuid; r record;
begin
  select id into eu from auth.users where email='perf@local.test';
  select id into pro from auth.users where email='pro@local.test';
  select client_id into ele from public.client_professional_links where professional_id=pro and status='active' limit 1;
  for c in select * from consultas order by ordem loop
    begin
      select * into r from pg_temp.mede(replace(replace(c.q, ':eu', quote_literal(eu)), ':ele', quote_literal(ele)), case when c.quem='pro' then pro else eu end);
      insert into medidas values (c.ordem, c.nome, r.ms, r.blocos);
    exception when others then
      reset role; insert into medidas values (c.ordem, c.nome||' ERRO '||sqlerrm, null, null);
    end;
  end loop;
end $$;
select * from medidas order by 1;
rollback;
