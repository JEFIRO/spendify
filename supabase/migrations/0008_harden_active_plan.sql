-- 0008_harden_active_plan.sql
-- active_plan(uid) é SECURITY DEFINER e fica exposta em /rest/v1/rpc.
-- Sem esta checagem, um usuário autenticado poderia consultar o plano de
-- qualquer outro passando o id dele. Agora só responde sobre si mesmo ou
-- sobre um cliente vinculado.
create or replace function public.active_plan(uid uuid default auth.uid())
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when uid is null then null
    when uid <> auth.uid() and not public.is_my_client(uid) then null
    else coalesce(
      (select s.plan_code
         from public.subscriptions s
        where s.user_id = uid and s.status = 'active'
        limit 1),
      'free')
  end;
$$;
