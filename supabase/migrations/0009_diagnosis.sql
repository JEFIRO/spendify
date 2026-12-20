-- Diagnóstico financeiro inicial — item 7 das Semanas 1-2.
--
-- O onboarding atual cobre ocupação, orçamento e categorias. O PRD pede
-- bem mais: renda fixa e variável, contas, cartões, dívidas, recorrências
-- e objetivos. Contas, cartões, dívidas e recorrências já têm tabela
-- própria desde a 0004 — o que falta aqui é a renda e a marca de conclusão.

alter table public.user_profiles
  add column if not exists income_kind text not null default 'fixed',
  add column if not exists income_fixed numeric(14,2) not null default 0,
  add column if not exists income_variable numeric(14,2) not null default 0,
  add column if not exists diagnosis_complete boolean not null default false,
  add column if not exists diagnosis_completed_at timestamptz;

-- Renda variável sem valor não diz nada; fixa sem valor também não.
-- A constraint garante que o diagnóstico concluído tem renda coerente.
alter table public.user_profiles
  drop constraint if exists user_profiles_income_kind_check;
alter table public.user_profiles
  add constraint user_profiles_income_kind_check
  check (income_kind in ('fixed', 'variable', 'mixed'));

alter table public.user_profiles
  drop constraint if exists user_profiles_income_coerente_check;
alter table public.user_profiles
  add constraint user_profiles_income_coerente_check
  check (
    not diagnosis_complete
    or (income_kind = 'fixed'    and income_fixed    > 0)
    or (income_kind = 'variable' and income_variable > 0)
    or (income_kind = 'mixed'    and income_fixed + income_variable > 0)
  );

comment on column public.user_profiles.income_kind is
  'fixed | variable | mixed — como a renda do cliente se comporta.';
comment on column public.user_profiles.diagnosis_complete is
  'Marca o fim do wizard de diagnóstico. O onboarding_complete é anterior e independente.';
