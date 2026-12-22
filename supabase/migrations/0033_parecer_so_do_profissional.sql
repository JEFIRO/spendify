-- O parecer do profissional só o profissional escreve.
--
-- A policy de UPDATE deixa o dono alterar a própria linha, e precisa deixar:
-- é assim que ele encerra o mês. Mas o gatilho de transição só olha `status`,
-- então o cliente conseguia reescrever review_note e os blocos 6 e 8 depois da
-- aprovação, e o relatório saía com o texto dele assinado pelo profissional.
--
-- O nome começa com "autoria" de propósito: gatilhos rodam em ordem
-- alfabética e este precisa ver o que o cliente mandou, antes de
-- check_transition preencher reviewed_by, approved_at e afins.
--
-- auth.uid() nulo é o servidor (migração, exclusão de conta), não um usuário:
-- anônimo já é barrado pela RLS.
create or replace function public.month_closure_autoria()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if auth.uid() is null then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if num_nonnulls(new.review_note, new.pontos_identificados,
                    new.plano_de_acoes, new.reviewed_by, new.reviewed_at,
                    new.approved_at) > 0 then
      raise exception 'Só o profissional vinculado escreve o parecer do mês.'
        using errcode = 'insufficient_privilege';
    end if;
    return new;
  end if;

  if (new.user_id, new.month) is distinct from (old.user_id, old.month) then
    raise exception 'Um fechamento não muda de dono nem de mês.'
      using errcode = 'insufficient_privilege';
  end if;

  if (new.review_note, new.pontos_identificados, new.plano_de_acoes,
      new.reviewed_by, new.reviewed_at, new.approved_at)
     is distinct from
     (old.review_note, old.pontos_identificados, old.plano_de_acoes,
      old.reviewed_by, old.reviewed_at, old.approved_at)
     and not public.is_my_client(old.user_id) then
    raise exception 'Só o profissional vinculado escreve o parecer do mês.'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$;

revoke execute on function public.month_closure_autoria() from public, anon, authenticated;

drop trigger if exists month_closures_autoria on public.month_closures;
create trigger month_closures_autoria
  before insert or update on public.month_closures
  for each row execute function public.month_closure_autoria();
