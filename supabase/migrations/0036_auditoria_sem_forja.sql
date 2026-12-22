-- Fecha a gravação de auditoria falsa.
--
-- Duas portas estavam abertas:
--
-- 1. Sem login. A 0029 revogou de PUBLIC, e isso não basta quando o papel tem
--    EXECUTE próprio: o Supabase concede a `anon` e `authenticated` por
--    padrão em toda função nova. É o inverso do que a 0019 encontrou, então
--    aqui se revoga dos dois lados.
--
-- 2. Com login. `p_user` vinha de quem chama e ninguém conferia. Qualquer
--    cliente gravava uma linha no histórico de qualquer outro. O `actor_id`
--    sai de auth.uid() e denunciaria o autor, mas a linha estaria lá.

create or replace function public.audit(
  p_user uuid, p_acao text, p_entidade text,
  p_entidade_id uuid default null,
  p_antes jsonb default null, p_depois jsonb default null
) returns void
language plpgsql security definer set search_path = public
as $$
begin
  -- `is not true`, e não `not`: sem sessão a comparação dá nulo, e
  -- `if not null` deixaria passar.
  if public.owns_or_advises(p_user) is not true then
    raise exception 'Sem permissão para registrar em nome deste usuário.'
      using errcode = '42501';
  end if;

  insert into public.audit_log(user_id, actor_id, acao, entidade, entidade_id, antes, depois)
  values (p_user, auth.uid(), p_acao, p_entidade, p_entidade_id, p_antes, p_depois);
end;
$$;

revoke execute on function public.audit(uuid,text,text,uuid,jsonb,jsonb) from public, anon;
grant execute on function public.audit(uuid,text,text,uuid,jsonb,jsonb) to authenticated;

-- Já recusava sem sessão por dentro. Agora nem chega a rodar.
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- Gatilho: quem executa é o Postgres. Ninguém precisa chamar por fora.
revoke execute on function public.block_duplicate_billing() from public, anon, authenticated;

-- Rodam com o papel de quem chama, então o risco é baixo; fixar o caminho
-- tira a dúvida e o aviso do verificador.
alter function public.settle_transaction(uuid, text, date) set search_path = public;
alter function public.unsettle_transaction(uuid) set search_path = public;
