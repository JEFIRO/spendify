-- Um estranho não lista grupos nem códigos; quem tem o código entra.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000b2001','dono@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000b2002','outro@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to anon, authenticated;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b2001","role":"authenticated"}';
do $$ declare v text; begin
  insert into public.groups(id, name, invite_code, created_by) values
   ('00000000-0000-0000-0000-0000000b20aa','Viagem','ZZZ-ZZ2','00000000-0000-0000-0000-0000000b2001')
  returning name into v;
  insert into r values ('1. quem cria recebe o grupo de volta', v = 'Viagem', v);
exception when others then
  insert into r values ('1. quem cria recebe o grupo de volta', false, sqlerrm);
end $$;
insert into public.group_members(group_id, user_id) values
 ('00000000-0000-0000-0000-0000000b20aa','00000000-0000-0000-0000-0000000b2001');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000b2002","role":"authenticated"}';
insert into r select '2. um estranho não vê grupo nenhum', count(*) = 0, count(*)::text
from public.groups;
insert into r select '3. código errado não acha nada', count(*) = 0, count(*)::text
from public.grupo_do_convite('AAA-AA2');
insert into r select '4. o código certo acha o grupo', count(*) = 1, count(*)::text
from public.grupo_do_convite(' zzz-zz2 ');
insert into public.group_members(group_id, user_id)
select id, '00000000-0000-0000-0000-0000000b2002' from public.grupo_do_convite('ZZZ-ZZ2');
insert into r select '5. depois de entrar, vê o grupo', count(*) = 1, count(*)::text
from public.groups;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
insert into r select '6. sem login não vê grupo nenhum', count(*) = 0, count(*)::text
from public.groups;
do $$ begin
  perform public.grupo_do_convite('ZZZ-ZZ2');
  insert into r values ('7. sem login não consulta convite', false, 'consultou');
exception when insufficient_privilege then
  insert into r values ('7. sem login não consulta convite', true, 'recusado 42501');
end $$;

reset role;
select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido
from r order by etapa;

rollback;
