-- Detalhes da conta: o que o formulário "Nova Conta / Editando Conta" pede e
-- a tabela 0004 não guardava.
--
-- `kind` continua sendo a verdade para o resto do app (view account_balances,
-- metas, dívidas). A categoria rica (nome, cor, ícone) mora ao lado dela, para
-- o usuário poder criar a própria categoria sem mexer no check constraint.
--
-- `show_in_summary` nasce `true`: uma conta que não aparece no card "Contas"
-- da tela inicial é uma conta que o usuário perde de vista sem perceber.

alter table public.accounts
  add column if not exists overdraft_limit  numeric(14,2) not null default 0,
  add column if not exists image_id         text,
  add column if not exists image_path       text,
  add column if not exists category_name    text,
  add column if not exists category_color   text,
  add column if not exists category_icon    text,
  add column if not exists grouped_in_id    uuid references public.accounts(id) on delete set null,
  add column if not exists account_number   text,
  add column if not exists notes            text,
  add column if not exists is_default       boolean not null default false,
  add column if not exists is_import_default boolean not null default false,
  add column if not exists show_in_summary  boolean not null default true,
  add column if not exists is_investment    boolean not null default false,
  add column if not exists ignore_in_totals boolean not null default false,
  add column if not exists sort_order       integer not null default 0;

-- Uma conta padrão por usuário. Índice parcial em vez de trigger: o banco
-- recusa a segunda, e o app desliga a anterior antes de ligar a nova.
create unique index if not exists accounts_one_default_idx
  on public.accounts (user_id)
  where is_default and not archived;

-- A ordem é lida em toda listagem de conta; sem índice a lista reordena no
-- cliente e o "Configurar ordem" deixa de valer para as outras telas.
create index if not exists accounts_user_order_idx
  on public.accounts (user_id, sort_order)
  where not archived;

-- Conta não pode ser agrupada nela mesma.
alter table public.accounts
  drop constraint if exists accounts_grouped_in_not_self;
alter table public.accounts
  add constraint accounts_grouped_in_not_self
  check (grouped_in_id is null or grouped_in_id <> id);
