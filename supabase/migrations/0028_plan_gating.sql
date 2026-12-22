-- O plano efetivo do cliente, e a regra que impede cobrar duas vezes.
--
-- As tabelas `plans` e `subscriptions` existem desde a semana 1, com as
-- colunas certas, e nunca foram lidas por uma linha de código. Isso é pior
-- que não existirem: o app se comporta como se todo mundo tivesse tudo
-- liberado, e o critério 13 ("exportação bloqueada no plano gratuito") passa
-- por engano, porque nada bloqueia nada.
--
-- A decisão de qual plano vale mora aqui, e não no app, pela mesma razão do
-- relatório: um gate que só existe na tela é um gate que qualquer um contorna
-- chamando a consulta por baixo.

-- 1. O plano efetivo. Critério 14: quem tem gestão ativa tem o aplicativo
--    completo junto, sem assinar nada a mais. Por isso não se pergunta "qual
--    assinatura ele tem" e sim "qual é a mais generosa que está ativa".
create or replace function public.my_plan(p_user uuid default auth.uid())
returns jsonb
language sql
stable
security invoker
set search_path = public
as $$
  with ativas as (
    select s.plan_code
    from public.subscriptions s
    where s.user_id = p_user
      and s.status = 'active'
      and (s.ended_at is null or s.ended_at > now())
  ),
  escolhido as (
    select p.*
    from public.plans p
    join ativas a on a.plan_code = p.code
    -- "mais generoso" tem ordem explícita: gestão > completo > grátis.
    order by case p.code when 'managed' then 3 when 'full' then 2 else 1 end desc
    limit 1
  ),
  efetivo as (
    select * from escolhido
    union all
    -- Sem assinatura ativa nenhuma, o plano é o gratuito. Nunca nulo: um
    -- plano nulo na tela vira "libera tudo" por omissão.
    select p.* from public.plans p
    where p.code = 'free' and not exists (select 1 from escolhido)
  )
  select jsonb_build_object(
    'codigo',             e.code,
    'nome',               e.name,
    'limite_csv_mes',     e.monthly_csv_limit,
    'exporta',            e.allows_pdf_export,
    'tem_profissional',   e.includes_professional
  )
  from efetivo e;
$$;

comment on function public.my_plan(uuid) is
  'Plano efetivo do usuário. Gestão ativa já inclui o app completo (critério 14).';

-- 2. Cobrança duplicada. A tabela já tinha, desde a semana 1, um índice único
--    `subscription_one_active_per_user` que impede qualquer segunda assinatura
--    ativa — então a regra do PRD já estava garantida, e esta trigger não a
--    acrescenta. O que ela acrescenta é a FRASE: a constraint recusa com
--    "duplicate key value violates unique constraint", que não diz nada a quem
--    está liberando acesso manualmente no piloto. A trigger roda antes e diz o
--    motivo real. Mantida por isso, e só por isso.
create or replace function public.block_duplicate_billing()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'active' and new.plan_code = 'full' then
    if exists (
      select 1 from public.subscriptions s
      where s.user_id = new.user_id
        and s.plan_code = 'managed'
        and s.status = 'active'
        and (s.ended_at is null or s.ended_at > now())
        and s.id is distinct from new.id
    ) then
      raise exception
        'Este cliente já tem gestão ativa, que inclui o aplicativo completo.'
        using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

revoke execute on function public.block_duplicate_billing() from public;

drop trigger if exists trg_block_duplicate_billing on public.subscriptions;
create trigger trg_block_duplicate_billing
  before insert or update on public.subscriptions
  for each row execute function public.block_duplicate_billing();

-- 3. Trocar de plano não apaga histórico (seção 10 do PRD). Encerrar é
--    carimbar `ended_at`, nunca apagar a linha: o histórico do cliente é o
--    que prova o que ele pagou e quando.
--
--    O status é 'cancelled'. Escrevi 'ended' na primeira versão, que a check
--    constraint da tabela recusou na hora — os estados são active, cancelled e
--    expired. Vale registrar: a constraint pegou um erro que nenhum teste meu
--    teria pego, porque eu teria testado contra a minha própria suposição.
create or replace function public.end_subscription(p_sub uuid)
returns void
language sql
security invoker
set search_path = public
as $$
  update public.subscriptions
     set status = 'cancelled', ended_at = now()
   where id = p_sub;
$$;
