-- O relatório só sai depois do carimbo.
--
-- O que se testa aqui não é se os números batem — é se a função RECUSA.
-- O critério 11 vale tanto quanto a recusa valer sob o papel `authenticated`,
-- que é como o app chega. Rodar como service_role não provaria nada: ele
-- ignora RLS.

begin;

create temp table achados (nome text, ok boolean, detalhe text) on commit drop;
grant all on achados to authenticated;

-- Fixtures: um cliente, um profissional que o acompanha, um estranho.
insert into auth.users (id, email, instance_id, aud, role)
values ('aaaa1111-0000-4000-8000-000000000001', 'cli@teste.dev',
        '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated'),
       ('bbbb2222-0000-4000-8000-000000000002', 'prof@teste.dev',
        '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated'),
       ('cccc3333-0000-4000-8000-000000000003', 'estranho@teste.dev',
        '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated');

insert into public.users (id, email, name, role)
values ('aaaa1111-0000-4000-8000-000000000001', 'cli@teste.dev',  'Cliente de teste', 'client'),
       ('bbbb2222-0000-4000-8000-000000000002', 'prof@teste.dev', 'Prof de teste',    'professional'),
       ('cccc3333-0000-4000-8000-000000000003', 'estranho@teste.dev', 'Estranho',     'client');

insert into public.client_professional_links (client_id, professional_id, status)
values ('aaaa1111-0000-4000-8000-000000000001',
        'bbbb2222-0000-4000-8000-000000000002', 'active');

-- Sem o aceite, o vínculo sozinho não dá acesso (0044).
insert into public.consents (user_id, tipo, versao)
values ('aaaa1111-0000-4000-8000-000000000001', 'uso_profissional', 'teste');

-- O fechamento nasce aberto porque o gatilho exige, e sobe um degrau por vez.
-- Tentar inseri-lo já 'submitted' é recusado — e essa recusa é uma das razões
-- de o teste existir.
insert into public.month_closures (user_id, month)
values ('aaaa1111-0000-4000-8000-000000000001', date '2026-11-01');

-- ── 1. mês enviado pelo cliente: a porta está fechada ───────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"aaaa1111-0000-4000-8000-000000000001","role":"authenticated"}';

update public.month_closures set status = 'submitted', submitted_at = now()
 where user_id = 'aaaa1111-0000-4000-8000-000000000001'
   and month = date '2026-11-01';

insert into achados
select 'enviado_nao_libera',
       (r->>'liberado')::boolean is false and r->>'estado' = 'submitted',
       r::text
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

-- e não vaza nenhum bloco junto
insert into achados
select 'recusa_nao_traz_numeros',
       not (r ? 'resumo') and not (r ? 'categorias'),
       r::text
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

-- ── 2. aprovado: a porta abre, e quem a abre é o profissional ───────────────
-- Aprovar como qualquer outro é recusado pelo gatilho de transição: "só o
-- profissional vinculado pode revisar este mês". Por isso a aprovação acontece
-- sob o JWT dele, e não por um atalho de service_role.
set local request.jwt.claims = '{"sub":"bbbb2222-0000-4000-8000-000000000002","role":"authenticated"}';
update public.month_closures
   set status = 'approved',
       approved_at = now(),
       reviewed_by = 'bbbb2222-0000-4000-8000-000000000002',
       review_note = 'Mes conferido.'
 where user_id = 'aaaa1111-0000-4000-8000-000000000001'
   and month = date '2026-11-01';

set local request.jwt.claims = '{"sub":"aaaa1111-0000-4000-8000-000000000001","role":"authenticated"}';

insert into achados
select 'aprovado_libera',
       (r->>'liberado')::boolean
       and r ? 'resumo' and r ? 'categorias' and r ? 'faturas'
       and r ? 'dividas' and r ? 'fixas' and r ? 'mes_anterior'
       and r ? 'recomendacoes' and r ? 'aprovacao',
       (select string_agg(k, ',') from jsonb_object_keys(r) k)
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

insert into achados
select 'relatorio_diz_quem_assinou',
       r->'aprovacao'->>'revisado_por' = 'bbbb2222-0000-4000-8000-000000000002'
       and r->'aprovacao'->>'nota' = 'Mes conferido.',
       (r->'aprovacao')::text
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

-- ── 3. o profissional lê o relatório do cliente dele ────────────────────────
set local request.jwt.claims = '{"sub":"bbbb2222-0000-4000-8000-000000000002","role":"authenticated"}';

insert into achados
select 'prof_le_do_proprio_cliente',
       (r->>'liberado')::boolean,
       r->>'estado'
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

-- ── 4. o estranho não lê nada ───────────────────────────────────────────────
-- A RLS de month_closures esconde a linha, então a função não acha o
-- fechamento e trata como 'open'. Nenhum número sai.
set local request.jwt.claims = '{"sub":"cccc3333-0000-4000-8000-000000000003","role":"authenticated"}';

insert into achados
select 'estranho_nao_le',
       (r->>'liberado')::boolean is false and not (r ? 'resumo'),
       r::text
from (select public.month_report('aaaa1111-0000-4000-8000-000000000001',
                                 date '2026-11-01') as r) q;

-- ── resultado ───────────────────────────────────────────────────────────────
reset role;
select nome, case when ok then 'passou' else 'FALHOU' end as resultado, detalhe
from achados order by nome;

rollback;
