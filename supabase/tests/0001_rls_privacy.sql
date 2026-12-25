-- Testes de privacidade do RLS — critério 15 do PRD.
--
-- Verifica as três regras que o PRD exige explicitamente:
--   1. o profissional vinculado enxerga os dados do cliente;
--   2. o profissional SEM vínculo não enxerga nada daquele cliente;
--   3. o administrador vê identidade e papel, mas nenhum detalhe financeiro.
--
-- Como rodar: aplicar as três seções na ordem (fixtures, testes, limpeza).
-- As fixtures usam UUIDs fixos terminados em 1/2/3/4 para serem reconhecíveis
-- e removíveis sem tocar em dado real.

-- ╔══════════════════════════════════════════════════════╗
-- ║ SEÇÃO 1 — fixtures                                   ║
-- ╚══════════════════════════════════════════════════════╝

insert into auth.users (id, email, aud, role)
values
  ('11111111-1111-1111-1111-111111111111', 'rlstest-cliente@teste.local',   'authenticated', 'authenticated'),
  ('22222222-2222-2222-2222-222222222222', 'rlstest-prof-vinc@teste.local', 'authenticated', 'authenticated'),
  ('33333333-3333-3333-3333-333333333333', 'rlstest-prof-avulso@teste.local','authenticated','authenticated'),
  ('44444444-4444-4444-4444-444444444444', 'rlstest-admin@teste.local',     'authenticated', 'authenticated')
on conflict (id) do nothing;

-- public.users guarda só identidade e papel: a migration 0006 removeu a coluna
-- balance, e o saldo passou a ser derivado na view user_balances. É por isso
-- que o administrador pode ler esta tabela sem ferir o critério 15.
insert into public.users (id, email, name, role)
values
  ('11111111-1111-1111-1111-111111111111', 'rlstest-cliente@teste.local',    'Cliente Teste',       'client'),
  ('22222222-2222-2222-2222-222222222222', 'rlstest-prof-vinc@teste.local',  'Profissional Vinc',   'professional'),
  ('33333333-3333-3333-3333-333333333333', 'rlstest-prof-avulso@teste.local','Profissional Avulso', 'professional'),
  ('44444444-4444-4444-4444-444444444444', 'rlstest-admin@teste.local',      'Admin Teste',         'admin')
on conflict (id) do update set role = excluded.role;

insert into public.user_profiles (user_id)
values ('11111111-1111-1111-1111-111111111111')
on conflict do nothing;

insert into public.client_professional_links (client_id, professional_id, status)
values ('11111111-1111-1111-1111-111111111111',
        '22222222-2222-2222-2222-222222222222', 'active')
on conflict do nothing;

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('11111111-1111-1111-1111-111111111111', 'uso_profissional', 'teste');

insert into public.accounts (id, user_id, name)
values ('aaaaaaaa-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'Conta Teste')
on conflict (id) do nothing;

insert into public.transactions (id, user_id, amount, type, date)
values ('bbbbbbbb-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 1234.56, 'expense', current_date)
on conflict (id) do nothing;

-- ╔══════════════════════════════════════════════════════╗
-- ║ SEÇÃO 2 — testes                                     ║
-- ╚══════════════════════════════════════════════════════╝
--
-- Cada bloco troca a identidade via request.jwt.claims (é de onde auth.uid()
-- lê) e assume o papel `authenticated` — sem isso o RLS nem seria aplicado,
-- porque o papel de serviço o ignora. O grant na tabela temporária é
-- necessário justamente porque passamos a rodar como `authenticated`.

create temp table if not exists rls_resultados (nome text, esperado int, obtido int, passou boolean);
truncate rls_resultados;
grant all on rls_resultados to authenticated;

-- ── profissional VINCULADO: deve enxergar o cliente ──
select set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', false);
set role authenticated;
insert into rls_resultados
select 'prof_vinculado_ve_transacoes_do_cliente', 1, count(*)::int, count(*) = 1 from public.transactions where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'prof_vinculado_ve_contas_do_cliente', 2, count(*)::int, count(*) = 2 from public.accounts where user_id='11111111-1111-1111-1111-111111111111'; -- a do teste e a carteira padrão (0034)
insert into rls_resultados
select 'prof_vinculado_ve_perfil_do_cliente', 1, count(*)::int, count(*) = 1 from public.user_profiles where user_id='11111111-1111-1111-1111-111111111111';
reset role;

-- ── profissional SEM vínculo: não pode enxergar nada daquele cliente ──
select set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', false);
set role authenticated;
insert into rls_resultados
select 'prof_avulso_nao_ve_transacoes', 0, count(*)::int, count(*) = 0 from public.transactions where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'prof_avulso_nao_ve_contas', 0, count(*)::int, count(*) = 0 from public.accounts where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'prof_avulso_nao_ve_usuario', 0, count(*)::int, count(*) = 0 from public.users where id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'prof_avulso_nao_ve_perfil', 0, count(*)::int, count(*) = 0 from public.user_profiles where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'prof_avulso_nao_ve_saldo', 0, count(*)::int, count(*) = 0 from public.user_balances where user_id='11111111-1111-1111-1111-111111111111';
reset role;

-- ── ADMIN: identidade e papel sim, detalhe financeiro não ──
-- O teste do saldo é o que prova que as views herdam o RLS das tabelas
-- (security_invoker). Sem isso, user_balances vazaria o saldo para o admin.
select set_config('request.jwt.claims', '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', false);
set role authenticated;
insert into rls_resultados
select 'admin_ve_identidade_e_papel', 1, count(*)::int, count(*) = 1 from public.users where id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'admin_NAO_ve_transacoes', 0, count(*)::int, count(*) = 0 from public.transactions where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'admin_NAO_ve_contas', 0, count(*)::int, count(*) = 0 from public.accounts where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'admin_NAO_ve_perfil', 0, count(*)::int, count(*) = 0 from public.user_profiles where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'admin_NAO_ve_saldo', 0, count(*)::int, count(*) = 0 from public.user_balances where user_id='11111111-1111-1111-1111-111111111111';
reset role;

-- ── o próprio cliente ──
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', false);
set role authenticated;
insert into rls_resultados
select 'cliente_ve_as_proprias_transacoes', 1, count(*)::int, count(*) = 1 from public.transactions where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'cliente_ve_o_proprio_saldo', 1, count(*)::int, count(*) = 1 from public.user_balances where user_id='11111111-1111-1111-1111-111111111111';
insert into rls_resultados
select 'cliente_nao_ve_outro_usuario', 0, count(*)::int, count(*) = 0 from public.users where id='33333333-3333-3333-3333-333333333333';
reset role;

select set_config('request.jwt.claims', '', false);

-- Falhas primeiro. Resultado esperado: 16 linhas, todas com passou = true.
select nome, esperado, obtido, passou from rls_resultados order by passou, nome;

-- ╔══════════════════════════════════════════════════════╗
-- ║ SEÇÃO 3 — limpeza                                    ║
-- ╚══════════════════════════════════════════════════════╝

delete from public.transactions where user_id in (
  '11111111-1111-1111-1111-111111111111','22222222-2222-2222-2222-222222222222',
  '33333333-3333-3333-3333-333333333333','44444444-4444-4444-4444-444444444444');
delete from public.accounts where user_id in (
  '11111111-1111-1111-1111-111111111111','22222222-2222-2222-2222-222222222222',
  '33333333-3333-3333-3333-333333333333','44444444-4444-4444-4444-444444444444');
delete from public.client_professional_links
 where client_id = '11111111-1111-1111-1111-111111111111';
-- auth.users cascateia para public.users e user_profiles.
delete from auth.users where email like 'rlstest-%@teste.local';
