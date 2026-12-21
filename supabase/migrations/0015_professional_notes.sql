-- Anotações privadas do profissional sobre o cliente.
--
-- A regra de visibilidade aqui é o INVERSO de todo o resto do app. Em
-- qualquer outra tabela o cliente é dono e o profissional vinculado espia;
-- nesta, o profissional é dono e **o cliente não vê nada**. São as notas de
-- quem atende — impressões, pontos a tocar na reunião, o que ainda não se
-- diz na cara do cliente.
--
-- Por isso não há nenhuma política que mencione o client_id na leitura. Um
-- `or auth.uid() = client_id` posto aqui por simetria, sem pensar, abriria
-- as anotações para a pessoa sobre quem elas falam.

create table if not exists public.professional_notes (
  id uuid primary key default gen_random_uuid(),
  professional_id uuid not null references auth.users(id) on delete cascade,
  client_id uuid not null references auth.users(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists professional_notes_pair_idx
  on public.professional_notes (professional_id, client_id, created_at desc);

alter table public.professional_notes enable row level security;

-- Só quem escreveu, e só sobre cliente que é seu.
drop policy if exists professional_notes_select on public.professional_notes;
create policy professional_notes_select on public.professional_notes
  for select using (auth.uid() = professional_id);

drop policy if exists professional_notes_insert on public.professional_notes;
create policy professional_notes_insert on public.professional_notes
  for insert with check (
    auth.uid() = professional_id and public.is_my_client(client_id)
  );

drop policy if exists professional_notes_update on public.professional_notes;
create policy professional_notes_update on public.professional_notes
  for update using (auth.uid() = professional_id);

drop policy if exists professional_notes_delete on public.professional_notes;
create policy professional_notes_delete on public.professional_notes
  for delete using (auth.uid() = professional_id);
