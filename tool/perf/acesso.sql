-- O que cada pessoa vê e consegue mudar, tabela por tabela. Rodar antes e depois
-- da troca das regras e comparar: as duas saídas têm de ser iguais. Nada fica
-- gravado.
\set ON_ERROR_STOP 1
begin;
update public.users set role = 'admin' where email = 'novo@local.test';
create temp table pessoas as
  select 'cliente' quem, id from auth.users where email = 'perf@local.test'
  union all select 'profissional', id from auth.users where email = 'pro@local.test'
  union all select 'cliente do profissional', id from auth.users where email = 'cliente1@local.test'
  union all select 'admin', id from auth.users where email = 'novo@local.test'
  union all select 'estranho', id from auth.users where email = 'diagnostico@local.test'
  union all select 'sem sessão', null;
create temp table resultado(tabela text, quem text, o_que text, valor text);
grant all on pessoas, resultado to public;

do $$
declare
  t text; p record; dono record; col text; n bigint; h text; cols text; linha jsonb; nova jsonb; chave text;
begin
  for t in select relname from pg_class where relnamespace = 'public'::regnamespace
           and relkind = 'r' and relrowsecurity order by 1 loop
    select attname into chave from pg_index i join pg_attribute a on a.attrelid = i.indrelid
      and a.attnum = i.indkey[0] where i.indrelid = ('public.' || t)::regclass and i.indisprimary;
    execute format('select to_jsonb(x) from public.%I x limit 1', t) into linha;
    for p in select * from pessoas loop
      perform set_config('request.jwt.claims', case when p.id is null then '{"role":"anon"}'
        else json_build_object('sub', p.id, 'role', 'authenticated')::text end, true);
      -- ver
      begin
        execute format('set local role %I', case when p.id is null then 'anon' else 'authenticated' end);
        execute format('select count(*) || '' '' || coalesce(md5(string_agg(x::text, ''|'' order by x::text)), '''') from public.%I x', t) into h;
      exception when others then h := sqlstate; end;
      reset role;
      insert into resultado values (t, p.quem, 'vê', h);
      -- mudar e apagar: conta as linhas e volta atrás
      foreach col in array array['muda', 'apaga'] loop
        begin
          execute format('set local role %I', case when p.id is null then 'anon' else 'authenticated' end);
          execute format(case col when 'muda' then 'update public.%I set %I = %2$I' else 'delete from public.%I' end, t, chave);
          get diagnostics n = row_count;
          raise exception using errcode = 'ZZ000', message = n::text;
        exception when sqlstate 'ZZ000' then h := sqlerrm; when others then h := sqlstate; end;
        reset role;
        insert into resultado values (t, p.quem, col, h);
      end loop;
      -- criar em nome de cada um
      if linha is not null then
        for dono in select * from pessoas where id is not null loop
          foreach col in array array['user_id', 'client_id', 'professional_id', 'created_by', 'id'] loop
            continue when not linha ? col or (col = 'id' and t <> 'users');
            nova := linha || jsonb_build_object(col, dono.id)
              || case when linha ? 'id' and t <> 'users' then jsonb_build_object('id', gen_random_uuid()) else '{}' end;
            -- quem recomenda ou anota é sempre o da sessão, para a outra metade da regra contar
            if col = 'client_id' and linha ? 'professional_id' and p.id is not null then
              nova := nova || jsonb_build_object('professional_id', p.id);
            end if;
            begin
              execute format('set local role %I', case when p.id is null then 'anon' else 'authenticated' end);
              execute format('insert into public.%I select (jsonb_populate_record(null::public.%1$I, $1)).*', t) using nova;
              raise exception using errcode = 'ZZ000', message = 'passa';
            exception when sqlstate 'ZZ000' then h := 'passa';
              -- a regra é conferida antes da chave repetida e do que falta
              when unique_violation or foreign_key_violation or check_violation or not_null_violation then h := 'passa na regra';
              when others then h := sqlstate; end;
            reset role;
            insert into resultado values (t, p.quem, 'cria com ' || col || ' de ' || dono.quem, h);
          end loop;
        end loop;
      end if;
    end loop;
  end loop;
end $$;
select * from resultado order by 1, 2, 3;
rollback;
