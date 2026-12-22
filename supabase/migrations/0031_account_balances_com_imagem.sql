-- A view account_balances é a fonte das telas antigas (lista de contas,
-- escolha de conta no lançamento). Ela parava em nome e saldo, então
-- naqueles lugares a conta aparecia sempre nas iniciais, mesmo tendo logo
-- escolhida. As três colunas abaixo são o que o avatar precisa.

-- security_invoker precisa ser repetido: o create or replace sem ele apaga
-- a opção da 0006, e a view passa a ignorar a RLS das contas.
create or replace view public.account_balances
with (security_invoker = true) as
select
  a.id as account_id,
  a.user_id,
  a.name,
  a.kind,
  a.initial_balance,
  -- balance fica onde estava: o create or replace recusa reordenar colunas
  -- de uma view que já existe, as novas só podem entrar no fim.
  a.initial_balance + coalesce(sum(e.signed_amount), 0::numeric) as balance,
  a.image_id,
  a.image_path,
  a.category_color
from accounts a
left join transaction_effects e
  on e.account_id = a.id
 and e.confirmation_status = 'confirmed'::text
where not a.archived
group by a.id, a.user_id, a.name, a.kind, a.initial_balance,
         a.image_id, a.image_path, a.category_color;
