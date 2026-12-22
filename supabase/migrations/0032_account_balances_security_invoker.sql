-- A 0031 foi aplicada no banco sem security_invoker, e a view deixou de
-- respeitar a RLS. O arquivo da 0031 já foi corrigido; esta garante a opção
-- em qualquer banco que tenha recebido a primeira versão.
alter view public.account_balances set (security_invoker = true);
