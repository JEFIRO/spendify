-- PROPOSTA, para revisão. Não foi aplicada em nenhum banco além da cópia local
-- da medição. Medidas e motivos em docs/PERFORMANCE.md.
--
-- Índices para as consultas que o app faz e para apagar conta, cartão, dívida ou
-- conta fixa sem varrer a tabela de lançamentos inteira: o Postgres procura as
-- linhas que apontam para o que sai, e sem índice procura lendo tudo.
--
-- Parciais onde quase todo lançamento tem a coluna vazia: o índice fica pequeno,
-- e gravar um lançamento comum não o toca.

create index if not exists transactions_card_idx
  on public.transactions (card_id, date) where card_id is not null;
create index if not exists transactions_recurrence_idx
  on public.transactions (recurrence_id, date) where recurrence_id is not null;
create index if not exists transactions_debt_idx
  on public.transactions (debt_id) where debt_id is not null;
create index if not exists transactions_installment_idx
  on public.transactions (installment_purchase_id)
  where installment_purchase_id is not null;

-- A tendência de uma categoria lê um ano dela só.
create index if not exists transactions_user_category_idx
  on public.transactions (user_id, category, date desc);

-- Tabelas filtradas pelo dono sem índice que o app possa usar em todas as
-- consultas: os que existem só cobrem as linhas ativas.
create index if not exists savings_goals_user_idx on public.savings_goals (user_id);
create index if not exists spending_goals_user_idx on public.spending_goals (user_id);
create index if not exists recurrences_user_all_idx on public.recurrences (user_id);
create index if not exists debts_user_all_idx on public.debts (user_id);
create index if not exists accounts_user_all_idx on public.accounts (user_id);

-- Dividir conta: as regras de acesso procuram por grupo e por pessoa.
create index if not exists group_members_user_idx on public.group_members (user_id);
create index if not exists splits_group_idx on public.splits (group_id);
create index if not exists split_shares_split_idx on public.split_shares (split_id);
create index if not exists settlements_group_idx on public.settlements (group_id);

-- Para desfazer:
-- drop index if exists public.transactions_card_idx, public.transactions_recurrence_idx,
--   public.transactions_debt_idx, public.transactions_installment_idx,
--   public.transactions_user_category_idx, public.savings_goals_user_idx,
--   public.spending_goals_user_idx, public.recurrences_user_all_idx,
--   public.debts_user_all_idx, public.accounts_user_all_idx,
--   public.group_members_user_idx, public.splits_group_idx,
--   public.split_shares_split_idx, public.settlements_group_idx;
