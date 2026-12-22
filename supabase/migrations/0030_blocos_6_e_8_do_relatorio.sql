-- Os blocos 6 e 8 do relatório (seção 9 do PRD).
--
-- O relatório entregava sete blocos e o PRD pede oito nominais. Faltavam
-- justamente os dois que transformam números em orientação: o que o
-- profissional CONCLUIU olhando o mês, e o que ele PROPÕE para o próximo.
-- Sem eles o cliente recebe um extrato bonito e nenhuma direção.
--
-- São texto livre e não dados calculados, de propósito: é o julgamento de uma
-- pessoa sobre um mês, e isso não se deriva de soma nenhuma.
alter table public.month_closures
  add column if not exists pontos_identificados text,
  add column if not exists plano_de_acoes text;

comment on column public.month_closures.pontos_identificados is
  'Bloco 6: o que o profissional identificou neste mês. Escrito na revisão.';
comment on column public.month_closures.plano_de_acoes is
  'Bloco 8: o que fazer no próximo período. Escrito na revisão.';
