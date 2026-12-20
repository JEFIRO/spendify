-- Constraints do diagnóstico — migration 0009.
--
-- A regra que importa: não existe diagnóstico concluído sem renda. O app
-- valida isso antes de enviar (DiagnosisController.rendaValida), mas a
-- garantia tem que estar no banco também — o app não é o único cliente.

do $$
declare
  uid uuid := '55555555-5555-5555-5555-555555555555';
  barrou boolean := false;
begin
  insert into auth.users (id, email, aud, role)
  values (uid, 'constraint-test@teste.local', 'authenticated', 'authenticated')
  on conflict (id) do nothing;
  insert into public.users (id, email, name, role)
  values (uid, 'constraint-test@teste.local', 'Teste Constraint', 'client')
  on conflict (id) do nothing;

  -- Inválido: concluído com renda zerada.
  begin
    insert into public.user_profiles (user_id, income_kind, income_fixed, diagnosis_complete)
    values (uid, 'fixed', 0, true);
  exception when check_violation then
    barrou := true;
  end;

  if not barrou then
    raise exception 'FALHA: o banco aceitou diagnostico concluido com renda zero';
  end if;

  -- Válido.
  insert into public.user_profiles (user_id, income_kind, income_fixed, diagnosis_complete)
  values (uid, 'fixed', 3500, true);

  raise notice 'OK: constraint barra renda zero e aceita renda valida';
end $$;

-- Limpeza (cascateia para user_profiles).
delete from auth.users where email = 'constraint-test@teste.local';
