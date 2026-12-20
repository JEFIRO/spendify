-- 0002_restrict_is_group_member_execute.sql
-- O advisor de segurança do Supabase (lint 0028) apontou que is_group_member,
-- sendo SECURITY DEFINER no schema public, ficava exposta em
-- /rest/v1/rpc/is_group_member também para o papel `anon`.
--
-- O papel `authenticated` precisa manter EXECUTE: a função é usada dentro das
-- policies de splits, split_shares e settlements, que são avaliadas com os
-- privilégios de quem chama. Por isso o lint 0029 continua aparecendo — é
-- intencional, não uma pendência.

revoke all on function public.is_group_member(uuid) from public;
revoke all on function public.is_group_member(uuid) from anon;
grant execute on function public.is_group_member(uuid) to authenticated;
