-- O relatório passa a devolver os blocos 6 e 8.
--
-- Numerada 0032 e não 0031 porque outra frente já tinha ocupado o 0031; duas
-- migrações com o mesmo número rodam fora de ordem dependendo de quem lista.
--
-- A função vem inteira porque é assim que `create or replace` funciona. Em
-- relação à versão da 0026, mudam só duas coisas: as duas colunas a mais no
-- select do fechamento e as duas chaves novas no jsonb.
create or replace function public.month_report(p_user uuid, p_month date)
returns jsonb
language plpgsql
set search_path to 'public'
as $function$
declare
  v_mes    date := date_trunc('month', p_month)::date;
  v_estado text;
  v_fecho  record;
  v_out    jsonb;
begin
  select c.status, c.approved_at, c.reviewed_by, c.review_note, c.submitted_at,
         c.pontos_identificados, c.plano_de_acoes
    into v_fecho
  from public.month_closures c
  where c.user_id = p_user and c.month = v_mes;

  v_estado := coalesce(v_fecho.status, 'open');

  if v_estado is distinct from 'approved' then
    return jsonb_build_object('liberado', false, 'estado', v_estado, 'mes', v_mes);
  end if;

  select jsonb_build_object(
    'liberado', true,
    'mes',      v_mes,
    'estado',   v_estado,
    'resumo', (
      select jsonb_build_object(
        'entrou', coalesce(m.income, 0),
        'saiu',   coalesce(m.expense, 0),
        'margem', coalesce(m.margin, 0),
        'saldo',  coalesce((select b.balance from public.user_balances b
                             where b.user_id = p_user), 0))
      from public.monthly_summary m
      where m.user_id = p_user and m.month = v_mes),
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
    'faturas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'cartao', c.name, 'total', i.total,
               'vencimento', i.due_date, 'situacao', i.status))
      from public.card_invoice_totals i
      join public.cards c on c.id = i.card_id
      where i.user_id = p_user and i.reference_month = v_mes), '[]'::jsonb),
    'dividas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'nome', d.name, 'falta', d.remaining_amount,
               'parcela', d.installment_amount,
               'pagas', d.installments_paid, 'total', d.installments_total))
      from public.debts d
      where d.user_id = p_user and d.status = 'active'), '[]'::jsonb),
    'fixas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'descricao', r.description, 'valor', r.amount,
               'dia', r.day_of_month, 'tipo', r.type))
      from public.recurrences r
      where r.user_id = p_user and r.active), '[]'::jsonb),
    'mes_anterior', (
      select jsonb_build_object('mes', m.month, 'entrou', m.income,
                                'saiu', m.expense, 'margem', m.margin)
      from public.monthly_summary m
      where m.user_id = p_user
        and m.month = (v_mes - interval '1 month')::date),
    'recomendacoes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'titulo', r.title, 'estado', r.status,
               'resposta', r.client_note, 'decidida', r.decided_at))
      from public.recommendations r
      where r.client_id = p_user
        and (r.reference_month = v_mes
             or date_trunc('month', r.created_at)::date = v_mes)), '[]'::jsonb),
    -- Bloco 6 e bloco 8 do PRD. Texto que o profissional escreveu na revisão.
    'pontos_identificados', v_fecho.pontos_identificados,
    'plano_de_acoes',       v_fecho.plano_de_acoes,
    'aprovacao', jsonb_build_object(
      'aprovado_em', v_fecho.approved_at, 'enviado_em', v_fecho.submitted_at,
      'revisado_por', v_fecho.reviewed_by, 'nota', v_fecho.review_note)
  ) into v_out;

  return v_out;
end;
$function$;
