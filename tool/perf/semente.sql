-- Massa de dados da medição: um cliente com 24 meses de uso, um profissional
-- com 12 clientes, um grupo de rateio e dois cadastros pela metade.
--
-- Tudo é inventado e relativo a hoje, com sorteio de semente fixa: rodar de
-- novo no mesmo dia produz as mesmas linhas. Perto de 70 lançamentos por mês é
-- o que um cliente do piloto que lança tudo costuma ter; o total passa das
-- 1000 linhas que o PostgREST devolve por vez, de propósito.

set session_replication_role = replica; -- a semente não passa pelas travas
select setseed(0.42);

create temp table p as select
  (now() at time zone 'America/Sao_Paulo')::date as hoje,
  '10000000-0000-4000-8000-000000000001'::uuid as eu,
  '20000000-0000-4000-8000-000000000001'::uuid as pro;

-- ── pessoas ─────────────────────────────────────────────────────────────────
create temp table gente as
select eu as id, 'perf@local.test' as email, 'Cliente de Medição' as nome, 'client' as papel, true as onb, true as diag from p
union all select pro, 'pro@local.test', 'Profissional de Medição', 'professional', true, true from p
union all select '10000000-0000-4000-8000-0000000000aa', 'novo@local.test', '', 'client', false, false
union all select '10000000-0000-4000-8000-0000000000ab', 'diagnostico@local.test', 'Quase Pronto', 'client', true, false
union all select ('10000000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid,
  'cliente' || n || '@local.test', 'Cliente ' || n, 'client', true, true from generate_series(1, 12) n;

insert into auth.users (id, email, aud, role, email_confirmed_at)
select id, email, 'authenticated', 'authenticated', now() from gente;
insert into public.users (id, email, name, role) select id, email, nome, papel from gente;
insert into public.user_profiles (user_id, monthly_budget, onboarding_complete,
  income_kind, income_fixed, diagnosis_complete, diagnosis_completed_at, selected_categories, occupation)
select id, 6000, onb, 'fixed', 8500, diag, case when diag then now() end,
  '{Alimentação,Mercado,Transporte}', 'Analista'
from gente where papel = 'client';
insert into public.notification_preferences (user_id) select id from gente where papel = 'client';
insert into public.consents (user_id, tipo, versao)
select eu, t, '2026-12-1' from p, unnest(array['privacidade', 'uso_profissional']) t;
insert into public.subscriptions (user_id, plan_code) select eu, 'managed' from p;
insert into public.client_professional_links (client_id, professional_id)
select g.id, p.pro from gente g, p where g.id = p.eu or g.email like 'cliente%';
-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
select g.id, 'uso_profissional', '2026-12-1' from gente g, p where g.id <> p.eu and g.email like 'cliente%';

-- ── categorias, as mesmas da semente do app ─────────────────────────────────
create temp table cat (tipo text, ordem int, nome text, icone text, cor bigint, subs text[]);
insert into cat values
 ('expense', 0, 'Outros', 'tag', 4287669422, '{Outros}'),
 ('expense', 1, 'Alimentação', 'fork_knife', 4294937216, '{Restaurante,Delivery,Lanche,Outros}'),
 ('expense', 2, 'Mercado', 'shopping_cart', 4283215696, '{Supermercado,Feira,Açougue,Outros}'),
 ('expense', 3, 'Transporte', 'bus', 4280391411, '{Aplicativo,Ônibus,Combustível,Outros}'),
 ('expense', 4, 'Carro', 'car', 4284513675, '{Combustível,Manutenção,Seguro,IPVA,Outros}'),
 ('expense', 5, 'Compras', 'bag', 4293467747, '{Roupas,Casa,Eletrônicos,Outros}'),
 ('expense', 6, 'Contas', 'lightning', 4294951175, '{Luz,Água,Internet,Telefone,Aluguel,Outros}'),
 ('expense', 7, 'Saúde', 'pill', 4294198070, '{Farmácia,Consulta,Plano,Exames,Outros}'),
 ('expense', 8, 'Lazer', 'film_slate', 4288423856, '{Cinema,Bar,Streaming,Outros}'),
 ('expense', 9, 'Viagem', 'airplane', 4278238420, '{Passagem,Hospedagem,Passeio,Outros}'),
 ('expense', 10, 'Investimentos', 'trend_up', 4283215696, '{Aporte,Outros}'),
 ('expense', 11, 'Educação', 'graduation_cap', 4282339765, '{Curso,Material,Mensalidade,Outros}'),
 ('expense', 12, 'Assinaturas', 'receipt', 4284955319, '{Streaming,Software,Outros}'),
 ('expense', 13, 'Presentes', 'gift', 4294198070, '{Outros}'),
 ('income', 0, 'Outros', 'dots_three', 4287669422, '{Outros}'),
 ('income', 1, 'Salário', 'wallet', 4286695829, '{Mensal,13º,Férias,Adiantamento,Outros}'),
 ('income', 2, 'Pagamentos', 'hand_coins', 4283283116, '{Cliente,Freelance,Comissão,Outros}'),
 ('income', 3, 'Investimentos', 'trend_up', 4284790262, '{Rendimento,Dividendos,Resgate,Outros}'),
 ('income', 4, 'Aluguéis', 'house', 4290419688, '{Imóvel,Equipamento,Outros}'),
 ('income', 5, 'Reembolsos', 'arrow_u_down_left', 4294948685, '{Despesa adiantada,Estorno,Outros}'),
 ('income', 6, 'Presentes', 'gift', 4293943954, '{Outros}'),
 ('income', 7, 'Vendas', 'tag', 4288653530, '{Produto,Usado,Outros}');
insert into public.categories (user_id, name, color_value, icon_name, type, sort_order)
select eu, nome, cor, icone, tipo, ordem from p, cat;
insert into public.subcategories (user_id, category_id, name)
select c.user_id, c.id, s from public.categories c
join cat on cat.nome = c.name and cat.tipo = c.type, unnest(cat.subs) s;

-- ── contas e cartões ────────────────────────────────────────────────────────
insert into public.accounts (id, user_id, name, kind, initial_balance, image_id, category_name, category_color, category_icon, is_default, is_investment, sort_order, created_at)
select ('30000000-0000-4000-8000-00000000000' || n)::uuid, eu, nome, tipo, saldo, img, categoria, cor, icone, n = 1, tipo = 'investment', n, now() - interval '24 months'
from p, (values
  (1, 'Nubank', 'checking', 3500, 'nubank', 'Conta corrente', '#8AB4F8', 'bank'),
  (2, 'Itaú', 'checking', 1200, 'itau', 'Conta corrente', '#8AB4F8', 'bank'),
  (3, 'Minha Carteira', 'cash', 150, 'carteira', 'Carteira', '#4dd0e1', 'wallet'),
  (4, 'Reserva', 'savings', 9000, 'caixa', 'Poupança', '#81C995', 'piggy_bank'),
  (5, 'Corretora', 'investment', 15000, 'xp-investimentos', 'Investimentos', '#C58AF9', 'chart_line_up'),
  (6, 'Vale-refeição', 'other', 0, 'alelo', 'Outros', '#FCAD70', 'fork_knife')
) v(n, nome, tipo, saldo, img, categoria, cor, icone);
insert into public.accounts (user_id, name, kind, image_id, category_name, category_color, category_icon)
select id, 'Minha Carteira', 'cash', 'carteira', 'Carteira', '#4dd0e1', 'wallet'
from gente, p where papel = 'client' and id <> eu;

insert into public.cards (id, user_id, name, credit_limit, closing_day, due_day, payment_account_id, color, image_id, last4, is_default, sort_order)
select ('40000000-0000-4000-8000-00000000000' || n)::uuid, eu, nome, limite, fecha, vence,
  '30000000-0000-4000-8000-000000000001', cor, img, fim, n = 1, n
from p, (values
  (1, 'Nubank Ultravioleta', 12000, 18, 25, '#8552FF', 'nubank', '4321'),
  (2, 'Itaú Visa', 8000, 28, 7, '#EC7000', 'itau', '8765'),
  (3, 'Inter Mastercard', 5000, 5, 12, '#FF7A00', 'banco-inter', '1357')
) v(n, nome, limite, fecha, vence, cor, img, fim);

insert into public.card_invoices (user_id, card_id, reference_month, closing_date, due_date)
select c.user_id, c.id, m::date, m::date + c.closing_day - 1,
  case when c.due_day > c.closing_day then m::date + c.due_day - 1
       else (m + interval '1 month')::date + c.due_day - 1 end
from public.cards c, p,
  generate_series(date_trunc('month', p.hoje) - interval '24 months',
                  date_trunc('month', p.hoje) + interval '6 months', interval '1 month') m;

-- A fatura de uma compra: a primeira que fecha no dia dela ou depois.
create function pg_temp.fatura(cartao uuid, dia date) returns uuid language sql as $$
  select id from public.card_invoices where card_id = cartao and closing_date >= dia
  order by closing_date limit 1 $$;

-- ── contas fixas ────────────────────────────────────────────────────────────
insert into public.recurrences (id, user_id, description, amount, type, category, account_id, card_id, day_of_month, start_date)
select ('50000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, eu, nome, valor, tipo, categoria,
  case when cartao is null then ('30000000-0000-4000-8000-00000000000' || conta)::uuid end,
  ('40000000-0000-4000-8000-00000000000' || cartao)::uuid, dia,
  (date_trunc('month', hoje) - interval '23 months')::date
from p, (values
  (1, 'Salário', 8500, 'income', 'Salário', 1, null, 5),
  (2, 'Aluguel', 2100, 'expense', 'Contas', 1, null, 10),
  (3, 'Conta de luz', 187.4, 'expense', 'Contas', 2, null, 12),
  (4, 'Internet', 119.9, 'expense', 'Contas', 2, null, 15),
  (5, 'Academia', 129.9, 'expense', 'Saúde', 1, null, 8),
  (6, 'Plano de saúde', 489, 'expense', 'Saúde', 2, null, 20),
  (7, 'Streaming', 55.9, 'expense', 'Assinaturas', null, 1, 3),
  (8, 'Software de edição', 95, 'expense', 'Assinaturas', null, 2, 14),
  (9, 'Mensalidade do curso', 340, 'expense', 'Educação', 1, null, 28),
  (10, 'Aluguel recebido', 950, 'income', 'Aluguéis', 2, null, 11)
) v(n, nome, valor, tipo, categoria, conta, cartao, dia);

create temp table meses as
select m::date as mes, (date_part('year', age(date_trunc('month', p.hoje), m)) * 12
  + date_part('month', age(date_trunc('month', p.hoje), m)))::int as atras
from p, generate_series(date_trunc('month', p.hoje) - interval '23 months',
                        date_trunc('month', p.hoje), interval '1 month') m;

insert into public.transactions (user_id, amount, description, type, category, subcategory, date, account_id, card_id, card_invoice_id, recurrence_id, payment_method, source, confirmation_status, due_date, settled_date, created_at)
select r.user_id, r.amount, r.description, r.type, r.category, 'Outros', d.dia, r.account_id, r.card_id,
  case when r.card_id is not null then pg_temp.fatura(r.card_id, d.dia) end, r.id,
  case when r.card_id is null then 'debit' else 'credit' end, 'recurrence', s.st, d.dia,
  case when s.st = 'confirmed' then d.dia end, d.dia
from public.recurrences r, meses, p,
  lateral (select mes + r.day_of_month - 1 as dia) d,
  -- As de depois de hoje e a academia dos dois últimos meses ficam a efetivar.
  lateral (select case when d.dia > p.hoje or (r.description = 'Academia' and atras in (1, 2))
                       then 'pending' else 'confirmed' end as st) s
where r.user_id = p.eu;

-- ── o dia a dia ─────────────────────────────────────────────────────────────
create temp table loja (n int, nome text, categoria text, sub text, piso numeric, teto numeric);
insert into loja values
 (0, 'Padaria do bairro', 'Alimentação', 'Lanche', 8, 35), (1, 'Restaurante por quilo', 'Alimentação', 'Restaurante', 28, 75),
 (2, 'Pedido de comida', 'Alimentação', 'Delivery', 35, 110), (3, 'Supermercado', 'Mercado', 'Supermercado', 60, 480),
 (4, 'Feira livre', 'Mercado', 'Feira', 25, 90), (5, 'Corrida de aplicativo', 'Transporte', 'Aplicativo', 9, 48),
 (6, 'Posto de gasolina', 'Carro', 'Combustível', 80, 260), (7, 'Farmácia', 'Saúde', 'Farmácia', 15, 180),
 (8, 'Loja de roupas', 'Compras', 'Roupas', 60, 390), (9, 'Cinema', 'Lazer', 'Cinema', 30, 95),
 (10, 'Bar com os amigos', 'Lazer', 'Bar', 40, 190), (11, 'Presente de aniversário', 'Presentes', 'Outros', 50, 220),
 (12, 'Material de escritório', 'Compras', 'Casa', 15, 140), (13, 'Estacionamento', 'Carro', 'Outros', 8, 40),
 (14, 'Consulta médica', 'Saúde', 'Consulta', 150, 420), (15, 'Passagem de ônibus', 'Transporte', 'Ônibus', 5, 30);

create temp table sorteio as
select mes, atras, k, mes + floor(random() * (extract(day from mes + interval '1 month' - interval '1 day')))::int as dia,
  floor(random() * 16)::int as loja, random() as r1, random() as r2, random() as r3
from meses, generate_series(1, 52) k;

insert into public.transactions (user_id, amount, description, type, category, subcategory, date, account_id, card_id, card_invoice_id, payment_method, source, confirmation_status, notes, tags, due_date, settled_date, created_at)
select p.eu, round((l.piso + (l.teto - l.piso) * s.r1)::numeric, 2), l.nome, 'expense', l.categoria, l.sub, s.dia,
  case when s.r2 >= 0.45 then ('30000000-0000-4000-8000-00000000000' || (array[1, 1, 2, 3, 6])[1 + floor(s.r3 * 5)::int])::uuid end,
  c.id, case when c.id is not null then pg_temp.fatura(c.id, s.dia) end,
  case when c.id is null then 'pix' else 'credit' end, 'manual',
  case when s.dia > p.hoje then 'pending' else 'confirmed' end,
  case when s.k % 9 = 0 then 'Anotação de exemplo para esta compra' end,
  case when s.k % 7 = 0 then '{casa}'::text[] when s.k % 11 = 0 then '{trabalho,reembolso}'::text[] else '{}'::text[] end,
  s.dia, case when s.dia <= p.hoje then s.dia end, s.dia
from sorteio s join loja l on l.n = s.loja cross join p
left join public.cards c on s.r2 < 0.45
  and c.id = ('40000000-0000-4000-8000-00000000000' || (1 + floor(s.r3 * 3)::int))::uuid;

insert into public.transactions (user_id, amount, description, type, category, subcategory, date, account_id, payment_method, source, confirmation_status, due_date, settled_date, created_at)
select p.eu, round((v.piso + random() * v.faixa)::numeric, 2), v.nome, 'income', v.categoria, v.sub, m.mes + v.dia - 1,
  ('30000000-0000-4000-8000-00000000000' || v.conta)::uuid, 'pix', 'manual',
  case when m.mes + v.dia - 1 > p.hoje then 'pending' else 'confirmed' end, m.mes + v.dia - 1,
  case when m.mes + v.dia - 1 <= p.hoje then m.mes + v.dia - 1 end, m.mes + v.dia - 1
from p, meses m, (values ('Projeto avulso', 'Pagamentos', 'Freelance', 400, 1500, 18, 1),
  ('Rendimento da reserva', 'Investimentos', 'Rendimento', 40, 60, 2, 4),
  ('Venda de usados', 'Vendas', 'Usado', 50, 250, 23, 2)) v(nome, categoria, sub, piso, faixa, dia, conta);

-- Duas a efetivar de meses passados que não são fixas, para o diálogo do mês.
insert into public.transactions (id, user_id, amount, description, type, category, subcategory, date, due_date, account_id, payment_method, source, confirmation_status)
select ('60000000-0000-4000-8000-00000000000' || n)::uuid, eu, valor, nome, 'expense', cat, 'Outros',
  (date_trunc('month', hoje) - interval '1 month')::date + dia, (date_trunc('month', hoje) - interval '1 month')::date + dia,
  '30000000-0000-4000-8000-000000000002', 'boleto', 'manual', 'pending'
from p, (values (1, 'Dentista', 380, 'Saúde', 17), (2, 'Conserto da geladeira', 260, 'Contas', 21)) v(n, nome, valor, cat, dia);

-- Transferências: duas por mês, sempre as duas pernas.
insert into public.transactions (user_id, amount, description, type, category, date, account_id, transfer_group_id, flow, payment_method, source, settled_date, created_at)
select p.eu, t.valor, 'Transferência', 'transfer', 'Transferência', t.dia,
  ('30000000-0000-4000-8000-00000000000' || case when f = 'out' then 1 else t.destino end)::uuid,
  t.grupo, f, 'transfer', 'manual', t.dia, t.dia
from p, (select gen_random_uuid() as grupo, mes + d.n - 1 as dia, d.destino, d.valor
  from meses, (values (6, 4, 500), (16, 2, 700)) d(n, destino, valor)) t, unnest(array['out', 'in']) f
where t.dia <= p.hoje;

-- Uma compra em 10 vezes no cartão, com quatro parcelas já passadas.
insert into public.installment_purchases (id, user_id, description, total_amount, installments, first_due_date, category, card_id, purchased_on)
select '70000000-0000-4000-8000-000000000001', eu, 'Notebook', 4500, 10,
  (date_trunc('month', hoje) - interval '4 months')::date + 9, 'Compras', '40000000-0000-4000-8000-000000000001',
  (date_trunc('month', hoje) - interval '4 months')::date + 9 from p;
insert into public.transactions (user_id, amount, description, type, category, subcategory, date, card_id, card_invoice_id, installment_purchase_id, installment_number, installments_total, payment_method, source)
select eu, 450, 'Notebook (' || n || '/10)', 'expense', 'Compras', 'Eletrônicos', d,
  '40000000-0000-4000-8000-000000000001', pg_temp.fatura('40000000-0000-4000-8000-000000000001', d),
  '70000000-0000-4000-8000-000000000001', n, 10, 'credit', 'installment'
from p, generate_series(1, 10) n,
  lateral (select ((date_trunc('month', hoje) - interval '4 months')::date + 9 + make_interval(months => n - 1))::date as d) x;

-- Faturas vencidas: todas pagas, menos a última de cada cartão que já fechou.
insert into public.transactions (user_id, amount, description, type, category, date, account_id, card_invoice_id, transfer_group_id, flow, payment_method, source, created_at)
select t.user_id, t.total, 'Pagamento de fatura', 'transfer', 'Transferência', t.due_date,
  '30000000-0000-4000-8000-000000000001', t.invoice_id, gen_random_uuid(), 'out', 'transfer', 'invoice_payment', t.due_date
from public.card_invoice_totals t, p
where t.total > 0 and t.due_date < p.hoje
  and exists (select 1 from public.card_invoice_totals n where n.card_id = t.card_id
    and n.closing_date > t.closing_date and n.closing_date < p.hoje);

-- ── o resto das telas ───────────────────────────────────────────────────────
insert into public.debts (user_id, name, creditor, original_amount, remaining_amount, installment_amount, installments_total, installments_paid, interest_rate, due_day, started_on)
select eu, nome, credor, total, falta, parcela, n, pagas, juros, dia, (hoje - interval '14 months')::date
from p, (values ('Financiamento do carro', 'Banco Itaú', 42000, 29500, 1180, 48, 14, 1.39, 15),
  ('Empréstimo pessoal', 'Nubank', 6000, 2400, 320, 24, 12, 3.1, 22),
  ('Cartão antigo', 'Renner', 1800, 600, 150, 12, 8, 7.9, 9)) v(nome, credor, total, falta, parcela, n, pagas, juros, dia);
insert into public.savings_goals (user_id, name, target_amount, saved_amount, emoji, target_date, savings_account_id)
select eu, nome, alvo, tem, em, (hoje + interval '9 months')::date, '30000000-0000-4000-8000-000000000004'
from p, (values ('Viagem', 8000, 3200, '✈️'), ('Reserva de emergência', 20000, 9400, '🛟'), ('Celular novo', 3000, 2700, '📱')) v(nome, alvo, tem, em);
insert into public.spending_goals (user_id, category, limit_amount, period)
select eu, c, l, 'monthly' from p, (values ('All', 6000), ('Alimentação', 900), ('Lazer', 500), ('Mercado', 1200)) v(c, l);
insert into public.recommendations (professional_id, client_id, title, body, status)
select pro, eu, 'Recomendação ' || n, 'Rever este gasto antes do próximo fechamento.', (array['pending', 'accepted', 'done'])[1 + n % 3]
from p, generate_series(1, 6) n;
insert into public.meetings (professional_id, client_id, scheduled_at, notes)
select pro, eu, now() + interval '6 days', 'Fechamento do mês' from p;
insert into public.professional_notes (professional_id, client_id, body)
select pro, eu, 'Anotação interna ' || n from p, generate_series(1, 4) n;

-- Meses fechados e aprovados, do quarto para trás: o relatório deles existe.
insert into public.month_closures (user_id, month, status, submitted_at, reviewed_by, reviewed_at, approved_at, pontos_identificados, plano_de_acoes)
select p.eu, mes, 'approved', mes + interval '35 days', p.pro, mes + interval '36 days', mes + interval '36 days',
  'Gastos com alimentação acima do combinado.', 'Limitar pedidos de comida a dois por semana.'
from p, meses where atras between 4 and 10;

-- Os outros clientes do profissional: três meses leves cada um.
insert into public.transactions (user_id, amount, description, type, category, date, account_id, payment_method, source)
select g.id, round((20 + random() * 300)::numeric, 2), l.nome, 'expense', l.categoria,
  p.hoje - floor(random() * 85)::int, a.id, 'pix', 'manual'
from gente g join public.accounts a on a.user_id = g.id cross join p cross join generate_series(1, 40) k
join loja l on l.n = k % 16 where g.email like 'cliente%';

-- ── rateio em grupo ─────────────────────────────────────────────────────────
insert into public.groups (id, name, emoji, invite_code, created_by)
select ('80000000-0000-4000-8000-00000000000' || n)::uuid, nome, em, 'PERF0' || n, eu
from p, (values (1, 'Casa', '🏠'), (2, 'Viagem de férias', '🏖️')) v(n, nome, em);
insert into public.group_members (group_id, user_id, display_name)
select g.id, u.id, coalesce(nullif(u.nome, ''), 'Pessoa') from public.groups g, gente u, p
where u.id = p.eu or u.email in ('cliente1@local.test', 'cliente2@local.test', 'cliente3@local.test');
insert into public.splits (group_id, title, total_amount, paid_by, category, date, created_by)
select g.id, l.nome, round((40 + random() * 260)::numeric, 2), m.user_id, l.categoria, p.hoje - k * 3, m.user_id
from public.groups g cross join p cross join generate_series(1, 25) k join loja l on l.n = k % 16
join lateral (select user_id from public.group_members where group_id = g.id order by user_id offset k % 4 limit 1) m on true;
insert into public.split_shares (split_id, user_id, amount_owed, is_settled)
select s.id, m.user_id, round(s.total_amount / 4, 2), s.date < p.hoje - 40
from public.splits s join public.group_members m on m.group_id = s.group_id cross join p;

set session_replication_role = origin;
analyze;
