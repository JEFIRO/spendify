-- A auditoria precisa ser inviolável, inclusive para o dono dos dados.
--
-- Cuidado ao ler este teste: sem policy de UPDATE/DELETE, o Postgres não
-- lança erro — ele simplesmente não encontra linha nenhuma para alterar. O
-- comando "tem sucesso" afetando zero linhas. Por isso aqui não se verifica
-- se houve exceção, e sim se o CONTEÚDO continua lá e intacto. Um teste que
-- esperasse exceção passaria por engano no dia em que alguém criasse uma
-- policy de UPDATE permissiva.
begin;

insert into auth.users(id, email, instance_id, aud, role)
values ('00000000-0000-0000-0000-0000000aa001','aud@exemplo.com',
        '00000000-0000-0000-0000-000000000000','authenticated','authenticated');
insert into public.users(id,email,name)
values ('00000000-0000-0000-0000-0000000aa001','aud@exemplo.com','Auditado');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000aa001","role":"authenticated"}';

select public.audit('00000000-0000-0000-0000-0000000aa001','aprovou_mes','month_closures',
                    null,'{"status":"submitted"}'::jsonb,'{"status":"approved"}'::jsonb);

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to authenticated;

insert into r select 'o dono lê a própria auditoria',
  (select count(*) from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001') = 1,
  (select count(*)::text from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001');

update public.audit_log set acao='mentira'
 where user_id='00000000-0000-0000-0000-0000000aa001';
insert into r select 'UPDATE não altera o conteúdo',
  (select count(*) from public.audit_log where acao='mentira') = 0,
  'linhas com acao=mentira: '||(select count(*)::text from public.audit_log where acao='mentira');

delete from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001';
insert into r select 'DELETE não remove a linha',
  (select count(*) from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001') = 1,
  (select count(*)::text from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001');

do $$ begin
  insert into public.audit_log(user_id,acao,entidade)
  values ('00000000-0000-0000-0000-0000000aa001','forjada','x');
  insert into r values ('INSERT direto é recusado', false, 'forjou a linha');
exception when insufficient_privilege then
  insert into r values ('INSERT direto é recusado', true, 'recusado 42501');
end $$;

insert into r select 'a ação original continua intacta',
  (select acao from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001') = 'aprovou_mes',
  (select acao from public.audit_log where user_id='00000000-0000-0000-0000-0000000aa001');

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido
from r order by etapa;

rollback;
