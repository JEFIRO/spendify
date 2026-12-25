-- Excluir a conta funciona para quem tem mês aprovado, e não deixa rastro.
--
-- A trava do mês fechado recusa apagar lançamento, e apagar a conta apaga
-- lançamentos. Sem tratar as duas juntas, quem chegou ao relatório não
-- consegue sair. O último passo confere que a trava segue de pé para o resto.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000a7001','cliente@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a7002','vizinho@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a7003','prof@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
insert into public.users(id,email,name,role) values
 ('00000000-0000-0000-0000-0000000a7001','cliente@exemplo.com','Cliente','client'),
 ('00000000-0000-0000-0000-0000000a7002','vizinho@exemplo.com','Vizinho','client'),
 ('00000000-0000-0000-0000-0000000a7003','prof@exemplo.com','Profissional','professional')
on conflict (id) do update set role = excluded.role;
insert into public.client_professional_links(client_id, professional_id, status)
values ('00000000-0000-0000-0000-0000000a7001','00000000-0000-0000-0000-0000000a7003','active');

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('00000000-0000-0000-0000-0000000a7001', 'uso_profissional', 'teste');
insert into public.transactions(user_id, amount, description, type, category, date, confirmation_status) values
 ('00000000-0000-0000-0000-0000000a7001', 50, 'Mercado', 'expense', 'Alimentação', '2026-11-10', 'confirmed'),
 ('00000000-0000-0000-0000-0000000a7002', 70, 'Mercado', 'expense', 'Alimentação', '2026-11-10', 'confirmed');

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to anon, authenticated;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a7001","role":"authenticated"}';
insert into public.support_messages(user_id,email,subject,message,category)
values ('00000000-0000-0000-0000-0000000a7001','cliente@exemplo.com','Ajuda','Texto pessoal','general');
insert into public.month_closures(user_id, month) values ('00000000-0000-0000-0000-0000000a7001','2026-11-01');
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000a7001';

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a7003","role":"authenticated"}';
update public.month_closures set status='approved' where user_id='00000000-0000-0000-0000-0000000a7001';

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a7001","role":"authenticated"}';
do $$ begin
  delete from public.transactions where user_id='00000000-0000-0000-0000-0000000a7001';
  insert into r values ('1. a trava do mês aprovado continua valendo', false, 'apagou');
exception when check_violation then
  insert into r values ('1. a trava do mês aprovado continua valendo', true, 'recusado');
end $$;
do $$ begin
  perform public.delete_my_account();
  insert into r values ('2. exclui a conta com mês aprovado', true, 'excluiu');
exception when others then
  insert into r values ('2. exclui a conta com mês aprovado', false, sqlerrm);
end $$;

reset role;
insert into r select '3. nenhum lançamento sobra', count(*)=0, count(*)::text
  from public.transactions where user_id='00000000-0000-0000-0000-0000000a7001';
insert into r select '4. nenhuma mensagem com o e-mail sobra', count(*)=0, count(*)::text
  from public.support_messages where email='cliente@exemplo.com';
insert into r select '5. o vizinho não perde nada', count(*)=1, count(*)::text
  from public.transactions where user_id='00000000-0000-0000-0000-0000000a7002';

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido
from r order by etapa;

rollback;
