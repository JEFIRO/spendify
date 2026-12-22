-- As categorias deixam de ser uma lista fixa no código e viram do cliente.
--
-- Até aqui categoria era uma constante em Dart: a mesma para todo mundo, e o
-- botão "+" criava uma que sumia ao fechar a tela. Quem gasta com "Pilates"
-- ou "Ração" não tinha onde pôr. Agora cada pessoa tem as suas, com cor e
-- ícone próprios, e o que ela cria fica.
--
-- Por que a cor e o ícone moram aqui, e não numa tabela de aparência: eles
-- são a categoria. Quem vê a lista reconhece "Alimentação" pelo círculo bege
-- com o garfo antes de ler a palavra. Separar isso em outro lugar faria duas
-- consultas para desenhar uma linha.
--
-- O ícone é guardado pelo NOME ('fork_knife'), nunca pelo codepoint. Um
-- codepoint muda quando o pacote de ícones é atualizado, e as categorias de
-- todo mundo apareceriam com o desenho errado de uma versão para a outra.

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  -- ARGB inteiro, como o Flutter guarda cor.
  color_value bigint not null,
  -- Nome estável do ícone no catálogo do app.
  icon_name text not null default 'shapes',
  type text not null check (type in ('income', 'expense')),
  -- Entra no card "Despesas por Categoria" do Resumo.
  show_in_summary boolean not null default true,
  -- Ordem que o cliente arrumar; empate decide pelo nome.
  sort_order int not null default 100,
  created_at timestamptz not null default now()
);

create table if not exists public.subcategories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  -- Nulos herdam da categoria: é o normal, e poupa o cliente de escolher
  -- duas vezes a mesma coisa.
  color_value bigint,
  icon_name text,
  created_at timestamptz not null default now()
);

-- Duas categorias com o mesmo nome no mesmo tipo seriam indistinguíveis na
-- lista. "Mercado" e "mercado" também, então a unicidade ignora a caixa.
create unique index if not exists categories_nome_unico
  on public.categories (user_id, type, lower(trim(name)));

create unique index if not exists subcategories_nome_unico
  on public.subcategories (user_id, category_id, lower(trim(name)));

create index if not exists categories_do_cliente
  on public.categories (user_id, type, sort_order, name);

create index if not exists subcategories_da_categoria
  on public.subcategories (category_id, name);

alter table public.categories enable row level security;
alter table public.subcategories enable row level security;

-- Categoria é coisa de quem a criou. O profissional vê os lançamentos do
-- cliente, que carregam o nome da categoria dentro deles; não precisa — nem
-- deve — mexer na lista de categorias de ninguém.
drop policy if exists categories_dono on public.categories;
create policy categories_dono on public.categories
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists subcategories_dono on public.subcategories;
create policy subcategories_dono on public.subcategories
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

comment on column public.categories.icon_name is
  'Nome do ícone no catálogo do app (icon_catalog.dart). Nunca um codepoint.';
comment on column public.categories.show_in_summary is
  'Falso tira a categoria do card por categoria do Resumo, sem apagar os lançamentos.';
comment on column public.subcategories.color_value is
  'Nulo herda a cor da categoria.';
