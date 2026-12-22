-- O relatório do mês, e a recusa de entregá-lo antes da hora.
--
-- O critério 11 do PRD diz que o relatório só é liberado depois que o
-- profissional aprova o mês. Dava para cumprir isso escondendo um botão, e
-- seria mentira: qualquer um com o token do app chamaria a consulta por baixo
-- e leria o mês não aprovado. A regra mora aqui, onde o dado está, e a tela
-- apenas a obedece.
--
-- `security invoker` (o padrão, escrito aqui porque importa): a função roda
-- com o papel de quem chama, então a RLS de cada tabela continua decidindo
-- quem enxerga o quê. O cliente lê o próprio mês; o profissional lê o do
-- cliente dele, pelas mesmas políticas de sempre; um estranho não lê nada, e
-- não é esta função que o impede.
--
-- O estado é lido de `month_closures`. Quatro estados, não os seis do PRD:
-- "em revisão" e "relatório liberado" foram colapsados em `approved`, porque
-- aprovar **é** liberar. Se um dia o profissional precisar aprovar sem
-- liberar, aí nasce o quinto estado — e esta função muda numa linha.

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
      select jsonb_agg(x order by x->>'total' desc)
      from (
        select jsonb_build_object(
                 'categoria', coalesce(t.category, 'Sem categoria'),
                 'total',     sum(t.amount)) as x
        from public.transactions t
        where t.user_id = p_user
          and date_trunc('month', t.date)::date = v_mes
          and t.flow = 'expense'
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
