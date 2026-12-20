-- 0003_roles_links_plans.sql
-- Perfis (cliente / profissional / administrador), vínculo cliente–profissional,
-- planos e assinatura. Base de permissão para todo o resto do PRD.
--
-- Decisão de modelagem: o papel entra como coluna em public.users em vez de uma
-- tabela `profiles` separada. O projeto já tem users (identidade do app) e
-- user_profiles (preferências do onboarding); uma terceira tabela de usuário só
-- aumentaria a confusão. O vínculo e a assinatura continuam em tabelas próprias.

-- ============================================================ papel

alter table public.users
  add column if not exists role text not null default 'client';

alter table public.users
  drop constraint if exists users_role_check;
alter table public.users
  add constraint users_role_check
  check (role in ('client','professional','admin'));

-- ============================================================ vínculo

create table if not exists public.client_professional_links (
  id              uuid primary key default gen_random_uuid(),
  client_id       uuid not null references auth.users(id) on delete cascade,
  professional_id uuid not null references auth.users(id) on delete cascade,
  status          text not null default 'active'
                  check (status in ('active','ended')),
  created_at      timestamptz not null default now(),
  ended_at        timestamptz,
  constraint link_distinct_parties check (client_id <> professional_id)
);

-- Um cliente tem no máximo um profissional ativo por vez.
create unique index if not exists link_one_active_per_client
  on public.client_professional_links (client_id)
  where status = 'active';

create index if not exists link_professional_idx
  on public.client_professional_links (professional_id, status);

-- ============================================================ planos

create table if not exists public.plans (
  code                  text primary key,
  name                  text not null,
  monthly_csv_limit     int,            -- null = sem limite
  allows_pdf_export     boolean not null default false,
  includes_professional boolean not null default false,
  created_at            timestamptz not null default now()
);

insert into public.plans (code, name, monthly_csv_limit, allows_pdf_export, includes_professional)
values
  ('free',    'Gratuito',     1,    false, false),
  ('full',    'App completo', null, true,  false),
  ('managed', 'Gestão',       null, true,  true)
on conflict (code) do nothing;

create table if not exists public.subscriptions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  plan_code  text not null references public.plans(code),
  status     text not null default 'active'
             check (status in ('active','cancelled','expired')),
  started_at timestamptz not null default now(),
  ended_at   timestamptz,
  granted_by uuid references auth.users(id) on delete set null,  -- liberação manual no piloto
  created_at timestamptz not null default now()
);

create unique index if not exists subscription_one_active_per_user
  on public.subscriptions (user_id)
  where status = 'active';

-- ============================================================ funções de apoio
-- SECURITY DEFINER para que as políticas possam consultar users e links sem
-- disparar RLS recursivo.

create or replace function public.app_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select u.role from public.users u where u.id = auth.uid()), 'client');
$$;

create or replace function public.is_my_client(cid uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.client_professional_links l
    where l.professional_id = auth.uid()
      and l.client_id = cid
      and l.status = 'active'
  );
$$;

-- O plano efetivo do usuário. Gestão ativa já inclui o app completo:
-- é aqui que o critério 14 do PRD (não cobrar duas vezes) é resolvido.
create or replace function public.active_plan(uid uuid default auth.uid())
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select s.plan_code
       from public.subscriptions s
      where s.user_id = uid and s.status = 'active'
      limit 1),
    'free'
  );
$$;

revoke all on function public.app_role()        from public, anon;
revoke all on function public.is_my_client(uuid) from public, anon;
revoke all on function public.active_plan(uuid)  from public, anon;
grant execute on function public.app_role()        to authenticated;
grant execute on function public.is_my_client(uuid) to authenticated;
grant execute on function public.active_plan(uuid)  to authenticated;

-- ============================================================ RLS

alter table public.client_professional_links enable row level security;
alter table public.plans                     enable row level security;
alter table public.subscriptions             enable row level security;

-- users: dono escreve; profissional vinculado e admin leem.
-- O admin enxerga identidade e papel, nunca detalhe financeiro (ver 0004/0005).
drop policy if exists users_own on public.users;

create policy users_select on public.users
  for select using (
    id = auth.uid()
    or public.is_my_client(id)
    or public.app_role() = 'admin'
  );

create policy users_insert on public.users
  for insert with check (id = auth.uid());

create policy users_update on public.users
  for update using (id = auth.uid()) with check (id = auth.uid());

-- O vínculo é visível aos dois lados; só o admin cria ou encerra (piloto manual).
create policy links_select on public.client_professional_links
  for select using (
    client_id = auth.uid()
    or professional_id = auth.uid()
    or public.app_role() = 'admin'
  );

create policy links_admin_write on public.client_professional_links
  for all using (public.app_role() = 'admin')
  with check (public.app_role() = 'admin');

-- Catálogo de planos: leitura para qualquer autenticado.
create policy plans_read on public.plans
  for select using (auth.role() = 'authenticated');

-- Assinatura: dono lê, profissional vinculado lê, admin administra.
create policy subscriptions_select on public.subscriptions
  for select using (
    user_id = auth.uid()
    or public.is_my_client(user_id)
    or public.app_role() = 'admin'
  );

create policy subscriptions_admin_write on public.subscriptions
  for all using (public.app_role() = 'admin')
  with check (public.app_role() = 'admin');

-- user_profiles: dono escreve, profissional vinculado lê (precisa para o diagnóstico).
drop policy if exists user_profiles_own on public.user_profiles;

create policy user_profiles_select on public.user_profiles
  for select using (user_id = auth.uid() or public.is_my_client(user_id));

create policy user_profiles_write on public.user_profiles
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
