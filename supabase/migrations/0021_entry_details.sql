-- Os campos que a tela de lançamento coleta e o ledger ainda não guarda.
--
-- A coluna `date` continua sendo a data que manda: é ela que o cabeçalho do
-- mês, o gráfico e a Visão geral leem. `due_date` e `settled_date` ficam ao
-- lado dela como registro, e quem decide o valor de `date` é a regra do
-- formulário — efetivação quando efetivada, vencimento quando não. Assim
-- nenhuma view, nenhum relatório e nenhuma tela existente muda de resultado.

alter table public.transactions
  add column if not exists subcategory  text,
  add column if not exists notes        text,
  add column if not exists tags         text[] not null default '{}',
  add column if not exists due_date     date,
  add column if not exists settled_date date;

-- Buscar por tag sem varrer a tabela inteira.
create index if not exists transactions_tags_idx
  on public.transactions using gin (tags);

-- Coerência com o status: efetivada tem data de efetivação, pendente não.
-- Como constraint ficaria apertada demais para as linhas antigas (que não
-- têm nenhuma das duas), fica só documentado aqui e garantido pelo app.
comment on column public.transactions.settled_date is
  'Data em que o dinheiro entrou/saiu de fato. Preenchida quando confirmation_status = confirmed.';
comment on column public.transactions.due_date is
  'Vencimento combinado. Vale como data do mês enquanto a linha está pendente.';
comment on column public.transactions.tags is
  'Marcadores livres do cliente, inclusive as #hashtags escritas nas observações.';
