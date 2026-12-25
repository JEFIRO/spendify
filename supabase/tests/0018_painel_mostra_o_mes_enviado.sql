-- O painel mostra o mês que espera revisão, mesmo depois que ele acabou.
--
-- As datas são relativas a hoje, senão o teste só valeria em dezembro.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000a8001','cliente@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a8003','prof@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
insert into public.users(id,email,name,role) values
 ('00000000-0000-0000-0000-0000000a8001','cliente@exemplo.com','Cliente','client'),
 ('00000000-0000-0000-0000-0000000a8003','prof@exemplo.com','Profissional','professional')
on conflict (id) do update set role = excluded.role;
insert into public.client_professional_links(client_id, professional_id, status)
values ('00000000-0000-0000-0000-0000000a8001','00000000-0000-0000-0000-0000000a8003','active');

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('00000000-0000-0000-0000-0000000a8001', 'uso_profissional', 'teste');

create temp table m on commit drop as
select date_trunc('month', now() at time zone 'America/Sao_Paulo')::date as este,
       (date_trunc('month', now() at time zone 'America/Sao_Paulo') - interval '1 month')::date as passado;
create temp table r(n serial, etapa text, ok boolean, obtido text);
grant all on r, m to authenticated; grant usage on sequence r_n_seq to authenticated;

insert into public.transactions(user_id, amount, type, category, date, confirmation_status)
select '00000000-0000-0000-0000-0000000a8001'::uuid, 100, 'income', 'Salário', passado + 4, 'confirmed' from m union all
select '00000000-0000-0000-0000-0000000a8001', 30, 'expense', 'Lazer', passado + 5, 'confirmed' from m union all
select '00000000-0000-0000-0000-0000000a8001', 7, 'income', 'Salário', este, 'confirmed' from m union all
select '00000000-0000-0000-0000-0000000a8001', 9, 'expense', 'Lazer', este, 'pending' from m;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a8003","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '1. sem nada enviado, mostra o mês corrente',
  closure_month = este and month_income = 7 and closure_status = 'open', closure_month||' '||closure_status
  from public.client_overview, m where client_id='00000000-0000-0000-0000-0000000a8001';

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a8001","role":"authenticated"}';
insert into public.month_closures(user_id, month) select '00000000-0000-0000-0000-0000000a8001', passado from m;
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000a8001';

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a8003","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '2. mês passado enviado aparece para revisar',
  closure_month = passado and closure_status = 'submitted', closure_month||' '||closure_status
  from public.client_overview, m where client_id='00000000-0000-0000-0000-0000000a8001';
insert into r(etapa,ok,obtido) select '3. os números são os do mês enviado',
  month_income = 100 and month_expense = 30 and month_margin = 70, month_income||' / '||month_expense
  from public.client_overview where client_id='00000000-0000-0000-0000-0000000a8001';
insert into r(etapa,ok,obtido) select '4. pendência deste mês não deixa o passado incompleto',
  pending_count = 0, pending_count::text
  from public.client_overview where client_id='00000000-0000-0000-0000-0000000a8001';

update public.month_closures set status='approved' where user_id='00000000-0000-0000-0000-0000000a8001';
insert into r(etapa,ok,obtido) select '5. aprovado, o painel volta para o corrente',
  closure_month = este and pending_count = 1, closure_month||', '||pending_count||' a confirmar'
  from public.client_overview, m where client_id='00000000-0000-0000-0000-0000000a8001';

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a8001","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '6. o cliente não enxerga o painel', count(*) = 0, count(*)::text
  from public.client_overview;

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido from r order by n;

rollback;
