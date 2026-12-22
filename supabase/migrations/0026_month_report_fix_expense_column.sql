-- Conserto: a coluna de despesa é `type`, não `flow`.
--
-- Na 0025 filtrei as categorias por `flow = 'expense'`. `flow` existe, mas
-- seus valores são 'in', 'out' e null — e justamente as transações com
-- categoria de verdade têm `flow` nulo, por serem anteriores a essa coluna.
-- O filtro não casava com nada, então o bloco "Para onde foi o dinheiro"
-- sumia do relatório sem erro nenhum: uma lista vazia parece um mês sem
-- despesas, não uma consulta errada.
--
-- O critério agora é o mesmo da view `monthly_summary`, que é quem alimenta
-- o painel do profissional: `type = 'expense'` com `confirmation_status =
-- 'confirmed'`. Copiar o critério não é preguiça — é a garantia de que o
-- relatório e o painel nunca mostrem despesas diferentes para o mesmo mês.
--
-- Vai junto um segundo erro da 0025, que só apareceu quando o primeiro foi
-- corrigido e os números enfim surgiram na tela: a ordenação era `x->>'total'
-- desc`, que compara TEXTO. "800" vem depois de "1000" no alfabeto, então o
-- aluguel aparecia acima do mercado. A tela toma o primeiro item como o maior
-- gasto para dimensionar as barras, de modo que a ordem errada também fazia a
-- barra mentir. Agora a comparação é numérica.

create or replace function public.month_report(p_user uuid, p_month date)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_mes    date := date_trunc('month', p_month)::date;
  v_estado text;
  v_fecho  record;
  v_out    jsonb;
begin
  select c.status, c.approved_at, c.reviewed_by, c.review_note, c.submitted_at
    into v_fecho
  from public.month_closures c
  where c.user_id = p_user and c.month = v_mes;

  v_estado := coalesce(v_fecho.status, 'open');

  -- A recusa. Devolve o estado junto, para a tela poder dizer ao cliente o
  -- que falta em vez de só mostrar uma porta fechada.
  if v_estado is distinct from 'approved' then
    return jsonb_build_object(
      'liberado', false,
      'estado',   v_estado,
      'mes',      v_mes
    );
  end if;

  select jsonb_build_object(
    'liberado', true,
    'mes',      v_mes,
    'estado',   v_estado,

    -- 1. O mês em uma linha.
    'resumo', (
      select jsonb_build_object(
        'entrou', coalesce(m.income, 0),
        'saiu',   coalesce(m.expense, 0),
        'margem', coalesce(m.margin, 0),
        'saldo',  coalesce((select b.balance from public.user_balances b
                             where b.user_id = p_user), 0))
      from public.monthly_summary m
      where m.user_id = p_user and m.month = v_mes),

    -- 2. Para onde foi o dinheiro.
    'categorias', coalesce((
      select jsonb_agg(x order by (x->>'total')::numeric desc)
      from (
        select jsonb_build_object(
                 'categoria', coalesce(t.category, 'Sem categoria'),
                 'total',     sum(t.amount)) as x
        from public.transactions t
        where t.user_id = p_user
          and date_trunc('month', t.date)::date = v_mes
          and t.type = 'expense'
          and t.confirmation_status = 'confirmed'
        group by coalesce(t.category, 'Sem categoria')
      ) s), '[]'::jsonb),

    -- 3. As faturas do mês, pagas ou não.
    'faturas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'cartao',     c.name,
               'total',      i.total,
               'vencimento', i.due_date,
               'situacao',   i.status))
      from public.card_invoice_totals i
      join public.cards c on c.id = i.card_id
      where i.user_id = p_user and i.reference_month = v_mes), '[]'::jsonb),

    -- 4. As dívidas como estavam no fim do mês.
    'dividas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'nome',       d.name,
               'falta',      d.remaining_amount,
               'parcela',    d.installment_amount,
               'pagas',      d.installments_paid,
               'total',      d.installments_total))
      from public.debts d
      where d.user_id = p_user and d.status = 'active'), '[]'::jsonb),

    -- 5. O que se repete todo mês.
    'fixas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'descricao', r.description,
               'valor',     r.amount,
               'dia',       r.day_of_month,
               'tipo',      r.type))
      from public.recurrences r
      where r.user_id = p_user and r.active), '[]'::jsonb),

    -- 6. Como foi comparado ao mês anterior. Sem isto o relatório é uma
    --    fotografia; com isto, vira movimento.
    'mes_anterior', (
      select jsonb_build_object(
        'mes',    m.month,
        'entrou', m.income,
        'saiu',   m.expense,
        'margem', m.margin)
      from public.monthly_summary m
      where m.user_id = p_user
        and m.month = (v_mes - interval '1 month')::date),

    -- 7. O que foi recomendado e o que o cliente decidiu. É o bloco que
    --    distingue este relatório de um extrato: guarda a conversa.
    'recomendacoes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'titulo',   r.title,
               'estado',   r.status,
               'resposta', r.client_note,
               'decidida', r.decided_at))
      from public.recommendations r
      where r.client_id = p_user
        and (r.reference_month = v_mes
             or date_trunc('month', r.created_at)::date = v_mes)), '[]'::jsonb),

    -- 8. Quem aprovou, quando, e o que escreveu ao aprovar. O relatório diz
    --    de quem é a assinatura que o liberou.
    'aprovacao', jsonb_build_object(
      'aprovado_em', v_fecho.approved_at,
      'enviado_em',  v_fecho.submitted_at,
      'revisado_por', v_fecho.reviewed_by,
      'nota',        v_fecho.review_note)
  ) into v_out;

  return v_out;
end;
$$;

comment on function public.month_report(uuid, date) is
  'Relatório do mês. Devolve {liberado:false, estado} enquanto o mês não foi aprovado.';
