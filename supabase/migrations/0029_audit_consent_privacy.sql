-- Auditoria, consentimento, preferências de alerta e exclusão de conta.
-- Seção 10 do PRD, que era a única seção inteiramente ausente do código.

-- ---------------------------------------------------------------- auditoria
--
-- "Ações importantes devem possuir registro de auditoria." Um registro que o
-- próprio autor possa apagar não é registro, é rascunho: por isso não há
-- policy de update nem de delete, para ninguém. Nem para o dono.
--
-- Atenção a quem for mexer: sem policy, o Postgres não recusa o UPDATE com
-- erro — ele apenas não encontra linha para alterar. O teste 0012 verifica o
-- conteúdo, não a exceção, justamente por isso.
create table if not exists public.audit_log (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  -- Quem agiu. Diferente de user_id quando o profissional age sobre o mês do
  -- cliente: sem isso, uma aprovação pareceria feita pelo próprio cliente.
  actor_id    uuid references auth.users(id) on delete set null,
  acao        text not null,
  entidade    text not null,
  entidade_id uuid,
  antes       jsonb,
  depois      jsonb,
  criado_em   timestamptz not null default now()
);

create index if not exists audit_log_user_idx on public.audit_log(user_id, criado_em desc);
alter table public.audit_log enable row level security;

drop policy if exists audit_le_proprio on public.audit_log;
create policy audit_le_proprio on public.audit_log
  for select using (user_id = auth.uid() or actor_id = auth.uid());

-- Não existe policy de insert: quem escreve é a função abaixo, como definer.
create or replace function public.audit(
  p_user uuid, p_acao text, p_entidade text,
  p_entidade_id uuid default null,
  p_antes jsonb default null, p_depois jsonb default null
) returns void
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.audit_log(user_id, actor_id, acao, entidade, entidade_id, antes, depois)
  values (p_user, auth.uid(), p_acao, p_entidade, p_entidade_id, p_antes, p_depois);
end;
$$;

revoke execute on function public.audit(uuid,text,text,uuid,jsonb,jsonb) from public;
grant execute on function public.audit(uuid,text,text,uuid,jsonb,jsonb) to authenticated;

comment on function public.audit(uuid,text,text,uuid,jsonb,jsonb) is
  'Grava uma ação sensível. Passe em antes/depois SÓ os campos que mudaram.';

-- ------------------------------------------------------------ consentimento
create table if not exists public.consents (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  tipo        text not null check (tipo in ('privacidade','uso_profissional','audio')),
  versao      text not null,
  aceito_em   timestamptz not null default now(),
  revogado_em timestamptz
);

create index if not exists consents_user_idx on public.consents(user_id, tipo);
alter table public.consents enable row level security;

drop policy if exists consent_proprio on public.consents;
create policy consent_proprio on public.consents
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- --------------------------------------------- preferências de notificação
--
-- Uma coluna por alerta da seção 6. Chave/valor pareceria mais flexível e
-- deixaria a lista de alertas implícita — aqui ela está escrita, e um alerta
-- novo é uma migração visível, não um texto solto que alguém digitou certo.
create table if not exists public.notification_preferences (
  user_id            uuid primary key references auth.users(id) on delete cascade,
  lembrete_registro  boolean not null default true,
  vencimento_contas  boolean not null default true,
  fechamento_fatura  boolean not null default true,
  encerramento_mes   boolean not null default true,
  pedido_complemento boolean not null default true,
  reuniao            boolean not null default true,
  relatorio_liberado boolean not null default true,
  atualizado_em      timestamptz not null default now()
);

alter table public.notification_preferences enable row level security;
drop policy if exists prefs_proprias on public.notification_preferences;
create policy prefs_proprias on public.notification_preferences
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- -------------------------------------------------------- exclusão da conta
--
-- A linha de auditoria da exclusão apontaria para o usuário que vai sumir, e
-- o cascade a levaria junto. Isso é intencional: o PRD manda apagar os dados,
-- e guardar um rastro nominal de quem pediu exclusão contraria o pedido. O
-- que fica é o recibo, sem identificador pessoal, que prova à empresa que a
-- exclusão aconteceu e quando.
create table if not exists public.deletion_receipts (
  id          uuid primary key default gen_random_uuid(),
  ocorrido_em timestamptz not null default now(),
  resumo      jsonb not null
);

alter table public.deletion_receipts enable row level security;
-- Sem policy: ninguém lê pelo app. É registro operacional da empresa.

create or replace function public.delete_my_account()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  u uuid := auth.uid();
  n_tx int; n_cont int; n_cart int; n_div int;
begin
  if u is null then
    raise exception 'Sem sessão.' using errcode = '42501';
  end if;

  select count(*) into n_tx   from public.transactions where user_id = u;
  select count(*) into n_cont from public.accounts     where user_id = u;
  select count(*) into n_cart from public.cards        where user_id = u;
  select count(*) into n_div  from public.debts        where user_id = u;

  insert into public.deletion_receipts(resumo)
  values (jsonb_build_object('movimentacoes', n_tx, 'contas', n_cont,
                             'cartoes', n_cart, 'dividas', n_div));

  delete from auth.users where id = u;

  return jsonb_build_object('apagado', true, 'movimentacoes', n_tx,
    'contas', n_cont, 'cartoes', n_cart, 'dividas', n_div);
end;
$$;

revoke execute on function public.delete_my_account() from public;
grant execute on function public.delete_my_account() to authenticated;

-- -------------------------------------------------------- export dos dados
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
    'consentimentos',coalesce((select jsonb_agg(to_jsonb(k)) from public.consents k where k.user_id = auth.uid()), '[]'::jsonb)
  );
$$;
