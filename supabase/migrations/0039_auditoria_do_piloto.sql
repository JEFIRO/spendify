-- AGUARDANDO REVISÃO: não aplicar em produção antes do aval do responsável.
-- Validada só em PostgreSQL local (supabase/tests/0019_auditoria_do_piloto.sql).
--
-- Auditoria de uso e diagnóstico do piloto. Catálogo de campos, base legal e
-- textos: docs/AUDITORIA_TELEMETRIA.md. Consultas: docs/ANALITICO.md.
--
-- Três ideias sustentam o arquivo:
--
-- 1. O evento não sabe de quem é. Ele leva um pseudônimo sorteado; a ligação
--    com a conta mora em `diagnostico.identidades`, que o app não enxerga.
--    Apagar essa linha apaga tudo da pessoa, por cascade.
-- 2. O app só acrescenta e só lê o que é dele, e só com o termo aceito.
-- 3. Quem investiga usa as funções de `diagnostico`, que exigem nome e motivo
--    e anotam o acesso. O schema não é exposto pela API.
--
-- Sem partição mensal: um piloto de dezenas de pessoas gera alguns milhares de
-- linhas por dia, e a retenção de 90 dias mantém a tabela pequena. Se passar de
-- uns 10 milhões de linhas, vale particionar por ts_utc.

create schema if not exists diagnostico;
revoke all on schema diagnostico from public, anon, authenticated;
grant usage on schema diagnostico to service_role;

-- ───────────────────────────────────────────────────────────── consentimento

alter table public.consents drop constraint if exists consents_tipo_check;
alter table public.consents add constraint consents_tipo_check
  check (tipo in ('privacidade','uso_profissional','audio','piloto_diagnostico'));

create table diagnostico.identidades (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  pseudo_id uuid not null unique default gen_random_uuid(),
  criado_em timestamptz not null default now()
);
alter table diagnostico.identidades enable row level security;

create or replace function public.meu_pseudonimo()
returns uuid
language sql stable security definer set search_path = ''
as $$
  select pseudo_id from diagnostico.identidades where user_id = auth.uid()
$$;

create or replace function public.participo_do_piloto()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.consents
    where user_id = auth.uid() and tipo = 'piloto_diagnostico'
      and revogado_em is null)
$$;

-- `p_em` é a hora do toque no aparelho, que pode ter ficado sem rede. Relógio
-- adiantado não registra aceite no futuro.
create or replace function public.responder_termo_do_piloto(
  p_aceita boolean, p_versao text, p_em timestamptz default now()
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  u uuid := auth.uid();
  quando timestamptz := least(coalesce(p_em, now()), now());
begin
  if u is null then
    raise exception 'Sem sessão.' using errcode = '42501';
  end if;
  if p_versao is null or p_versao !~ '^[0-9-]{1,20}$' then
    raise exception 'Versão do termo inválida.' using errcode = '22023';
  end if;

  -- Reenvio da mesma resposta: nada a fazer.
  if p_aceita and exists (
    select 1 from public.consents
    where user_id = u and tipo = 'piloto_diagnostico'
      and versao = p_versao and revogado_em is null) then
    return;
  end if;

  update public.consents
     set revogado_em = greatest(quando, aceito_em)
   where user_id = u and tipo = 'piloto_diagnostico' and revogado_em is null;

  if p_aceita then
    insert into public.consents(user_id, tipo, versao, aceito_em)
    values (u, 'piloto_diagnostico', p_versao, quando);
    insert into diagnostico.identidades(user_id) values (u)
    on conflict (user_id) do nothing;
  end if;
end;
$$;

-- ─────────────────────────────────────────────────────────────── eventos

create table public.audit_events (
  id              uuid primary key,
  ts_utc          timestamptz not null,
  tz_offset       smallint check (tz_offset between -900 and 900),
  user_pseudo_id  uuid not null
                  references diagnostico.identidades(pseudo_id) on delete cascade,
  session_id      uuid not null,
  installation_id uuid not null,
  app_version     text check (app_version ~ '^[0-9A-Za-z.+-]{1,30}$'),
  build           text check (build ~ '^[0-9A-Za-z.]{1,20}$'),
  event_type      text not null check (event_type in (
    'sessao_inicio','sessao_fim','encerramento_anormal','tela','acao',
    'requisicao','erro','travamento','importacao','exportacao','permissao',
    'sincronizacao','alerta','plano','relato')),
  severity        text not null default 'info'
                  check (severity in ('info','warn','error','fatal')),
  screen          text check (screen ~ '^[A-Za-z0-9_]{1,60}$'),
  action          text check (action ~ '^[a-z_]{1,60}$'),
  duration_ms     integer check (duration_ms >= 0),
  success         boolean,
  error_code      text check (error_code ~ '^[A-Za-z0-9_]{1,60}$'),
  correlation_id  uuid,
  device_model    text check (length(device_model) <= 60),
  os_version      text check (length(os_version) <= 40),
  network_type    text check (network_type in
                    ('wifi','movel','offline','outra','desconhecida')),
  payload         jsonb not null default '{}'::jsonb,
  -- O relógio do aparelho pode estar errado; este é o do servidor.
  recebido_em     timestamptz not null default now()
);

create index audit_events_usuario_idx    on public.audit_events (user_pseudo_id, ts_utc);
create index audit_events_sessao_idx     on public.audit_events (session_id, ts_utc);
create index audit_events_tipo_idx       on public.audit_events (event_type, ts_utc);
create index audit_events_severidade_idx on public.audit_events (severity, ts_utc);
create index audit_events_recebido_idx   on public.audit_events (recebido_em);

-- A segunda barreira. O aparelho já limpa tudo (lib/auditoria/redactor.dart);
-- aqui um app adulterado, ou uma versão com defeito, também não consegue gravar
-- um campo fora da lista. Um teste do app confere que as duas listas batem.
create table diagnostico.campos (
  campo   text primary key,
  formato text not null check (formato in
    ('numero','booleano','nome','uuid','mensagem','pilha','trilha'))
);
insert into diagnostico.campos(campo, formato) values
  ('inicio','nome'), ('idioma','nome'), ('tema','nome'), ('plano','nome'),
  ('memoria_mb','numero'),
  ('origem','nome'), ('primeiro_quadro_ms','numero'), ('conteudo_ms','numero'),
  ('completo_ms','numero'), ('requisicoes','numero'), ('retorno','booleano'),
  ('interrompida','booleano'), ('quadros','numero'), ('quadros_lentos','numero'),
  ('pior_quadro_ms','numero'), ('construcao_ms','numero'), ('desenho_ms','numero'),
  ('entidade_id','uuid'), ('relato_id','uuid'), ('otimista','booleano'),
  ('rollback','booleano'), ('desfazer','booleano'), ('faixa_valor','nome'),
  ('alvo','nome'), ('metodo','nome'), ('status','numero'), ('bytes','numero'),
  ('tentativa','numero'),
  ('erro_tipo','nome'), ('mensagem','mensagem'), ('pilha','pilha'),
  ('trilha','trilha'), ('repeticoes','numero'),
  ('fonte','nome'), ('linhas','numero'), ('linhas_com_erro','numero'),
  ('erros_data','numero'), ('erros_valor','numero'), ('recebidas','numero'),
  ('processadas','numero'), ('ignoradas_antigas','numero'),
  ('ignoradas_repetidas','numero'), ('ignoradas_nao_financeiras','numero'),
  ('sem_lancamento','numero'), ('motivo','nome'),
  ('permissao','nome'), ('estado','nome'), ('alerta','nome'),
  ('agendados','numero'), ('fila','numero'), ('falhas','numero'),
  ('tamanho_kb','numero');
alter table diagnostico.campos enable row level security;

create or replace function diagnostico.valor_serve(p_formato text, v jsonb)
returns boolean
language sql immutable set search_path = ''
as $$
  select case p_formato
    when 'numero'   then jsonb_typeof(v) = 'number'
    when 'booleano' then jsonb_typeof(v) = 'boolean'
    when 'nome'     then jsonb_typeof(v) = 'string' and v #>> '{}' ~ '^[\w/+-]{1,60}$'
    when 'uuid'     then jsonb_typeof(v) = 'string'
      and v #>> '{}' ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    when 'mensagem' then jsonb_typeof(v) = 'string' and v #>> '{}' ~ '^[a-z#▢ -]+$'
      and length(v #>> '{}') <= 600
    when 'pilha'    then jsonb_typeof(v) = 'array' and jsonb_array_length(v) <= 30
      and not exists (
        select 1 from jsonb_array_elements_text(v) q(linha)
        where linha !~ '^#[0-9]+\s+[\w.<>$ ]{1,120} \((package|dart):[\w/.-]+(:[0-9]+){0,2}\)$')
    else false end
$$;

create or replace function diagnostico.limpar_trilha(p jsonb)
returns jsonb
language sql immutable set search_path = ''
as $$
  select case when jsonb_typeof(p) = 'array' then (
    select jsonb_agg(passo order by n) from (
      select n, (
        select jsonb_object_agg(c.key, c.value)
        from jsonb_each(case jsonb_typeof(e) when 'object' then e else '{}' end) c
        where case c.key
          when 'ms' then diagnostico.valor_serve('numero', c.value)
          when 'ok' then diagnostico.valor_serve('booleano', c.value)
          else c.key in ('tipo','tela','acao','alvo')
               and diagnostico.valor_serve('nome', c.value) end) as passo
      from jsonb_array_elements(p) with ordinality x(e, n) where n <= 50) t
    where passo is not null) end
$$;

create or replace function diagnostico.limpar(p jsonb)
returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_object_agg(e.key,
           case c.formato when 'trilha' then diagnostico.limpar_trilha(e.value)
                          else e.value end), '{}'::jsonb)
  from jsonb_each(case jsonb_typeof(p) when 'object' then p else '{}' end) e
  join diagnostico.campos c on c.campo = e.key
  where case c.formato
    when 'trilha' then diagnostico.limpar_trilha(e.value) is not null
    else diagnostico.valor_serve(c.formato, e.value) end
$$;

create or replace function diagnostico.antes_de_gravar()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  new.payload := diagnostico.limpar(new.payload);
  new.device_model := regexp_replace(new.device_model, '[^\w .()+-]', '', 'g');
  new.os_version   := regexp_replace(new.os_version,   '[^\w .()+-]', '', 'g');
  new.recebido_em := now();
  return new;
end;
$$;
create trigger limpar_evento before insert on public.audit_events
  for each row execute function diagnostico.antes_de_gravar();

-- Só acrescenta. Duas saídas: a retenção e o pedido de exclusão, em que a
-- identidade já não existe quando o cascade chega aqui.
create or replace function diagnostico.so_acrescenta()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and (
       current_setting('diagnostico.retencao', true) = 'sim'
       or not exists (select 1 from diagnostico.identidades
                      where pseudo_id = old.user_pseudo_id)) then
    return old;
  end if;
  raise exception 'Registro de auditoria não se altera nem se apaga.'
    using errcode = '42501';
end;
$$;
create trigger so_acrescenta before update or delete on public.audit_events
  for each row execute function diagnostico.so_acrescenta();

alter table public.audit_events enable row level security;
revoke all on public.audit_events from public, anon, authenticated, service_role;
grant select, insert on public.audit_events to authenticated;

create policy evento_proprio_insere on public.audit_events
  for insert to authenticated
  with check (user_pseudo_id = (select public.meu_pseudonimo())
              and (select public.participo_do_piloto()));
create policy evento_proprio_le on public.audit_events
  for select to authenticated
  using (user_pseudo_id = (select public.meu_pseudonimo()));

-- Um lote. O id nasce no aparelho: reenviar não duplica. Roda com o papel de
-- quem chama, então a política acima é quem decide.
create or replace function public.registrar_eventos(p_contexto jsonb, p_eventos jsonb)
returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
  eu uuid := public.meu_pseudonimo();
  n integer;
begin
  if eu is null or not public.participo_do_piloto() then
    raise exception 'Termo do piloto não aceito.' using errcode = '42501';
  end if;
  if jsonb_typeof(p_eventos) is distinct from 'array'
     or jsonb_array_length(p_eventos) > 500 then
    raise exception 'Lote inválido.' using errcode = '22023';
  end if;

  insert into public.audit_events(
    id, ts_utc, tz_offset, user_pseudo_id, session_id, installation_id,
    app_version, build, event_type, severity, screen, action, duration_ms,
    success, error_code, correlation_id, device_model, os_version,
    network_type, payload)
  select (e->>'id')::uuid, (e->>'ts')::timestamptz,
         (p_contexto->>'fuso')::smallint, eu,
         coalesce(e->>'sessao', p_contexto->>'sessao')::uuid,
         (p_contexto->>'instalacao')::uuid,
         p_contexto->>'versao', p_contexto->>'build',
         e->>'tipo', coalesce(e->>'sev', 'info'), e->>'tela', e->>'acao',
         (e->>'ms')::integer, (e->>'ok')::boolean, e->>'erro',
         (e->>'cor')::uuid, p_contexto->>'modelo', p_contexto->>'sistema',
         e->>'rede', coalesce(e->'p', '{}'::jsonb)
  from jsonb_array_elements(p_eventos) e
  on conflict (id) do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- ─────────────────────────────────────────────────────── problemas relatados

create table public.bug_reports (
  id              uuid primary key,
  ts_utc          timestamptz not null,
  recebido_em     timestamptz not null default now(),
  user_pseudo_id  uuid not null
                  references diagnostico.identidades(pseudo_id) on delete cascade,
  categoria       text not null
                  check (categoria in ('erro','travou','lento','visual','outro')),
  descricao       text not null check (length(descricao) between 1 and 1000),
  session_id      uuid,
  installation_id uuid,
  app_version     text check (length(app_version) <= 30),
  build           text check (length(build) <= 20),
  screen          text check (screen ~ '^[A-Za-z0-9_]{1,60}$'),
  device_model    text check (length(device_model) <= 60),
  os_version      text check (length(os_version) <= 40),
  network_type    text check (length(network_type) <= 20),
  trilha          jsonb
);
create index bug_reports_usuario_idx on public.bug_reports (user_pseudo_id, ts_utc);

-- Separada para a lista de relatos não carregar imagens.
create table public.bug_report_anexos (
  relato_id uuid primary key references public.bug_reports(id) on delete cascade,
  imagem    bytea not null check (octet_length(imagem) <= 2 * 1024 * 1024)
);

alter table public.bug_reports enable row level security;
alter table public.bug_report_anexos enable row level security;
revoke all on public.bug_reports, public.bug_report_anexos
  from public, anon, authenticated, service_role;
grant select on public.bug_reports, public.bug_report_anexos to authenticated;
create policy relato_proprio_le on public.bug_reports
  for select to authenticated
  using (user_pseudo_id = (select public.meu_pseudonimo()));
create policy anexo_proprio_le on public.bug_report_anexos
  for select to authenticated
  using (exists (select 1 from public.bug_reports b where b.id = relato_id));

-- Não exige o termo: o cliente revisou este envio, um por um.
create or replace function public.enviar_relato(p_relato jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  u uuid := auth.uid();
  eu uuid;
  novo uuid := (p_relato->>'id')::uuid;
begin
  if u is null then
    raise exception 'Sem sessão.' using errcode = '42501';
  end if;
  insert into diagnostico.identidades(user_id) values (u)
  on conflict (user_id) do nothing;
  eu := public.meu_pseudonimo();

  if exists (select 1 from public.bug_reports where id = novo) then
    return;
  end if;
  if (select count(*) from public.bug_reports
      where user_pseudo_id = eu and recebido_em > now() - interval '1 day') >= 20 then
    raise exception 'Muitos relatos hoje.' using errcode = 'P0001';
  end if;

  insert into public.bug_reports(
    id, ts_utc, user_pseudo_id, categoria, descricao, session_id,
    installation_id, app_version, build, screen, device_model, os_version,
    network_type, trilha)
  values (
    novo, (p_relato->>'em')::timestamptz, eu, p_relato->>'categoria',
    p_relato->>'descricao', (p_relato->>'sessao')::uuid,
    (p_relato->>'instalacao')::uuid, p_relato->>'versao', p_relato->>'build',
    p_relato->>'tela', p_relato->>'modelo', p_relato->>'sistema',
    p_relato->>'rede', diagnostico.limpar_trilha(p_relato->'trilha'));

  if p_relato ? 'imagem' then
    insert into public.bug_report_anexos(relato_id, imagem)
    values (novo, decode(p_relato->>'imagem', 'base64'));
  end if;
end;
$$;

-- ───────────────────────────────────────────────── "Meus dados de diagnóstico"

create or replace function public.resumo_dos_meus_diagnosticos()
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with t as (
    select event_type, count(*) n, min(ts_utc) de, max(ts_utc) ate
    from public.audit_events
    where user_pseudo_id = (select public.meu_pseudonimo())
    group by event_type)
  select jsonb_build_object(
    'total',    coalesce(sum(n), 0),
    'primeiro', min(de),
    'ultimo',   max(ate),
    'por_tipo', coalesce(jsonb_object_agg(event_type, n)
                         filter (where event_type is not null), '{}'::jsonb),
    'relatos',  (select count(*) from public.bug_reports
                 where user_pseudo_id = (select public.meu_pseudonimo())))
  from t
$$;

create or replace function public.apagar_meus_diagnosticos()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Sem sessão.' using errcode = '42501';
  end if;
  delete from diagnostico.identidades where user_id = auth.uid();
  -- Quem continua participando recomeça com outro pseudônimo.
  if public.participo_do_piloto() then
    insert into diagnostico.identidades(user_id) values (auth.uid());
  end if;
end;
$$;

-- A exportação geral ganha o resumo e os relatos. Os eventos, que são muitos,
-- saem página a página pela tela "Meus dados de diagnóstico".
create or replace function public.export_my_data()
returns jsonb
language sql stable security invoker set search_path = public
as $$
  select jsonb_build_object(
    'gerado_em',     now(),
    'movimentacoes', coalesce((select jsonb_agg(to_jsonb(t)) from public.transactions t where t.user_id = auth.uid()), '[]'::jsonb),
    'contas',        coalesce((select jsonb_agg(to_jsonb(a)) from public.accounts a where a.user_id = auth.uid()), '[]'::jsonb),
    'cartoes',       coalesce((select jsonb_agg(to_jsonb(c)) from public.cards c where c.user_id = auth.uid()), '[]'::jsonb),
    'dividas',       coalesce((select jsonb_agg(to_jsonb(d)) from public.debts d where d.user_id = auth.uid()), '[]'::jsonb),
    'recorrencias',  coalesce((select jsonb_agg(to_jsonb(r)) from public.recurrences r where r.user_id = auth.uid()), '[]'::jsonb),
    'fechamentos',   coalesce((select jsonb_agg(to_jsonb(m)) from public.month_closures m where m.user_id = auth.uid()), '[]'::jsonb),
    'consentimentos',coalesce((select jsonb_agg(to_jsonb(k)) from public.consents k where k.user_id = auth.uid()), '[]'::jsonb),
    'diagnostico',   public.resumo_dos_meus_diagnosticos(),
    'problemas_relatados', coalesce((select jsonb_agg(to_jsonb(b)) from public.bug_reports b where b.user_pseudo_id = public.meu_pseudonimo()), '[]'::jsonb)
  );
$$;

-- ─────────────────────────────────────────────── acesso de quem desenvolve

create table diagnostico.acessos (
  id        bigint generated always as identity primary key,
  em        timestamptz not null default now(),
  quem      text not null,
  papel     text not null default session_user,
  consulta  text not null,
  motivo    text not null,
  -- Nulo quando a consulta não apontou ninguém. Sem chave estrangeira: o
  -- registro do acesso sobrevive ao pedido de exclusão, já sem ligação com a
  -- pessoa.
  pseudo_id uuid
);
alter table diagnostico.acessos enable row level security;

create or replace function diagnostico.anotar_acesso(
  p_quem text, p_motivo text, p_consulta text, p_pseudos uuid[]
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if length(trim(coalesce(p_quem, ''))) < 3
     or length(trim(coalesce(p_motivo, ''))) < 5 then
    raise exception 'Informe quem consulta e o motivo.' using errcode = '22023';
  end if;
  insert into diagnostico.acessos(quem, consulta, motivo, pseudo_id)
  select trim(p_quem), p_consulta, trim(p_motivo), p
  from unnest(case when cardinality(p_pseudos) > 0
                   then p_pseudos else array[null::uuid] end) p;
end;
$$;

create or replace function diagnostico.so_anota()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'O registro de acessos não se altera.' using errcode = '42501';
end;
$$;
create trigger so_anota before update or delete on diagnostico.acessos
  for each row execute function diagnostico.so_anota();

-- Para atender quem pediu ajuda e informou o e-mail.
create or replace function diagnostico.pseudonimo_de(
  p_email text, p_quem text, p_motivo text
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare p uuid;
begin
  select i.pseudo_id into p
  from diagnostico.identidades i join auth.users u on u.id = i.user_id
  where lower(u.email) = lower(trim(p_email));
  perform diagnostico.anotar_acesso(p_quem, p_motivo, 'pseudonimo_de',
    array_remove(array[p], null));
  return p;
end;
$$;

create type diagnostico.passo as (
  ts_utc timestamptz, session_id uuid, event_type text, severity text,
  screen text, action text, duration_ms integer, success boolean,
  error_code text, correlation_id uuid, network_type text, app_version text,
  device_model text, payload jsonb);

create or replace function diagnostico.session_timeline(
  p_sessao uuid, p_quem text, p_motivo text
) returns setof diagnostico.passo
language plpgsql security definer set search_path = ''
as $$
begin
  perform diagnostico.anotar_acesso(p_quem, p_motivo, 'session_timeline', array(
    select distinct user_pseudo_id from public.audit_events where session_id = p_sessao));
  return query
    select e.ts_utc, e.session_id, e.event_type, e.severity, e.screen, e.action,
           e.duration_ms, e.success, e.error_code, e.correlation_id,
           e.network_type, e.app_version, e.device_model, e.payload
    from public.audit_events e where e.session_id = p_sessao
    order by e.ts_utc, e.id;
end;
$$;

create or replace function diagnostico.user_timeline(
  p_pseudo uuid, p_de timestamptz, p_ate timestamptz, p_quem text, p_motivo text
) returns setof diagnostico.passo
language plpgsql security definer set search_path = ''
as $$
begin
  perform diagnostico.anotar_acesso(p_quem, p_motivo, 'user_timeline', array[p_pseudo]);
  return query
    select e.ts_utc, e.session_id, e.event_type, e.severity, e.screen, e.action,
           e.duration_ms, e.success, e.error_code, e.correlation_id,
           e.network_type, e.app_version, e.device_model, e.payload
    from public.audit_events e
    where e.user_pseudo_id = p_pseudo and e.ts_utc >= p_de and e.ts_utc < p_ate
    order by e.ts_utc, e.id;
end;
$$;

create or replace function diagnostico.bugs_reportados(
  p_desde timestamptz, p_quem text, p_motivo text
) returns table (
  id uuid, ts_utc timestamptz, categoria text, descricao text, screen text,
  app_version text, build text, device_model text, os_version text,
  network_type text, session_id uuid, user_pseudo_id uuid,
  erros_na_sessao bigint, tem_imagem boolean, trilha jsonb)
language plpgsql security definer set search_path = ''
as $$
begin
  perform diagnostico.anotar_acesso(p_quem, p_motivo, 'bugs_reportados', array(
    select distinct b.user_pseudo_id from public.bug_reports b where b.ts_utc >= p_desde));
  return query
    select b.id, b.ts_utc, b.categoria, b.descricao, b.screen, b.app_version,
           b.build, b.device_model, b.os_version, b.network_type, b.session_id,
           b.user_pseudo_id,
           (select count(*) from public.audit_events e
             where e.session_id = b.session_id and e.severity in ('error','fatal')),
           exists (select 1 from public.bug_report_anexos a where a.relato_id = b.id),
           b.trilha
    from public.bug_reports b where b.ts_utc >= p_desde
    order by b.ts_utc desc;
end;
$$;

create or replace function diagnostico.usuarios_com_mais_falhas(
  p_dias integer, p_quem text, p_motivo text
) returns table (
  user_pseudo_id uuid, erros bigint, fatais bigint, acoes_com_falha bigint,
  acoes bigint, ultima_versao text, aparelho text, ultimo_uso timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
  perform diagnostico.anotar_acesso(p_quem, p_motivo, 'usuarios_com_mais_falhas', array(
    select distinct e.user_pseudo_id from public.audit_events e
    where e.ts_utc >= now() - make_interval(days => p_dias)
      and (e.severity in ('error','fatal') or (e.event_type = 'acao' and not e.success))));
  return query
    select e.user_pseudo_id,
           count(*) filter (where e.event_type = 'erro'),
           count(*) filter (where e.severity = 'fatal'),
           count(*) filter (where e.event_type = 'acao' and not e.success),
           count(*) filter (where e.event_type = 'acao'),
           (array_agg(e.app_version order by e.ts_utc desc))[1],
           (array_agg(e.device_model order by e.ts_utc desc))[1],
           max(e.ts_utc)
    from public.audit_events e
    where e.ts_utc >= now() - make_interval(days => p_dias)
    group by e.user_pseudo_id
    having bool_or(e.severity in ('error','fatal')
                   or (e.event_type = 'acao' and not e.success))
    order by 3 desc, 2 desc, 4 desc;
end;
$$;

-- ──────────────────────────────────────────────── indicadores, sem pessoas

create view diagnostico.tempo_por_tela as
select screen, app_version, build, device_model,
       count(*) as aberturas,
       percentile_cont(0.5)  within group (order by (payload->>'conteudo_ms')::numeric) as conteudo_p50,
       percentile_cont(0.95) within group (order by (payload->>'conteudo_ms')::numeric) as conteudo_p95,
       percentile_cont(0.5)  within group (order by (payload->>'completo_ms')::numeric) as completo_p50,
       percentile_cont(0.95) within group (order by (payload->>'completo_ms')::numeric) as completo_p95,
       percentile_cont(0.5)  within group (order by duration_ms) as permanencia_p50,
       round(avg((payload->>'requisicoes')::numeric), 1) as requisicoes_media,
       round(100.0 * sum((payload->>'quadros_lentos')::numeric)
             / nullif(sum((payload->>'quadros')::numeric), 0), 1) as pct_quadros_lentos
from public.audit_events
where event_type = 'tela' and not payload ? 'retorno'
group by screen, app_version, build, device_model;

create view diagnostico.erros as
select payload->>'erro_tipo' as erro_tipo, error_code, screen, action,
       app_version, build, device_model,
       payload->'pilha'->>0 as primeira_linha,
       max(payload->>'mensagem') as mensagem,
       sum(1 + coalesce((payload->>'repeticoes')::numeric, 0)) as vezes,
       count(distinct user_pseudo_id) as pessoas,
       min(ts_utc) as primeiro, max(ts_utc) as ultimo
from public.audit_events
where event_type = 'erro'
group by 1, 2, 3, 4, 5, 6, 7, 8;

create view diagnostico.acoes_lentas as
select action, screen, app_version, device_model,
       count(*) as vezes,
       percentile_cont(0.5)  within group (order by duration_ms) as p50,
       percentile_cont(0.95) within group (order by duration_ms) as p95,
       max(duration_ms) as pior
from public.audit_events
where event_type = 'acao' and duration_ms is not null
group by action, screen, app_version, device_model;

-- A importação de CSV e SMS tem dois tempos: ler (evento 'importacao') e
-- gravar (a ação). O áudio só tem o primeiro.
create view diagnostico.falha_por_fluxo as
select fluxo, app_version, count(*) as tentativas,
       count(*) filter (where not success) as falhas,
       round(100.0 * count(*) filter (where not success) / count(*), 1) as pct_falha,
       count(*) filter (where payload ? 'rollback') as voltaram_atras,
       count(*) filter (where payload ? 'desfazer') as desfeitas
from (
  select case
           when event_type = 'importacao' then 'ler_' || (payload->>'fonte')
           when action in ('salvar_despesa','salvar_receita','salvar_lancamento') then 'salvar'
           else action end as fluxo,
         app_version, success, payload
  from public.audit_events
  where success is not null and event_type in ('importacao','acao')) f
where fluxo is not null
group by fluxo, app_version;

-- Só de quem aceitou o termo. O cadastro vem da conta; os outros passos, dos
-- eventos.
create view diagnostico.funil_do_primeiro_uso as
with p as (
  select i.pseudo_id, u.created_at as cadastro,
         min(e.ts_utc) filter (where e.action = 'criar_conta_bancaria' and e.success) as conta,
         min(e.ts_utc) filter (where e.action in
           ('salvar_despesa','salvar_receita','salvar_lancamento','importar_csv','importar_sms')
           and e.success) as lancamento
  from diagnostico.identidades i
  join auth.users u on u.id = i.user_id
  left join public.audit_events e on e.user_pseudo_id = i.pseudo_id and e.event_type = 'acao'
  group by i.pseudo_id, u.created_at)
select count(*) as cadastro,
       count(conta) as primeira_conta,
       count(lancamento) as primeiro_lancamento,
       percentile_cont(0.5) within group (order by extract(epoch from conta - cadastro) / 60)
         as minutos_ate_a_conta_p50,
       percentile_cont(0.5) within group (order by extract(epoch from lancamento - cadastro) / 60)
         as minutos_ate_o_lancamento_p50
from p;

-- Cada versão contra a anterior que teve uso. Menos de 20 medidas não diz nada.
create view diagnostico.regressoes as
with m as (
  select app_version, build, event_type,
         case event_type when 'tela' then screen else action end as item,
         count(*) as n, min(ts_utc) as desde,
         percentile_cont(0.95) within group (order by
           case event_type when 'tela' then (payload->>'completo_ms')::numeric
                           else duration_ms end) as p95,
         100.0 * count(*) filter (where not success) / count(*) as pct_falha
  from public.audit_events
  where event_type in ('tela','acao') and not payload ? 'retorno'
  group by 1, 2, 3, 4 having count(*) >= 20),
c as (
  select m.*, lag(app_version) over w as antes, lag(p95) over w as p95_antes,
         lag(pct_falha) over w as pct_falha_antes
  from m window w as (partition by event_type, item order by desde))
select event_type, item, antes as versao_anterior, app_version, build, n,
       round(p95_antes::numeric) as p95_antes, round(p95::numeric) as p95_agora,
       round((100 * (p95 / nullif(p95_antes, 0) - 1))::numeric) as pct_mais_lento,
       round(pct_falha_antes, 1) as pct_falha_antes, round(pct_falha, 1) as pct_falha_agora
from c
where antes is not null
  and (p95 > 1.2 * p95_antes or pct_falha > pct_falha_antes + 5);

create view diagnostico.painel_do_dia as
select (ts_utc at time zone 'America/Sao_Paulo')::date as dia,
       count(distinct user_pseudo_id) as pessoas,
       count(distinct session_id) as sessoes,
       count(*) filter (where event_type = 'acao') as acoes,
       round(100.0 * count(*) filter (where event_type = 'acao' and not success)
             / nullif(count(*) filter (where event_type = 'acao'), 0), 1) as pct_acoes_com_falha,
       count(*) filter (where event_type = 'erro') as erros,
       count(*) filter (where event_type = 'travamento') as travamentos,
       count(*) filter (where severity = 'fatal') as fatais,
       percentile_cont(0.95) within group (order by
         case when event_type = 'tela' then (payload->>'completo_ms')::numeric end) as tela_completa_p95
from public.audit_events
group by 1;

-- Alerta de severidade fatal: uma linha por ocorrência, até alguém marcar como
-- vista. Um Database Webhook do Supabase nesta tabela transforma em aviso.
create table diagnostico.alertas_fatais (
  evento_id  uuid primary key references public.audit_events(id) on delete cascade,
  criado_em  timestamptz not null default now(),
  visto_em   timestamptz,
  visto_por  text
);
alter table diagnostico.alertas_fatais enable row level security;

create or replace function diagnostico.alertar_fatal()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into diagnostico.alertas_fatais(evento_id) values (new.id);
  return null;
end;
$$;
create trigger alertar_fatal after insert on public.audit_events
  for each row when (new.severity = 'fatal')
  execute function diagnostico.alertar_fatal();

create view diagnostico.fatais_abertos as
select a.evento_id, e.ts_utc, e.event_type, e.screen, e.action, e.app_version,
       e.build, e.device_model, e.os_version, e.session_id,
       e.payload->>'memoria_mb' as memoria_mb
from diagnostico.alertas_fatais a join public.audit_events e on e.id = a.evento_id
where a.visto_em is null;

-- ──────────────────────────────────────────────────────────────── retenção

create table diagnostico.agregado_mensal (
  mes         date not null,
  app_version text not null,
  event_type  text not null,
  item        text not null,
  vezes       bigint not null,
  falhas      bigint not null,
  p50_ms      numeric,
  p95_ms      numeric,
  primary key (mes, app_version, event_type, item)
);
alter table diagnostico.agregado_mensal enable row level security;

-- Uma vez por dia. O mês é somado quando fecha, enquanto ainda está inteiro
-- dentro dos 90 dias. Grupo com menos de 3 pessoas não entra: com uma ou duas,
-- o total diria de quem é.
create or replace function diagnostico.aplicar_retencao(p_agora timestamptz default now())
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  corte timestamptz := p_agora - interval '90 days';
  n bigint;
begin
  insert into diagnostico.agregado_mensal
    select date_trunc('month', ts_utc at time zone 'UTC')::date,
           coalesce(app_version, '?'), event_type,
           coalesce(action, screen, '?'), count(*),
           count(*) filter (where not success),
           percentile_cont(0.5) within group (order by duration_ms),
           percentile_cont(0.95) within group (order by duration_ms)
    from public.audit_events
    where ts_utc < date_trunc('month', p_agora at time zone 'UTC') at time zone 'UTC'
    group by 1, 2, 3, 4
    having count(distinct user_pseudo_id) >= 3
       and date_trunc('month', min(ts_utc) at time zone 'UTC') at time zone 'UTC' >= corte
  on conflict (mes, app_version, event_type, item) do update
    set vezes = excluded.vezes, falhas = excluded.falhas,
        p50_ms = excluded.p50_ms, p95_ms = excluded.p95_ms;

  perform set_config('diagnostico.retencao', 'sim', true);
  -- As duas datas: relógio atrasado ou adiantado não estica o prazo.
  delete from public.audit_events where ts_utc < corte or recebido_em < corte;
  get diagnostics n = row_count;
  perform set_config('diagnostico.retencao', '', true);
  delete from public.bug_reports where recebido_em < corte;
  return n;
end;
$$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('retencao-do-diagnostico', '17 6 * * *',
                          'select diagnostico.aplicar_retencao()');
  else
    raise notice 'pg_cron desligado: agende diagnostico.aplicar_retencao() uma vez por dia.';
  end if;
end $$;

-- ─────────────────────────────────────────────────────────────── permissões

revoke execute on function
  public.meu_pseudonimo(), public.participo_do_piloto(),
  public.responder_termo_do_piloto(boolean, text, timestamptz),
  public.registrar_eventos(jsonb, jsonb), public.enviar_relato(jsonb),
  public.resumo_dos_meus_diagnosticos(), public.apagar_meus_diagnosticos()
  from public, anon;
grant execute on function
  public.meu_pseudonimo(), public.participo_do_piloto(),
  public.responder_termo_do_piloto(boolean, text, timestamptz),
  public.registrar_eventos(jsonb, jsonb), public.enviar_relato(jsonb),
  public.resumo_dos_meus_diagnosticos(), public.apagar_meus_diagnosticos()
  to authenticated;

revoke execute on all functions in schema diagnostico from public, anon, authenticated;
revoke all on all tables in schema diagnostico from public, anon, authenticated, service_role;
grant execute on function
  diagnostico.pseudonimo_de(text, text, text),
  diagnostico.session_timeline(uuid, text, text),
  diagnostico.user_timeline(uuid, timestamptz, timestamptz, text, text),
  diagnostico.bugs_reportados(timestamptz, text, text),
  diagnostico.usuarios_com_mais_falhas(integer, text, text),
  diagnostico.aplicar_retencao(timestamptz)
  to service_role;
grant select on
  diagnostico.tempo_por_tela, diagnostico.erros, diagnostico.acoes_lentas,
  diagnostico.falha_por_fluxo, diagnostico.funil_do_primeiro_uso,
  diagnostico.regressoes, diagnostico.painel_do_dia, diagnostico.fatais_abertos,
  diagnostico.agregado_mensal, diagnostico.acessos
  to service_role;
grant update (visto_em, visto_por) on diagnostico.alertas_fatais to service_role;
grant select on diagnostico.alertas_fatais to service_role;
