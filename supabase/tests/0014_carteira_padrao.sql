-- Todo cliente nasce com uma carteira zerada, e só uma. Desfaz tudo no fim.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000ca001','cart1@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000ca002','cart2@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to authenticated;

-- Como o app faz: o próprio usuário grava a sua linha, sob RLS.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000ca001","role":"authenticated"}';
insert into public.users(id,email,name)
values ('00000000-0000-0000-0000-0000000ca001','cart1@exemplo.com','Cliente');

insert into r select 'cliente novo ganha a carteira zerada',
  count(*) = 1 and bool_and(name = 'Minha Carteira' and kind = 'cash'
    and initial_balance = 0 and image_id = 'carteira' and not archived), count(*)::text
  from public.accounts where user_id = '00000000-0000-0000-0000-0000000ca001';

insert into r select 'aparece na view de saldo com zero',
  count(*) = 1 and bool_and(balance = 0), count(*)::text
  from public.account_balances where user_id = '00000000-0000-0000-0000-0000000ca001';

-- O login repete o upsert a cada entrada.
delete from public.accounts where user_id = '00000000-0000-0000-0000-0000000ca001';
insert into public.users(id,email,name)
values ('00000000-0000-0000-0000-0000000ca001','cart1@exemplo.com','Cliente')
on conflict (id) do nothing;
insert into r select 'novo login não recria a carteira excluída', count(*) = 0, count(*)::text
  from public.accounts where user_id = '00000000-0000-0000-0000-0000000ca001';

reset role;
insert into public.users(id,email,name,role)
values ('00000000-0000-0000-0000-0000000ca002','cart2@exemplo.com','Prof','professional');
insert into r select 'profissional não ganha carteira', count(*) = 0, count(*)::text
  from public.accounts where user_id = '00000000-0000-0000-0000-0000000ca002';

insert into r select 'nenhum cliente ficou sem carteira', count(*) = 0, count(*)::text
  from public.users u where u.role = 'client' and u.id <> '00000000-0000-0000-0000-0000000ca001'
   and not exists (select 1 from public.accounts a where a.user_id = u.id and a.kind = 'cash');

insert into r select 'a função do gatilho não é chamável',
  not has_function_privilege('authenticated','public.criar_carteira_padrao()','execute'), '';

select etapa, case when ok then 'PASSOU' else 'FALHA' end resultado, obtido from r;
rollback;
