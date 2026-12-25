-- O aceite do acompanhamento passa a valer, e quem não tem revisor não fica
-- preso no mês que encerrou.
--
-- 1. `is_my_client` olhava só o vínculo. A política de privacidade diz que o
--    profissional vê os dados "se você tiver autorizado o acompanhamento", e
--    nada cobrava isso. Toda a RLS do profissional passa por esta função,
--    então a regra entra num lugar só.
--
--    ATENÇÃO ao aplicar: cliente vinculado que ainda não aceitou some do painel
--    do profissional até aceitar, em Fechamento do mês ou em Privacidade.
--
-- 2. Encerrar o mês sem revisor travava para sempre: só um profissional aprova
--    ou reabre. Agora o próprio cliente reabre o mês enviado, e o resumo dos
--    dados dele sai sem se dizer revisado. Mês aprovado continua só do
--    profissional.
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
  ) and exists (
    select 1
    from public.consents c
    where c.user_id = cid
      and c.tipo = 'uso_profissional'
      and c.revogado_em is null
  );
$$;

-- Existe alguém que possa revisar os meses de quem pergunta? Sem parâmetro de
-- propósito: com um, qualquer conta descobriria quem tem acompanhamento.
create or replace function public.tem_revisor()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.client_professional_links l
    where l.client_id = auth.uid()
      and l.status = 'active'
  ) and exists (
    select 1
    from public.consents c
    where c.user_id = auth.uid()
      and c.tipo = 'uso_profissional'
      and c.revogado_em is null
  );
$$;

revoke all on function public.tem_revisor() from public, anon;
grant execute on function public.tem_revisor() to authenticated;

-- Igual à da 0014, mais o passo submitted → open.
create or replace function public.check_month_closure_transition()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  dono boolean;
  revisor boolean;
begin
  if new.status = old.status then
    return new;
  end if;

  dono := (auth.uid() = old.user_id);
  revisor := public.is_my_client(old.user_id);

  -- O cliente encerra o mês e manda revisar.
  if old.status in ('open', 'changes_requested') and new.status = 'submitted' then
    if not dono then
      raise exception 'Só o dono do mês pode encerrá-lo.'
        using errcode = 'insufficient_privilege';
    end if;
    new.submitted_at := now();
    new.review_note := null;

  -- O profissional pede complementação ou aprova.
  elsif old.status = 'submitted'
        and new.status in ('changes_requested', 'approved') then
    if not revisor then
      raise exception 'Só o profissional vinculado pode revisar este mês.'
        using errcode = 'insufficient_privilege';
    end if;
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
    if new.status = 'approved' then
      new.approved_at := now();
    end if;

  -- Sem revisor ninguém responderia: quem encerrou desfaz. Aprovado, não.
  elsif old.status = 'submitted' and new.status = 'open' then
    if not dono or public.tem_revisor() then
      raise exception 'Este mês está com o profissional: só ele pode reabri-lo.'
        using errcode = 'insufficient_privilege';
    end if;
    new.submitted_at := null;

  -- Reabrir um mês aprovado, se o profissional errou.
  elsif old.status = 'approved' and new.status = 'changes_requested' then
    if not revisor then
      raise exception 'Só o profissional vinculado pode reabrir um mês aprovado.'
        using errcode = 'insufficient_privilege';
    end if;
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
    new.approved_at := null;

  else
    raise exception 'Passo inválido no fechamento: % → %.', old.status, new.status
      using errcode = 'check_violation';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

-- Igual à da 0032, mais o resumo de quem não tem revisor.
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
  v_proprio boolean;
begin
  select c.status, c.approved_at, c.reviewed_by, c.review_note, c.submitted_at,
         c.pontos_identificados, c.plano_de_acoes
    into v_fecho
  from public.month_closures c
  where c.user_id = p_user and c.month = v_mes;

  v_estado := coalesce(v_fecho.status, 'open');

  -- Sem revisor, o mês encerrado vira um resumo dos próprios dados. `liberado`
  -- continua falso: é a palavra que quer dizer "um profissional revisou".
  v_proprio := v_estado = 'submitted'
               and p_user = auth.uid()
               and not public.tem_revisor();

  if v_estado is distinct from 'approved' and not v_proprio then
    return jsonb_build_object('liberado', false, 'estado', v_estado, 'mes', v_mes);
  end if;

  select jsonb_build_object(
    'liberado', not v_proprio,
    'resumo_proprio', v_proprio,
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
        and not v_proprio
        and (r.reference_month = v_mes
             or date_trunc('month', r.created_at)::date = v_mes)), '[]'::jsonb),
    -- Bloco 6 e bloco 8 do PRD. Texto que o profissional escreveu na revisão.
    'pontos_identificados', case when not v_proprio then v_fecho.pontos_identificados end,
    'plano_de_acoes',       case when not v_proprio then v_fecho.plano_de_acoes end,
    'aprovacao', case when not v_proprio then jsonb_build_object(
      'aprovado_em', v_fecho.approved_at, 'enviado_em', v_fecho.submitted_at,
      'revisado_por', v_fecho.reviewed_by, 'nota', v_fecho.review_note) end
  ) into v_out;

  return v_out;
end;
$function$;
