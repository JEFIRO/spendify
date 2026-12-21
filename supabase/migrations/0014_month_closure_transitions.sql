-- Quem pode mover o fechamento para onde.
--
-- Sem isto, a tabela aceita qualquer salto: um cliente aprovaria o próprio
-- mês e liberaria o relatório sem revisão nenhuma, que é exatamente o que o
-- critério 9 existe para impedir. A política de RLS deixa os dois lados
-- escreverem na linha; é aqui que se decide o que cada um pode escrever.
--
--   cliente:      open|changes_requested → submitted
--   profissional: submitted → changes_requested | approved
--                 approved  → changes_requested   (reabrir, se errou)
--
-- Reabrir é do profissional, nunca do cliente: se o cliente pudesse reabrir
-- um mês aprovado, o relatório aprovado passaria a descrever outro mês.

create or replace function public.check_month_closure_transition()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  dono boolean;
  revisor boolean;
begin
  if new.status = old.status then
    return new;
  end if;

  dono := (auth.uid() = old.user_id);
  revisor := public.is_my_client(old.user_id);

  -- O cliente encerra o mês e manda revisar.
  if old.status in ('open', 'changes_requested') and new.status = 'submitted' then
    if not dono then
      raise exception 'Só o dono do mês pode encerrá-lo.'
        using errcode = 'insufficient_privilege';
    end if;
    new.submitted_at := now();
    new.review_note := null;

  -- O profissional pede complementação ou aprova.
  elsif old.status = 'submitted'
        and new.status in ('changes_requested', 'approved') then
    if not revisor then
      raise exception 'Só o profissional vinculado pode revisar este mês.'
        using errcode = 'insufficient_privilege';
    end if;
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
    if new.status = 'approved' then
      new.approved_at := now();
    end if;

  -- Reabrir um mês aprovado, se o profissional errou.
  elsif old.status = 'approved' and new.status = 'changes_requested' then
    if not revisor then
      raise exception 'Só o profissional vinculado pode reabrir um mês aprovado.'
        using errcode = 'insufficient_privilege';
    end if;
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
    new.approved_at := null;

  else
    raise exception 'Passo inválido no fechamento: % → %.', old.status, new.status
      using errcode = 'check_violation';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists month_closures_check_transition on public.month_closures;
create trigger month_closures_check_transition
  before update of status on public.month_closures
  for each row execute function public.check_month_closure_transition();

-- Um fechamento nasce aberto. Nascer 'approved' seria o mesmo furo que o
-- gatilho acima fecha, por outra porta.
create or replace function public.month_closure_starts_open()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.status is distinct from 'open' then
    raise exception 'Um fechamento começa aberto.'
      using errcode = 'check_violation';
  end if;
  new.month := date_trunc('month', new.month)::date;
  return new;
end;
$$;

drop trigger if exists month_closures_starts_open on public.month_closures;
create trigger month_closures_starts_open
  before insert on public.month_closures
  for each row execute function public.month_closure_starts_open();
