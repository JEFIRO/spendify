-- Fechamento mensal, sob RLS, com as duas identidades.
--
-- É o critério 9, e o que ele protege é a confiança no relatório: se o
-- cliente pudesse aprovar o próprio mês, ou editar depois de aprovado, o
-- relatório aprovado deixaria de descrever o que foi revisado. Por isso os
-- casos que mais importam aqui são os que precisam FALHAR.
--
-- Roda com `set local role authenticated`, porque a service role ignora RLS
-- inteira — sem isso o teste passaria sem provar nada.

create temp table if not exists fech_resultados
  (nome text, esperado text, obtido text, passou boolean);
truncate fech_resultados;
grant all on fech_resultados to authenticated;

insert into auth.users (id, email, aud, role) values
  ('14141414-1414-1414-1414-141414141414', 'cliente@teste.local', 'authenticated', 'authenticated'),
  ('15151515-1515-1515-1515-151515151515', 'prof@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.users (id, email, name, role) values
  ('14141414-1414-1414-1414-141414141414', 'cliente@teste.local', 'Cliente', 'client'),
  ('15151515-1515-1515-1515-151515151515', 'prof@teste.local', 'Profissional', 'professional')
on conflict (id) do nothing;

insert into public.client_professional_links (client_id, professional_id, status)
values ('14141414-1414-1414-1414-141414141414', '15151515-1515-1515-1515-151515151515', 'active')
on conflict do nothing;

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('14141414-1414-1414-1414-141414141414', 'uso_profissional', 'teste');

insert into public.accounts (id, user_id, name, kind, initial_balance)
values ('14000000-0000-0000-0000-0000000000a1', '14141414-1414-1414-1414-141414141414',
        'Conta', 'checking', 1000)
on conflict (id) do nothing;

insert into public.transactions
  (id, user_id, amount, description, type, category, date, account_id,
   payment_method, source, confirmation_status)
values
  ('14000000-0000-0000-0000-00000000000a', '14141414-1414-1414-1414-141414141414',
   200, 'Mercado', 'expense', 'Alimentação', '2026-11-10',
   '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed')
on conflict (id) do nothing;

do $$
declare
  cliente constant uuid := '14141414-1414-1414-1414-141414141414';
  prof    constant uuid := '15151515-1515-1515-1515-151515151515';
begin
  -- ── como o CLIENTE ────────────────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', cliente, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.month_closures (user_id, month)
  values (cliente, '2026-11-01');

  begin
    insert into public.transactions
      (user_id, amount, description, type, category, date, account_id,
       payment_method, source, confirmation_status)
    values (cliente, 50, 'Aberto', 'expense', 'Outros', '2026-11-12',
            '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed');
    insert into fech_resultados values ('aberto_deixa_lancar', 'ok', 'ok', true);
  exception when others then
    insert into fech_resultados values ('aberto_deixa_lancar', 'ok', sqlerrm, false);
  end;

  -- O que mais importa: o cliente não aprova o próprio mês.
  begin
    update public.month_closures set status = 'approved'
     where user_id = cliente and month = '2026-11-01';
    insert into fech_resultados values ('cliente_nao_aprova', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('cliente_nao_aprova', 'recusado', 'recusado', true);
  end;

  update public.month_closures set status = 'submitted'
   where user_id = cliente and month = '2026-11-01';
  insert into fech_resultados
  select 'cliente_encerra', 'submitted', status, status = 'submitted'
  from public.month_closures where user_id = cliente and month = '2026-11-01';

  -- Encerrado: nada entra, nada muda, nada some.
  begin
    insert into public.transactions
      (user_id, amount, description, type, category, date, account_id,
       payment_method, source, confirmation_status)
    values (cliente, 70, 'Depois do fecho', 'expense', 'Outros', '2026-11-20',
            '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed');
    insert into fech_resultados values ('fechado_bloqueia_insert', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('fechado_bloqueia_insert', 'recusado', 'recusado', true);
  end;

  begin
    update public.transactions set amount = 999
     where id = '14000000-0000-0000-0000-00000000000a';
    insert into fech_resultados values ('fechado_bloqueia_update', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('fechado_bloqueia_update', 'recusado', 'recusado', true);
  end;

  begin
    delete from public.transactions
     where id = '14000000-0000-0000-0000-00000000000a';
    insert into fech_resultados values ('fechado_bloqueia_delete', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('fechado_bloqueia_delete', 'recusado', 'recusado', true);
  end;

  -- A tranca é por mês, não por cliente.
  begin
    insert into public.transactions
      (user_id, amount, description, type, category, date, account_id,
       payment_method, source, confirmation_status)
    values (cliente, 30, 'Dezembro', 'expense', 'Outros', '2026-12-03',
            '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed');
    insert into fech_resultados values ('outro_mes_livre', 'ok', 'ok', true);
  exception when others then
    insert into fech_resultados values ('outro_mes_livre', 'ok', sqlerrm, false);
  end;

  reset role;

  -- ── como o PROFISSIONAL ───────────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', prof, 'role', 'authenticated')::text, true);
  set local role authenticated;

  update public.month_closures
     set status = 'changes_requested', review_note = 'Faltou o extrato do cartão'
   where user_id = cliente and month = '2026-11-01';
  insert into fech_resultados
  select 'prof_pede_complementacao', 'changes_requested', status,
         status = 'changes_requested' and reviewed_by = prof
  from public.month_closures where user_id = cliente and month = '2026-11-01';

  reset role;

  -- Com complementação pedida, o cliente volta a editar.
  perform set_config('request.jwt.claims',
    json_build_object('sub', cliente, 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    insert into public.transactions
      (user_id, amount, description, type, category, date, account_id,
       payment_method, source, confirmation_status)
    values (cliente, 15, 'Complemento', 'expense', 'Outros', '2026-11-25',
            '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed');
    insert into fech_resultados values ('complementacao_reabre', 'ok', 'ok', true);
  exception when others then
    insert into fech_resultados values ('complementacao_reabre', 'ok', sqlerrm, false);
  end;

  update public.month_closures set status = 'submitted'
   where user_id = cliente and month = '2026-11-01';
  reset role;

  perform set_config('request.jwt.claims',
    json_build_object('sub', prof, 'role', 'authenticated')::text, true);
  set local role authenticated;

  update public.month_closures set status = 'approved'
   where user_id = cliente and month = '2026-11-01';
  insert into fech_resultados
  select 'prof_aprova', 'approved', status,
         status = 'approved' and approved_at is not null
  from public.month_closures where user_id = cliente and month = '2026-11-01';

  reset role;

  -- Aprovado continua trancado, e o cliente não reabre.
  perform set_config('request.jwt.claims',
    json_build_object('sub', cliente, 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    insert into public.transactions
      (user_id, amount, description, type, category, date, account_id,
       payment_method, source, confirmation_status)
    values (cliente, 90, 'Depois de aprovado', 'expense', 'Outros', '2026-11-28',
            '14000000-0000-0000-0000-0000000000a1', 'debit', 'manual', 'confirmed');
    insert into fech_resultados values ('aprovado_segue_trancado', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('aprovado_segue_trancado', 'recusado', 'recusado', true);
  end;

  begin
    update public.month_closures set status = 'changes_requested'
     where user_id = cliente and month = '2026-11-01';
    insert into fech_resultados values ('cliente_nao_reabre', 'recusado', 'passou', false);
  exception when others then
    insert into fech_resultados values ('cliente_nao_reabre', 'recusado', 'recusado', true);
  end;

  reset role;
end $$;

-- Esperado: 12 linhas, todas com passou = true.
select nome, esperado, obtido, passou from fech_resultados order by passou, nome;

-- ── limpeza ──
delete from public.month_closures where user_id = '14141414-1414-1414-1414-141414141414';
delete from public.transactions where user_id = '14141414-1414-1414-1414-141414141414';
delete from public.accounts where user_id = '14141414-1414-1414-1414-141414141414';
delete from public.client_professional_links
 where client_id = '14141414-1414-1414-1414-141414141414';
delete from auth.users where email in ('cliente@teste.local', 'prof@teste.local');
