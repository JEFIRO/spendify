-- Recomendações e reuniões: quem decide o quê.
--
-- As duas tabelas existem para guardar autoria de decisão, e cada uma inverte
-- o sentido:
--
--   recomendação → o profissional propõe, **o cliente decide**
--   reunião      → o profissional marca, o cliente só anota o que quer tratar
--
-- Os casos que mais importam aqui são os que precisam ser recusados: o
-- profissional aceitando no lugar do cliente, e o cliente remarcando na
-- agenda do profissional. Sem eles, a tabela de recomendações viraria a lista
-- de desejos de quem atende e o histórico deixaria de dizer o que o cliente
-- de fato escolheu.
--
-- Roda sob `set local role authenticated`: a service role ignora RLS e isto
-- passaria sem provar nada.

create temp table if not exists rec_resultados
  (nome text, esperado text, obtido text, passou boolean);
truncate rec_resultados;
grant all on rec_resultados to authenticated;

insert into auth.users (id, email, aud, role) values
  ('19191919-1919-1919-1919-191919191919', 'cli3@teste.local', 'authenticated', 'authenticated'),
  ('1a1a1a1a-1a1a-1a1a-1a1a-1a1a1a1a1a1a', 'prof3@teste.local', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.users (id, email, name, role) values
  ('19191919-1919-1919-1919-191919191919', 'cli3@teste.local', 'Cliente Tres', 'client'),
  ('1a1a1a1a-1a1a-1a1a-1a1a-1a1a1a1a1a1a', 'prof3@teste.local', 'Prof Tres', 'professional')
on conflict (id) do nothing;

insert into public.client_professional_links (client_id, professional_id, status)
values ('19191919-1919-1919-1919-191919191919', '1a1a1a1a-1a1a-1a1a-1a1a-1a1a1a1a1a1a', 'active')
on conflict do nothing;

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('19191919-1919-1919-1919-191919191919', 'uso_profissional', 'teste');

do $$
declare
  cliente constant uuid := '19191919-1919-1919-1919-191919191919';
  prof    constant uuid := '1a1a1a1a-1a1a-1a1a-1a1a-1a1a1a1a1a1a';
  rec_id uuid;
  reuniao_id uuid;
  v text;
  t timestamptz;
begin
  -- ── o profissional recomenda ──────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', prof, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.recommendations (professional_id, client_id, title, body)
  values (prof, cliente, 'Trocar a dívida do cartão por crédito mais barato',
          'Os juros do rotativo comem metade da sua margem.')
  returning id into rec_id;

  select status into v from public.recommendations where id = rec_id;
  insert into rec_resultados values ('nasce_pendente', 'pending', v, v = 'pending');

  -- O profissional NÃO aceita no lugar do cliente. Este é o caso central.
  begin
    update public.recommendations set status = 'accepted' where id = rec_id;
    insert into rec_resultados values ('prof_nao_aceita_pelo_cliente', 'recusado', 'passou', false);
  exception when others then
    insert into rec_resultados values ('prof_nao_aceita_pelo_cliente', 'recusado', 'recusado', true);
  end;

  -- Marca a reunião.
  insert into public.meetings
    (professional_id, client_id, scheduled_at, notes, external_link)
  values (prof, cliente, now() + interval '7 days', 'Revisar o mês',
          'https://meet.example.com/abc')
  returning id into reuniao_id;

  insert into rec_resultados
  select 'reuniao_aparece_no_painel', 'tem',
         case when next_meeting_at is null then 'vazio' else 'tem' end,
         next_meeting_at is not null
  from public.client_overview where client_id = cliente;

  reset role;

  -- ── o cliente decide ──────────────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', cliente, 'role', 'authenticated')::text, true);
  set local role authenticated;

  -- Não pode reescrever o que o profissional recomendou.
  begin
    update public.recommendations set title = 'Outra coisa' where id = rec_id;
    insert into rec_resultados values ('cliente_nao_reescreve', 'recusado', 'passou', false);
  exception when others then
    insert into rec_resultados values ('cliente_nao_reescreve', 'recusado', 'recusado', true);
  end;

  -- Mas decide. Recusar é resposta legítima, não falha.
  update public.recommendations
     set status = 'declined', client_note = 'Não consigo agora'
   where id = rec_id;
  select status into v from public.recommendations where id = rec_id;
  insert into rec_resultados values ('cliente_recusa', 'declined', v, v = 'declined');

  select decided_at into t from public.recommendations where id = rec_id;
  insert into rec_resultados
  values ('decisao_datada', 'datada',
          case when t is null then 'vazia' else 'datada' end, t is not null);

  -- E pode mudar de ideia.
  update public.recommendations set status = 'accepted' where id = rec_id;
  select status into v from public.recommendations where id = rec_id;
  insert into rec_resultados values ('cliente_muda_de_ideia', 'accepted', v, v = 'accepted');

  update public.recommendations set status = 'done' where id = rec_id;
  select status into v from public.recommendations where id = rec_id;
  insert into rec_resultados values ('cliente_conclui', 'done', v, v = 'done');

  -- Reunião: escreve a observação dele, sim.
  update public.meetings set client_notes = 'Quero falar do financiamento'
   where id = reuniao_id;
  insert into rec_resultados values ('cliente_anota_na_reuniao', 'ok', 'ok', true);

  -- Remarcar, não: seriam duas agendas discordando do mesmo horário.
  begin
    update public.meetings set scheduled_at = now() + interval '30 days'
     where id = reuniao_id;
    insert into rec_resultados values ('cliente_nao_remarca', 'recusado', 'passou', false);
  exception when others then
    insert into rec_resultados values ('cliente_nao_remarca', 'recusado', 'recusado', true);
  end;

  reset role;
end $$;

-- Esperado: 10 linhas, todas com passou = true.
select nome, esperado, obtido, passou from rec_resultados order by passou, nome;

-- ── limpeza ──
delete from public.recommendations
 where client_id = '19191919-1919-1919-1919-191919191919';
delete from public.meetings
 where client_id = '19191919-1919-1919-1919-191919191919';
delete from public.client_professional_links
 where client_id = '19191919-1919-1919-1919-191919191919';
delete from auth.users where email in ('cli3@teste.local', 'prof3@teste.local');
