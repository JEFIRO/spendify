-- Tira os gatilhos da API pública.
--
-- Uma função de gatilho precisa ser SECURITY DEFINER para decidir sozinha
-- quem pode o quê. Mas o PostgREST expõe toda função de `public` como
-- endpoint RPC, e o linter do Supabase apontava cada uma delas como chamável
-- por qualquer um — inclusive sem estar logado.
--
-- Na prática, chamar um gatilho direto por RPC falha ("can only be called as
-- a trigger"), então o risco era pequeno. Mas depender disso é depender de
-- uma mensagem de erro: basta uma dessas funções ganhar um caminho que não
-- toque em `new`/`old` para virar uma porta de verdade. O gatilho continua
-- rodando normalmente depois disto, porque quem o executa é o Postgres, não
-- o papel de quem fez a requisição.
--
-- **De `public`, não dos papéis.** A primeira versão desta migração revogava
-- de `anon, authenticated` e não tirou nada: nenhum dos dois tinha EXECUTE
-- próprio — herdavam de PUBLIC, que o Postgres concede por padrão em toda
-- função nova. No `proacl` isso aparece como `=X/postgres`: a entrada sem
-- papel à esquerda é PUBLIC. Enquanto ela estiver lá, revogar de um papel
-- específico não muda nada, e o advisor continua apontando.
--
-- As funções de RLS (`is_my_client`, `owns_or_advises`, `app_role`,
-- `active_plan`, `is_group_member`) NÃO entram aqui de propósito: as
-- políticas rodam com o papel de quem consulta, então tirar o EXECUTE delas
-- quebraria a leitura de quase tudo. Elas seguem apontadas pelo advisor, e
-- é uma escolha, não um descuido.

revoke execute on function public.block_writes_in_closed_month() from public;
revoke execute on function public.check_month_closure_transition() from public;
revoke execute on function public.month_closure_starts_open() from public;
revoke execute on function public.check_recommendation_transition() from public;
revoke execute on function public.recommendation_starts_pending() from public;
revoke execute on function public.guard_meeting_update() from public;

-- Esta não é gatilho, é consultada por um: ninguém de fora precisa perguntar
-- se o mês de um uuid qualquer está trancado.
revoke execute on function public.month_is_locked(uuid, date) from public;
