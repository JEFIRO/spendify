-- Ninguém grava auditoria sem sessão, nem em nome de quem não é seu.
--
-- O 0012 prova que a linha gravada não muda. Este prova o outro lado: que não
-- se cria linha falsa. São coisas diferentes, e a primeira sem a segunda dá um
-- registro inviolável cheio de mentira.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000a6001','dono@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a6002','outro@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a6003','prof@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
insert into public.users(id,email,name,role) values
 ('00000000-0000-0000-0000-0000000a6001','dono@exemplo.com','Dono','client'),
 ('00000000-0000-0000-0000-0000000a6002','outro@exemplo.com','Outro','client'),
 ('00000000-0000-0000-0000-0000000a6003','prof@exemplo.com','Profissional','professional')
on conflict (id) do update set role = excluded.role;
insert into public.client_professional_links(client_id, professional_id, status)
values ('00000000-0000-0000-0000-0000000a6001','00000000-0000-0000-0000-0000000a6003','active');

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('00000000-0000-0000-0000-0000000a6001', 'uso_profissional', 'teste');

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to anon, authenticated;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$ begin
  perform public.audit('00000000-0000-0000-0000-0000000a6001','forjada','x');
  insert into r values ('1. sem login não grava', false, 'gravou');
exception when insufficient_privilege then
  insert into r values ('1. sem login não grava', true, 'recusado 42501');
end $$;

reset role;
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a6002","role":"authenticated"}';
do $$ begin
  perform public.audit('00000000-0000-0000-0000-0000000a6001','forjada','x');
  insert into r values ('2. um cliente não grava em nome de outro', false, 'gravou');
exception when insufficient_privilege then
  insert into r values ('2. um cliente não grava em nome de outro', true, 'recusado 42501');
end $$;
do $$ begin
  perform public.audit('00000000-0000-0000-0000-0000000a6002','exportou_dados','users');
  insert into r values ('3. o dono grava a própria ação', true, 'gravou');
exception when others then
  insert into r values ('3. o dono grava a própria ação', false, sqlerrm);
end $$;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a6003","role":"authenticated"}';
do $$ begin
  perform public.audit('00000000-0000-0000-0000-0000000a6001','aprovou_mes','month_closures');
  insert into r values ('4. o profissional grava sobre o cliente dele', true, 'gravou');
exception when others then
  insert into r values ('4. o profissional grava sobre o cliente dele', false, sqlerrm);
end $$;
do $$ begin
  perform public.audit('00000000-0000-0000-0000-0000000a6002','aprovou_mes','month_closures');
  insert into r values ('5. o profissional não grava sobre cliente alheio', false, 'gravou');
exception when insufficient_privilege then
  insert into r values ('5. o profissional não grava sobre cliente alheio', true, 'recusado 42501');
end $$;

reset role;
insert into r select '6. visitante sem login não executa ' || p.proname,
  not has_function_privilege('anon', p.oid, 'execute'),
  case when has_function_privilege('anon', p.oid, 'execute') then 'executa' else 'recusado' end
from pg_proc p where p.pronamespace = 'public'::regnamespace
  and p.proname in ('audit','delete_my_account','block_duplicate_billing');

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido
from r order by etapa;

rollback;
