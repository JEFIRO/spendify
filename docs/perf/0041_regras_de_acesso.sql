-- PROPOSTA, para revisão. Não foi aplicada em nenhum banco além da cópia local
-- da medição. Medidas e motivos em docs/PERFORMANCE.md.
--
-- As mesmas regras de acesso, escritas para o banco fazer a conta uma vez por
-- consulta em vez de uma vez por linha. Quem vê e quem muda o quê não se altera:
-- tool/perf/acesso.sql compara, tabela por tabela, o que cada tipo de pessoa vê,
-- cria, muda e apaga antes e depois.
--
-- 1. auth.uid(), auth.role() e app_role() dentro de um select viram um valor
--    calculado antes de ler a tabela.
-- 2. "é meu cliente" vira uma lista lida uma vez. A função que respondia linha
--    por linha consultava os vínculos a cada lançamento: o painel do profissional
--    pagava isso por todos os lançamentos de todos os clientes.
-- 3. Doze tabelas tinham duas regras valendo para a leitura, e o banco avaliava as
--    duas. A de escrita passa a valer só para escrever.

begin;

-- Os clientes ativos de quem está perguntando.
create or replace function public.my_client_ids()
returns setof uuid
language sql stable security definer
set search_path to 'public'
as $$
  select l.client_id
  from public.client_professional_links l
  where l.professional_id = auth.uid() and l.status = 'active';
$$;
revoke all on function public.my_client_ids() from public, anon;
grant execute on function public.my_client_ids() to authenticated, service_role;

-- ── Uma regra por operação ───────────────────────────────────────────────────

drop policy accounts_write on public.accounts;
create policy accounts_insert on public.accounts for insert
  with check (user_id = (select auth.uid()));
create policy accounts_update on public.accounts for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy accounts_delete on public.accounts for delete
  using (user_id = (select auth.uid()));

drop policy invoices_write on public.card_invoices;
create policy invoices_insert on public.card_invoices for insert
  with check (user_id = (select auth.uid()));
create policy invoices_update on public.card_invoices for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy invoices_delete on public.card_invoices for delete
  using (user_id = (select auth.uid()));

drop policy cards_write on public.cards;
create policy cards_insert on public.cards for insert
  with check (user_id = (select auth.uid()));
create policy cards_update on public.cards for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy cards_delete on public.cards for delete
  using (user_id = (select auth.uid()));

drop policy links_admin_write on public.client_professional_links;
create policy links_admin_insert on public.client_professional_links for insert
  with check ((select public.app_role()) = 'admin');
create policy links_admin_update on public.client_professional_links for update
  using ((select public.app_role()) = 'admin') with check ((select public.app_role()) = 'admin');
create policy links_admin_delete on public.client_professional_links for delete
  using ((select public.app_role()) = 'admin');

drop policy debts_write on public.debts;
create policy debts_insert on public.debts for insert
  with check (user_id = (select auth.uid()));
create policy debts_update on public.debts for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy debts_delete on public.debts for delete
  using (user_id = (select auth.uid()));

drop policy installments_write on public.installment_purchases;
create policy installments_insert on public.installment_purchases for insert
  with check (user_id = (select auth.uid()));
create policy installments_update on public.installment_purchases for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy installments_delete on public.installment_purchases for delete
  using (user_id = (select auth.uid()));

drop policy recurrences_write on public.recurrences;
create policy recurrences_insert on public.recurrences for insert
  with check (user_id = (select auth.uid()));
create policy recurrences_update on public.recurrences for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy recurrences_delete on public.recurrences for delete
  using (user_id = (select auth.uid()));

drop policy savings_goals_write on public.savings_goals;
create policy savings_goals_insert on public.savings_goals for insert
  with check (user_id = (select auth.uid()));
create policy savings_goals_update on public.savings_goals for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy savings_goals_delete on public.savings_goals for delete
  using (user_id = (select auth.uid()));

drop policy spending_goals_write on public.spending_goals;
create policy spending_goals_insert on public.spending_goals for insert
  with check (user_id = (select auth.uid()));
create policy spending_goals_update on public.spending_goals for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy spending_goals_delete on public.spending_goals for delete
  using (user_id = (select auth.uid()));

drop policy subscriptions_admin_write on public.subscriptions;
create policy subscriptions_admin_insert on public.subscriptions for insert
  with check ((select public.app_role()) = 'admin');
create policy subscriptions_admin_update on public.subscriptions for update
  using ((select public.app_role()) = 'admin') with check ((select public.app_role()) = 'admin');
create policy subscriptions_admin_delete on public.subscriptions for delete
  using ((select public.app_role()) = 'admin');

drop policy transactions_write on public.transactions;
create policy transactions_insert on public.transactions for insert
  with check (user_id = (select auth.uid()));
create policy transactions_update on public.transactions for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy transactions_delete on public.transactions for delete
  using (user_id = (select auth.uid()));

drop policy user_profiles_write on public.user_profiles;
create policy user_profiles_insert on public.user_profiles for insert
  with check (user_id = (select auth.uid()));
create policy user_profiles_update on public.user_profiles for update
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy user_profiles_delete on public.user_profiles for delete
  using (user_id = (select auth.uid()));

-- ── As mesmas regras, com o valor calculado uma vez ───────────────────────────

alter policy accounts_read on public.accounts
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy audit_le_proprio on public.audit_log
  using (user_id = (select auth.uid()) or actor_id = (select auth.uid()));
alter policy invoices_read on public.card_invoices
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy cards_read on public.cards
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy categories_dono on public.categories
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
alter policy links_select on public.client_professional_links
  using (client_id = (select auth.uid()) or professional_id = (select auth.uid()) or (select public.app_role()) = 'admin');
alter policy consent_proprio on public.consents
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
alter policy csv_imports_delete_own on public.csv_imports
  using ((select auth.uid()) = user_id);
alter policy csv_imports_insert_own on public.csv_imports
  with check ((select auth.uid()) = user_id);
alter policy csv_imports_select_own on public.csv_imports
  using ((select auth.uid()) = user_id);
alter policy debts_read on public.debts
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy members_delete on public.group_members
  using (user_id = (select auth.uid()));
alter policy members_insert on public.group_members
  with check (user_id = (select auth.uid()));
alter policy members_select on public.group_members
  using (user_id = (select auth.uid()) or public.is_group_member(group_id));
alter policy groups_delete on public.groups
  using (created_by = (select auth.uid()));
alter policy groups_insert on public.groups
  with check (created_by = (select auth.uid()));
alter policy groups_modify on public.groups
  using (created_by = (select auth.uid()));
alter policy installments_read on public.installment_purchases
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy meetings_delete on public.meetings
  using ((select auth.uid()) = professional_id);
alter policy meetings_insert on public.meetings
  with check ((select auth.uid()) = professional_id and public.is_my_client(client_id));
alter policy meetings_select on public.meetings
  using ((select auth.uid()) = client_id or (select auth.uid()) = professional_id);
alter policy meetings_update on public.meetings
  using ((select auth.uid()) = professional_id or (select auth.uid()) = client_id);
alter policy month_closures_insert on public.month_closures
  with check ((select auth.uid()) = user_id);
alter policy month_closures_select on public.month_closures
  using ((select auth.uid()) = user_id or user_id in (select public.my_client_ids()));
alter policy month_closures_update on public.month_closures
  using ((select auth.uid()) = user_id or user_id in (select public.my_client_ids()));
alter policy prefs_proprias on public.notification_preferences
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
alter policy plans_read on public.plans
  using ((select auth.role()) = 'authenticated');
alter policy professional_notes_delete on public.professional_notes
  using ((select auth.uid()) = professional_id);
alter policy professional_notes_insert on public.professional_notes
  with check ((select auth.uid()) = professional_id and public.is_my_client(client_id));
alter policy professional_notes_select on public.professional_notes
  using ((select auth.uid()) = professional_id);
alter policy professional_notes_update on public.professional_notes
  using ((select auth.uid()) = professional_id);
alter policy recommendations_delete on public.recommendations
  using ((select auth.uid()) = professional_id and status = 'pending');
alter policy recommendations_insert on public.recommendations
  with check ((select auth.uid()) = professional_id and public.is_my_client(client_id));
alter policy recommendations_select on public.recommendations
  using ((select auth.uid()) = client_id or (select auth.uid()) = professional_id);
alter policy recommendations_update on public.recommendations
  using ((select auth.uid()) = client_id or (select auth.uid()) = professional_id);
alter policy recurrences_read on public.recurrences
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy savings_goals_read on public.savings_goals
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy sms_hashes_own on public.sms_imported_hashes
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
alter policy spending_goals_read on public.spending_goals
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy splits_member on public.splits
  using (public.is_group_member(group_id))
  with check (public.is_group_member(group_id) and created_by = (select auth.uid()));
alter policy subcategories_dono on public.subcategories
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
alter policy subscriptions_select on public.subscriptions
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()) or (select public.app_role()) = 'admin');
alter policy support_insert_own on public.support_messages
  with check (user_id = (select auth.uid()) or user_id is null);
alter policy support_select_own on public.support_messages
  using (user_id = (select auth.uid()));
alter policy transactions_read on public.transactions
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy user_profiles_select on public.user_profiles
  using (user_id = (select auth.uid()) or user_id in (select public.my_client_ids()));
alter policy users_insert on public.users
  with check (id = (select auth.uid()));
alter policy users_select on public.users
  using (id = (select auth.uid()) or id in (select public.my_client_ids()) or (select public.app_role()) = 'admin');
alter policy users_update on public.users
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

commit;
