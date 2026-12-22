-- Quem tinha um mês enviado ou aprovado não conseguia excluir a conta.
--
-- Apagar o usuário leva os lançamentos por cascade, e cada um passa pelo
-- gatilho que protege o mês fechado. O fechamento ainda estava lá, o gatilho
-- recusava, e a exclusão inteira voltava atrás. Ou seja: justamente a família
-- que chegou ao relatório ficava sem o direito de apagar os dados.
--
-- A trava continua valendo para todo o resto. Aqui os fechamentos saem antes,
-- na mesma transação: ou vai tudo, ou não vai nada.
--
-- As mensagens de suporte também saem. A chave delas é `set null`, então
-- sobreviviam à conta com o e-mail e o texto que a pessoa escreveu.
create or replace function public.delete_my_account()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  u uuid := auth.uid();
  n_tx int; n_cont int; n_cart int; n_div int;
begin
  if u is null then
    raise exception 'Sem sessão.' using errcode = '42501';
  end if;

  select count(*) into n_tx   from public.transactions where user_id = u;
  select count(*) into n_cont from public.accounts     where user_id = u;
  select count(*) into n_cart from public.cards        where user_id = u;
  select count(*) into n_div  from public.debts        where user_id = u;

  insert into public.deletion_receipts(resumo)
  values (jsonb_build_object(
    'movimentacoes', n_tx, 'contas', n_cont,
    'cartoes', n_cart, 'dividas', n_div));

  delete from public.month_closures   where user_id = u;
  delete from public.support_messages where user_id = u;

  -- Apagar o usuário de auth leva tudo junto pelos cascades já declarados.
  delete from auth.users where id = u;

  return jsonb_build_object('apagado', true,
    'movimentacoes', n_tx, 'contas', n_cont, 'cartoes', n_cart, 'dividas', n_div);
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
