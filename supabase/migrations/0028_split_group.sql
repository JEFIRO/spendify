-- Um lançamento dividido em várias categorias.
--
-- A compra do mês no mercado tem carne, material de limpeza e ração. Quem
-- quer saber quanto gasta com o pet não consegue responder se a nota inteira
-- foi para uma categoria só.
--
-- A divisão vira VÁRIAS linhas, uma por categoria, e não uma linha com uma
-- lista dentro. O motivo é que todo o resto do app — o total do mês, o
-- gráfico, o saldo da conta, o relatório por categoria — soma linhas de
-- transactions. Uma linha com categorias penduradas obrigaria cada um
-- desses lugares a aprender a abrir a lista, e o primeiro que esquecesse
-- contaria o valor inteiro na categoria errada.
--
-- `split_group` é o que diz que aquelas linhas nasceram juntas: é por ele
-- que a tela de detalhe pode mostrá-las como um lançamento só, e que apagar
-- a divisão apaga as partes todas.

alter table public.transactions
  add column if not exists split_group uuid;

create index if not exists transactions_split_group_idx
  on public.transactions (split_group)
  where split_group is not null;

comment on column public.transactions.split_group is
  'Liga as linhas que nasceram de uma mesma divisão por categorias. Nulo no lançamento comum.';
