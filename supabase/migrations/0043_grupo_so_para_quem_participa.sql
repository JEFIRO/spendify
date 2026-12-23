-- Só quem participa lê o grupo.
--
-- A 0001 deixou a leitura de `groups` aberta a todos, para o convite achar o
-- grupo pelo código. Com isso, qualquer pessoa, até sem login, listava todos
-- os grupos com os códigos, entrava em qualquer um e via as despesas dele.
--
-- Agora o convite passa por uma função que só responde a quem já tem o código.

create or replace function public.grupo_do_convite(p_codigo text)
returns table(id uuid, name text)
language sql stable security definer set search_path = public
as $$
  select g.id, g.name from public.groups g
  where g.invite_code = upper(trim(p_codigo));
$$;

revoke execute on function public.grupo_do_convite(text) from public, anon;
grant execute on function public.grupo_do_convite(text) to authenticated;

-- `created_by`: quem cria lê a linha antes de virar participante.
drop policy if exists groups_select on public.groups;
create policy groups_select on public.groups for select to authenticated
  using (created_by = auth.uid() or public.is_group_member(id));
