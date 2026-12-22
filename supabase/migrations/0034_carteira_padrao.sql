-- Todo cliente começa com uma "Minha Carteira" zerada: o dinheiro em espécie
-- que qualquer pessoa tem, e um lugar para o primeiro lançamento antes de
-- cadastrar o banco.
--
-- Mora no banco, e não na tela de cadastro, porque a linha de public.users
-- nasce por mais de um caminho (cadastro por e-mail, primeiro login social).
--
-- É só um começo: quem arquiva ou exclui a carteira não a recebe de volta.
-- O profissional fica de fora, porque ele não lança dinheiro no app.

create or replace function public.criar_carteira_padrao()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role = 'client' and not exists (
    select 1 from public.accounts where user_id = new.id and kind = 'cash'
  ) then
    insert into public.accounts
      (user_id, name, kind, image_id, category_name, category_color, category_icon)
    values
      (new.id, 'Minha Carteira', 'cash', 'carteira', 'Carteira', '#4dd0e1', 'wallet');
  end if;
  return new;
end $$;

-- Função de gatilho não é para ser chamada por ninguém (ver 0019).
revoke all on function public.criar_carteira_padrao() from public, anon, authenticated;

drop trigger if exists users_carteira_padrao on public.users;
create trigger users_carteira_padrao
  after insert on public.users
  for each row execute function public.criar_carteira_padrao();

-- Quem já usa o app ganha a sua, no fim da ordem que escolheu.
insert into public.accounts
  (user_id, name, kind, image_id, category_name, category_color, category_icon, sort_order)
select u.id, 'Minha Carteira', 'cash', 'carteira', 'Carteira', '#4dd0e1', 'wallet',
       coalesce((select max(a.sort_order) + 1 from public.accounts a where a.user_id = u.id), 0)
  from public.users u
 where u.role = 'client'
   and not exists (select 1 from public.accounts a where a.user_id = u.id and a.kind = 'cash');
