-- O parecer do mês (review_note, blocos 6 e 8) só o profissional escreve.
--
-- Roda com `set local role authenticated`: sem isso o MCP usa a service role,
-- que ignora a RLS, e o teste passaria sem provar nada. Usa um mês de 2020 e
-- desfaz tudo no fim; se já houver fechamento nesse mês, não testa.
create or replace function pg_temp.parecer() returns table(caso text, resultado text)
language plpgsql as $$
declare
  v_user uuid; v_prof uuid; v_mes constant date := '2020-01-01';
  v_out jsonb; r text[] := '{}'; linha text;
begin
  select client_id, professional_id into v_user, v_prof
    from public.client_professional_links l where status = 'active'
     and exists (select 1 from public.consents c where c.user_id = l.client_id
                  and c.tipo = 'uso_profissional' and c.revogado_em is null)
   limit 1;
  if v_user is null or exists (select 1 from public.month_closures
                                where user_id = v_user and month = v_mes) then
    return query select 'preparo'::text, 'NAO TESTADO'::text; return;
  end if;

  begin
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
    execute 'set local role authenticated';

    begin
      insert into public.month_closures (user_id, month, plano_de_acoes)
      values (v_user, v_mes, 'FORJADO');
      r := r || 'cliente nao cria mes ja com parecer=FALHA'::text;
    exception when insufficient_privilege then
      r := r || 'cliente nao cria mes ja com parecer=PASSOU'::text;
    end;

    insert into public.month_closures (user_id, month) values (v_user, v_mes);
    update public.month_closures set status = 'submitted'
     where user_id = v_user and month = v_mes;

    perform set_config('request.jwt.claims',
      json_build_object('sub', v_prof, 'role', 'authenticated')::text, true);
    update public.month_closures
       set status = 'changes_requested', review_note = 'falta o extrato'
     where user_id = v_user and month = v_mes;

    -- Reenviar limpa a nota; é o gatilho de transição que faz, não o cliente.
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
    update public.month_closures set status = 'submitted'
     where user_id = v_user and month = v_mes;
    r := r || ('cliente reenvia depois da complementacao=' ||
      case when exists (select 1 from public.month_closures
        where user_id = v_user and month = v_mes and status = 'submitted'
          and review_note is null) then 'PASSOU' else 'FALHA' end);

    perform set_config('request.jwt.claims',
      json_build_object('sub', v_prof, 'role', 'authenticated')::text, true);
    update public.month_closures
       set status = 'approved', pontos_identificados = 'P', plano_de_acoes = 'A'
     where user_id = v_user and month = v_mes;

    perform set_config('request.jwt.claims',
      json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
    v_out := public.month_report(v_user, v_mes);
    r := r || ('cliente le os blocos 6 e 8=' ||
      case when v_out->>'pontos_identificados' = 'P'
            and v_out->>'plano_de_acoes' = 'A' then 'PASSOU' else 'FALHA' end);

    begin
      update public.month_closures set pontos_identificados = 'FORJADO'
       where user_id = v_user and month = v_mes;
      r := r || 'cliente nao reescreve o parecer=FALHA'::text;
    exception when insufficient_privilege then
      r := r || 'cliente nao reescreve o parecer=PASSOU'::text;
    end;

    begin
      update public.month_closures set month = '2020-02-01'
       where user_id = v_user and month = v_mes;
      r := r || 'cliente nao move o fechamento de mes=FALHA'::text;
    exception when insufficient_privilege then
      r := r || 'cliente nao move o fechamento de mes=PASSOU'::text;
    end;

    raise exception 'desfaz' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;

  r := r || ('nada sobrou no banco=' || case when exists (
    select 1 from public.month_closures where user_id = v_user and month = v_mes)
    then 'FALHA' else 'PASSOU' end);
  foreach linha in array r loop
    return query select split_part(linha, '=', 1), split_part(linha, '=', 2);
  end loop;
end $$;

select * from pg_temp.parecer();
