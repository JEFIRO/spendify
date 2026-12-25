-- O profissional só vê quem autorizou, e quem não tem revisor não fica preso.
--
-- Roda sob `set local role authenticated`: a service role ignora a RLS e isto
-- passaria sem provar nada. Desfaz tudo no fim.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000b1001','cliente@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000b1003','prof@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
insert into public.users(id,email,name,role) values
 ('00000000-0000-0000-0000-0000000b1001','cliente@exemplo.com','Cliente','client'),
 ('00000000-0000-0000-0000-0000000b1003','prof@exemplo.com','Profissional','professional')
on conflict (id) do update set role = excluded.role;
insert into public.transactions(user_id, amount, description, type, category, date, confirmation_status) values
 ('00000000-0000-0000-0000-0000000b1001', 900, 'Salário', 'income', 'Salário', '2026-10-05', 'confirmed'),
 ('00000000-0000-0000-0000-0000000b1001', 50, 'Mercado', 'expense', 'Alimentação', '2026-10-10', 'confirmed');

create temp table r(n serial, etapa text, ok boolean, obtido text);
grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;

-- ── sem profissional nenhum ─────────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1001","role":"authenticated"}';
insert into public.month_closures(user_id, month) values ('00000000-0000-0000-0000-0000000b1001','2026-10-01');
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000b1001';

insert into r(etapa,ok,obtido)
select '01. sem revisor, o mês encerrado vira resumo próprio',
  (j->>'resumo_proprio')::boolean and not (j->>'liberado')::boolean
  and (j#>>'{resumo,entrou}')::numeric = 900 and (j#>>'{resumo,saiu}')::numeric = 50, j::text
from public.month_report('00000000-0000-0000-0000-0000000b1001','2026-10-01') j;
insert into r(etapa,ok,obtido)
select '02. o resumo próprio não traz assinatura nem parecer',
  j->>'resumo_proprio' = 'true' and j->>'aprovacao' is null and j->>'pontos_identificados' is null
  and j->>'plano_de_acoes' is null and j->'recomendacoes' = '[]'::jsonb, j->>'aprovacao'
from public.month_report('00000000-0000-0000-0000-0000000b1001','2026-10-01') j;

do $$ begin
  update public.month_closures set status='open' where user_id='00000000-0000-0000-0000-0000000b1001';
  insert into r(etapa,ok,obtido) select '03. sem revisor, o cliente reabre o mês enviado',
    status='open' and submitted_at is null, status from public.month_closures
    where user_id='00000000-0000-0000-0000-0000000b1001';
exception when others then
  insert into r(etapa,ok,obtido) values ('03. sem revisor, o cliente reabre o mês enviado', false, sqlerrm);
end $$;
do $$ begin
  update public.month_closures set status='approved' where user_id='00000000-0000-0000-0000-0000000b1001';
  insert into r(etapa,ok,obtido) values ('04. sem revisor, ainda assim ninguém se aprova', false, 'aprovou');
exception when others then
  insert into r(etapa,ok,obtido) values ('04. sem revisor, ainda assim ninguém se aprova', true, sqlerrm);
end $$;
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000b1001';

-- ── vinculado, mas sem aceite ───────────────────────────────────────────────
reset role;
insert into public.client_professional_links(client_id, professional_id, status)
values ('00000000-0000-0000-0000-0000000b1001','00000000-0000-0000-0000-0000000b1003','active');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1003","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '05. sem aceite, o profissional não lê lançamentos', count(*)=0, count(*)::text
  from public.transactions where user_id='00000000-0000-0000-0000-0000000b1001';
insert into r(etapa,ok,obtido) select '06. sem aceite, o cliente não está no painel', count(*)=0, count(*)::text
  from public.client_overview;
insert into r(etapa,ok,obtido) select '07. mas o vínculo aparece, para ele saber que falta o aceite', count(*)=1, count(*)::text
  from public.client_professional_links;
insert into r(etapa,ok,obtido) select '08. sem aceite, o resumo próprio não sai para o profissional',
  not (j ? 'resumo'), j::text from public.month_report('00000000-0000-0000-0000-0000000b1001','2026-10-01') j;

-- ── aceitou ─────────────────────────────────────────────────────────────────
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1001","role":"authenticated"}';
insert into public.consents(user_id, tipo, versao) values
 ('00000000-0000-0000-0000-0000000b1001','privacidade','t'),
 ('00000000-0000-0000-0000-0000000b1001','uso_profissional','t');
do $$ begin
  update public.month_closures set status='open' where user_id='00000000-0000-0000-0000-0000000b1001';
  insert into r(etapa,ok,obtido) values ('09. com revisor, o cliente não reabre o que enviou', false, 'reabriu');
exception when insufficient_privilege then
  insert into r(etapa,ok,obtido) values ('09. com revisor, o cliente não reabre o que enviou', true, sqlerrm);
when others then
  insert into r(etapa,ok,obtido) values ('09. com revisor, o cliente não reabre o que enviou', false, sqlerrm);
end $$;
insert into r(etapa,ok,obtido) select '10. com revisor, nada sai antes de aprovar',
  not (j ? 'resumo'), j::text from public.month_report('00000000-0000-0000-0000-0000000b1001','2026-10-01') j;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1003","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '11. com aceite, o profissional vê o mês à espera',
  count(*)=1 and min(closure_status)='submitted', min(closure_status) from public.client_overview;
update public.month_closures set status='approved' where user_id='00000000-0000-0000-0000-0000000b1001';
insert into r(etapa,ok,obtido) select '12. aprovado, sai o relatório oficial',
  (j->>'liberado')::boolean and not (j->>'resumo_proprio')::boolean and j#>>'{aprovacao,revisado_por}' is not null, j->>'aprovacao'
  from public.month_report('00000000-0000-0000-0000-0000000b1001','2026-10-01') j;
update public.month_closures set status='changes_requested', review_note='Faltou um extrato'
  where user_id='00000000-0000-0000-0000-0000000b1001';
insert into r(etapa,ok,obtido) select '13. o profissional reabre o aprovado',
  status='changes_requested' and approved_at is null, status from public.month_closures
  where user_id='00000000-0000-0000-0000-0000000b1001';

-- ── retirou o aceite com o mês aprovado ─────────────────────────────────────
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1001","role":"authenticated"}';
update public.month_closures set status='submitted' where user_id='00000000-0000-0000-0000-0000000b1001';
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1003","role":"authenticated"}';
update public.month_closures set status='approved' where user_id='00000000-0000-0000-0000-0000000b1001';
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1001","role":"authenticated"}';
update public.consents set revogado_em=now() where tipo='uso_profissional';
do $$ begin
  update public.month_closures set status='open' where user_id='00000000-0000-0000-0000-0000000b1001';
  insert into r(etapa,ok,obtido) values ('14. aprovado não reabre pelo cliente, nem sem revisor', false, 'reabriu');
exception when others then
  insert into r(etapa,ok,obtido) values ('14. aprovado não reabre pelo cliente, nem sem revisor', true, sqlerrm);
end $$;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b1003","role":"authenticated"}';
insert into r(etapa,ok,obtido) select '15. aceite retirado fecha o acesso', count(*)=0, count(*)::text
  from public.transactions where user_id='00000000-0000-0000-0000-0000000b1001';

reset role;
insert into r(etapa,ok,obtido) select '16. visitante sem login não chama tem_revisor',
  coalesce(bool_and(not has_function_privilege('anon', oid, 'execute')), false), count(*)::text
  from pg_proc where proname='tem_revisor';

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, left(obtido, 90) as obtido from r order by n;

rollback;
