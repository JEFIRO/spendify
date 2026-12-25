-- Privacidade do painel profissional.
--
-- Duas regras opostas convivendo, que é onde se erra:
--
--   dados do cliente      → o profissional vinculado LÊ, e só lê
--   anotações do atendimento → o profissional é dono, e o cliente NÃO VÊ
--
-- A segunda é o inverso de todo o resto do app, e um `or auth.uid() =
-- client_id` escrito por simetria abriria as notas para a pessoa sobre quem
-- elas falam. Por isso os casos centrais aqui são os que precisam dar zero.
--
-- Roda sob `set local role authenticated`: a service role ignora RLS e isto
-- passaria sem provar nada.

create temp table if not exists prof_resultados
  (nome text, esperado text, obtido text, passou boolean);
truncate prof_resultados;
grant all on prof_resultados to authenticated;

insert into auth.users (id, email, aud, role) values
  ('16161616-1616-1616-1616-161616161616', 'cli2@teste.local', 'authenticated', 'authenticated'),
  ('17171717-1717-1717-1717-171717171717', 'prof2@teste.local', 'authenticated', 'authenticated'),
  ('18181818-1818-1818-1818-181818181818', 'estranho@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.users (id, email, name, role) values
  ('16161616-1616-1616-1616-161616161616', 'cli2@teste.local', 'Cliente Dois', 'client'),
  ('17171717-1717-1717-1717-171717171717', 'prof2@teste.local', 'Prof Dois', 'professional'),
  ('18181818-1818-1818-1818-181818181818', 'estranho@teste.local', 'Estranho', 'professional')
on conflict (id) do nothing;

insert into public.client_professional_links (client_id, professional_id, status)
values ('16161616-1616-1616-1616-161616161616', '17171717-1717-1717-1717-171717171717', 'active')
on conflict do nothing;

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('16161616-1616-1616-1616-161616161616', 'uso_profissional', 'teste');

insert into public.accounts (id, user_id, name, kind, initial_balance)
values ('16000000-0000-0000-0000-0000000000a1', '16161616-1616-1616-1616-161616161616',
        'Conta', 'checking', 500)
on conflict (id) do nothing;

do $$
declare
  cliente  constant uuid := '16161616-1616-1616-1616-161616161616';
  prof     constant uuid := '17171717-1717-1717-1717-171717171717';
  estranho constant uuid := '18181818-1818-1818-1818-181818181818';
  n integer;
begin
  -- ── o profissional anota e enxerga ────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', prof, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.professional_notes (professional_id, client_id, body)
  values (prof, cliente, 'Gasta demais em delivery; tocar na reunião.');

  select count(*) into n from public.professional_notes;
  insert into prof_resultados
  values ('prof_le_a_propria_nota', '1', n::text, n = 1);

  select count(*) into n from public.client_overview where client_id = cliente;
  insert into prof_resultados
  values ('prof_ve_o_cliente_no_painel', '1', n::text, n = 1);

  reset role;

  -- ── o cliente não lê o que falam dele ─────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', cliente, 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.professional_notes;
  insert into prof_resultados
  values ('cliente_nao_le_a_nota', '0', n::text, n = 0);

  -- Nem apaga o que não vê. O delete não levanta erro: a RLS simplesmente
  -- não acha linha nenhuma para apagar, que é o resultado certo.
  delete from public.professional_notes;
  select count(*) into n from public.professional_notes;
  insert into prof_resultados
  values ('cliente_nao_apaga_a_nota', '0 visiveis', n::text || ' visiveis', n = 0);

  reset role;

  -- ── profissional sem vínculo não vê nada ──────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', estranho, 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.professional_notes;
  insert into prof_resultados
  values ('estranho_nao_le_nota', '0', n::text, n = 0);

  select count(*) into n from public.client_overview where client_id = cliente;
  insert into prof_resultados
  values ('estranho_nao_ve_cliente', '0', n::text, n = 0);

  begin
    insert into public.professional_notes (professional_id, client_id, body)
    values (estranho, cliente, 'Invasão');
    insert into prof_resultados values ('estranho_nao_anota', 'recusado', 'passou', false);
  exception when others then
    insert into prof_resultados values ('estranho_nao_anota', 'recusado', 'recusado', true);
  end;

  reset role;

  -- ── e a nota continuou lá ─────────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', prof, 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.professional_notes;
  insert into prof_resultados
  values ('nota_sobreviveu', '1', n::text, n = 1);

  reset role;
end $$;

-- Esperado: 8 linhas, todas com passou = true.
select nome, esperado, obtido, passou from prof_resultados order by passou, nome;

-- ── limpeza ──
delete from public.professional_notes
 where client_id = '16161616-1616-1616-1616-161616161616';
delete from public.accounts where user_id = '16161616-1616-1616-1616-161616161616';
delete from public.client_professional_links
 where client_id = '16161616-1616-1616-1616-161616161616';
delete from auth.users
 where email in ('cli2@teste.local', 'prof2@teste.local', 'estranho@teste.local');
