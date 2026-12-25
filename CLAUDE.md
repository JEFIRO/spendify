# CLAUDE.md — KesFINapp

> **Mapa, não manual.** Onde este arquivo ou outro documento divergir do código,
> vale o código: avise e corrija o documento na mesma mudança.

App de finanças da família, em pt-BR, com revisão mensal por um profissional.
Flutter + GetX + Supabase, derivado do Spendify. Está em piloto: o único projeto
Supabase que existe guarda dados reais.

## Comandos

```bash
flutter run                              # ver no aparelho; não gere APK sem pedido
flutter run -t lib/main_monthly.dart     # só o resumo do mês, sem login nem banco
flutter run -t lib/main_accounts.dart    # só Contas, idem
flutter analyze --no-fatal-infos --no-fatal-warnings lib test
flutter test -r failures-only > build/teste.log 2>&1; echo "exit $?"; tail -20 build/teste.log
```

**Verde = as duas últimas com saída 0.** Rode antes de propor commit; vermelho não
sobe. O analisador já tem avisos antigos: não some novos. A suíte leva minutos;
durante o trabalho, rode só o arquivo de teste do assunto.

## Onde as coisas moram

```
lib/data/repositories/  toda consulta nova ao Supabase entra aqui
lib/model/              regra de dinheiro: função pura, com teste
lib/controller/         GetX; tela que lê do banco usa o mixin LeDoBanco
lib/view/shared/        procure aqui antes de criar componente
supabase/migrations/    o schema; nunca edite uma migração já aplicada
docs/perf/*.sql         propostas NÃO aplicadas (reservam 0040 e 0041)
```

- Controllers antigos ainda chamam `supabaseC` direto. Não copie o padrão.
- A tela de Contas é `ContasScreen` (`view/accounts/`). `AccountsScreen`
  (`view/finance/`) só abre a transferência. Confira quem importa a tela antes de
  editar: há telas e widgets herdados sem uso.

## Regras de dinheiro (sem exceção)

1. Saldo vem do banco (`user_balances`, `account_balances`) ou do
   `SelectedMonthController`. Nunca de `totalIncome - totalExpense`: essa conta
   ignora saldo inicial e transferências e soma pendentes.
2. Compra no cartão é despesa na data da compra e não mexe em conta. Pagar a
   fatura é **transferência**, não despesa.
3. Transferência entre contas e aporte em meta são neutros no mês.
4. Pendente não entra no saldo. O que vem de CSV, SMS ou recorrência nasce pendente;
   a voz só preenche o formulário, e quem salva é a pessoa. Só `auto_settle` e o
   "Entrar já como efetivada" da planilha, que a própria pessoa liga, efetivam sozinhos.
5. Parcelas somam exatamente o total; o resto dos centavos vai na primeira.
6. Mês enviado ou aprovado é travado no banco; só o profissional reabre. Sem
   profissional autorizado, o próprio cliente reabre o enviado (0044). O banco
   tem 4 estados (`open`, `submitted`, `changes_requested`, `approved`), embora a
   spec descreva 6: não crie os outros.
7. O app descreve, o profissional recomenda. Insight automático nunca aconselha nem
   se parece com recomendação. Nenhum texto culpa quem gastou.

## Como trabalhar aqui

1. **Pense antes de codar.** Exponha dúvidas e tradeoffs. Alvo ambíguo: pergunte
   antes de planejar.
2. **Simplicidade primeiro.** O mínimo que resolve o pedido; sem abstração de uso
   único nem flexibilidade não pedida.
3. **Mudança cirúrgica.** Toque só no que o pedido exige e siga o estilo do arquivo
   (nomes novos e comentários em português, comentário explica o porquê). Remova só
   os órfãos que você criou; código morto antigo, aponte.
4. **Critério de sucesso antes.** Em bug, confirme que ele ainda existe e escreva o
   teste que falha. Passar no teste não é ter visto no aparelho: diga qual dos dois
   você fez.

## Convenções

- Valor e data na tela passam por `Fmt` (`lib/config/formatters.dart`); quantia usa
  estilo `amount*`. Medida e cor vêm de `AppDimens`, `AppTypography` e `AppColor`.
- Ação em lançamento muda a tela no toque e grava por trás, com "Desfazer". Use
  `view/shared/acao_imediata.dart`; não ponha a tela para esperar a rede.
- Toda escrita no banco corre dentro de `audited('nome', …)`. Tela, ação, tabela ou
  RPC nova entra em `lib/auditoria/nomes_do_app.dart`; um teste cobra.
- O nome do app sai de `Identidade.nome`. "spendify" e "appCarlos" são codinomes:
  não os use em identificador permanente (pacote, bucket).
- Commit em português, dizendo o que muda para quem usa. Uma mudança por commit.

## Cuidado: o que falha em silêncio

- ⚠️ **View nova** precisa entrar em `_tabelasDaView`
  (`lib/services/cache_de_leitura.dart`). Sem isso, a tela segue com o número velho
  depois de uma gravação.
- ⚠️ **Recriar view** sem `with (security_invoker = true)` fura a RLS. Já aconteceu.
- ⚠️ **O PostgREST corta em 1000 linhas sem avisar.** Lista que cresce usa
  `paginado()` (`livro_do_mes.dart`).
- ⚠️ **Teste SQL reprovado termina com saída 0.** Leia a coluna do resultado. Teste
  de RLS sem `set local role authenticated` passa sem provar nada.
- ⚠️ **`professional_notes` inverte a regra:** o cliente não pode ler. Não acrescente
  `client_id` à política por simetria.
- ⚠️ **O `.env` vai dentro do APK.** Só chave publicável, nunca `service_role`. A
  variável é `SUPABASE_ANONKEY`, sem `_` antes de `KEY`.
- ⚠️ **Mudou o texto da política de privacidade?** Mude `versaoDosTextos` junto,
  senão o aceite antigo passa a valer para um texto que ninguém leu.

## Peça confirmação antes

- Migração, SQL de escrita ou teste SQL pelo MCP do Supabase: ele aponta para o
  banco real. Teste antes num Postgres local (`tool/perf/preparar.sh` mostra como; a
  0042 para o script, porque exige `pg_cron`). Consulta que só lê pode.
- Apagar dado, commit, push e geração de APK.
- **O repositório é público.** Nunca `git add -A`: adicione arquivo por arquivo. O
  PRD, o relatório de testes e as capturas de `docs/auditoria/` (mostram saldos) não
  sobem, nem trechos deles.

## Fontes da verdade

- Skill `prd` (local, fora do Git): requisitos e critérios de aceite. **Antes de
  criar ou mudar regra de negócio.**
- `PRODUCT.md`: público, voz, princípios e o que já está pronto. **Antes de escrever
  texto de tela.**
- `DESIGN.md`: cor, tipo, espaço e componentes. **Antes de mexer em tela.**
- `docs/SEMANAS_*.md`: o porquê do modelo de dados e da RLS. **Antes de mudar o
  schema.**
- `docs/PERFORMANCE.md`: cache, fila e como medir. **Antes de mexer em leitura,
  gravação ou lentidão.**
- `docs/AUDITORIA_TELEMETRIA.md`: o que se coleta e o que é proibido. **Antes de
  registrar evento ou campo novo.**
- `docs/CONFIG_GOOGLE_AUTH.md`: **quando o login do Google falhar.**

---

**Funciona se:** nenhum número diverge entre telas, o diff traz só o pedido e as
dúvidas de regra aparecem antes do código. Teto: 150 linhas. Passou disso, mova o
assunto para `docs/` e deixe aqui a linha que diz quando ler.
