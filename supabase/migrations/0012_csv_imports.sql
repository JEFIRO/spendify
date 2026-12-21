-- Registro de cada importação de planilha.
--
-- Serve a duas coisas. A primeira é o limite do plano grátis: uma importação
-- por mês (critério 5 do PRD), e para contar isso é preciso saber quando cada
-- uma aconteceu — contar linhas de transactions não serve, porque uma
-- planilha traz muitas linhas e o limite é por importação.
--
-- A segunda é poder desfazer: guardando o nome do arquivo e quantas linhas
-- entraram, dá para dizer ao cliente o que veio de onde.

create table if not exists public.csv_imports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  file_name text,
  row_count integer not null default 0,
  imported_at timestamptz not null default now()
);

create index if not exists csv_imports_user_month_idx
  on public.csv_imports (user_id, imported_at desc);

alter table public.csv_imports enable row level security;

-- Cada um vê e cria só as suas. Sem política de update: uma importação é um
-- fato passado, não se edita.
drop policy if exists csv_imports_select_own on public.csv_imports;
create policy csv_imports_select_own on public.csv_imports
  for select using (auth.uid() = user_id);

drop policy if exists csv_imports_insert_own on public.csv_imports;
create policy csv_imports_insert_own on public.csv_imports
  for insert with check (auth.uid() = user_id);

drop policy if exists csv_imports_delete_own on public.csv_imports;
create policy csv_imports_delete_own on public.csv_imports
  for delete using (auth.uid() = user_id);
