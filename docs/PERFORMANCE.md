# Desempenho e resposta visual

Medido num Samsung SM-A115M (Galaxy A11: 3 GB de RAM, Android 12, 720×1560 a
60 Hz), com o app compilado em PROFILE. O aparelho é de entrada de propósito: o
que fica bom nele fica bom em qualquer outro.

## 1. Como foi medido

**O app** é o de verdade, da vinheta ao último diálogo. Só mudam duas coisas: o
identificador do pacote (`.perf`, para não encostar no app instalado) e o
endereço do servidor.

**O servidor** é uma réplica local. As migrações deste repositório rodam num
PostgreSQL local, com a mesma RLS, e um pequeno gateway faz o papel do Supabase.
Foi assim por dois motivos: o único projeto que existe guarda dados reais e não
pode receber massa de teste, e a rede precisa ser igual antes e depois. A massa
tem 24 meses e 1.735 lançamentos, 6 contas, 3 cartões, 10 contas fixas e as
pendências que o roteiro usa.

**A rede** foi calibrada no próprio aparelho, contra o projeto real: 24 chamadas
em série na mesma conexão deram mediana de 0,29 s, e uma em cada quatro passou de
0,8 s. O perfil "boa" usa 285 ms por requisição, 10 Mb/s e 85 ms por conexão
nova; o "3G", 700 ms, 1,6 Mb/s e 600 ms. As medidas saem com a mediana, sem os
picos: no uso real, os tempos de antes são piores do que os desta página.

**O roteiro** passa pelos 79 itens do inventário e faz o mesmo em cada um: abrir
a frio, abrir a quente, abrir contando rebuilds, trocar de mês, a ação
principal, 5 s de rolagem, folhas e diálogos. Três tempos saem de cada toque,
todos do relógio dos próprios quadros:

- **1ª reação**: o primeiro quadro em que algo mudou na tela;
- **conteúdo**: o primeiro quadro com o que a tela tem de útil;
- **pronto**: a última mudança visível.

O que fica fora do alcance de um roteiro é respondido com dados de teste:
escolha de arquivo, leitura de SMS, voz, impressão e compartilhamento. Telas que
hoje não têm caminho no app foram abertas direto pela rota.

A árvore de acessibilidade fica ligada durante a medição, antes e depois. Num
celular sem leitor de tela o app trabalha um pouco menos que isto.

### Repetir a medição

```sh
# 1. banco local em 127.0.0.1:55432 e a massa de dados
tool/perf/preparar.sh
# 2. o servidor de mentira
PERF_SAIDA=build/perf/resultados.jsonl node tool/perf/gateway.mjs
# 3. o APK do roteiro
flutter build apk --profile -t integration_test/roteiro_test.dart \
  --target-platform android-arm --android-project-arg=perf=true
adb install -r build/app/outputs/flutter-apk/app-profile.apk
# 4. medir e virar CSV
node tool/perf/medir.mjs rodar after
node tool/perf/medir.mjs csv after
# 5. refazer as tabelas desta página
node tool/perf/comparar.mjs documento
```

A massa é relativa ao dia em que é gerada, e o roteiro procura alguns
lançamentos pelo nome. Gere a massa uma vez e use a mesma nas duas medições.

Em debug e profile, `RegistroDeRede`
(`lib/services/registro_de_rede.dart`) anota cada chamada ao Supabase: tabela ou
RPC, filtros, status, duração, bytes e a tela que pediu. É dele que saem as
colunas de rede.

Dados brutos: [`docs/perf/baseline.csv`](perf/baseline.csv).

## 2. Inventário de telas e fluxos

<!-- tabela: inventario -->
| Nº | Tela ou fluxo | Código | Como se chega |
| --: | --- | --- | --- |
| 1 | Abrir o app com sessão (vinheta e sincronização inicial) | `lib/controller/splash/splash_controller.dart` | ícone do app |
| 2 | Primeira abertura: vinheta e boas-vindas | `lib/view/landing` | ícone do app, sem sessão |
| 3 | Entrar | `lib/view/auth/login_screen.dart` | Boas-vindas › Começar |
| 4 | Criar conta | `lib/view/auth/register_screen.dart` | nenhum caminho hoje |
| 5 | Esqueci a senha | `lib/view/auth/forgot_password_screen.dart` | nenhum caminho hoje |
| 6 | Primeiros passos (onboarding) | `lib/view/onboarding/onboarding_screen.dart` | primeiro acesso |
| 7 | Diagnóstico | `lib/view/diagnosis/diagnosis_screen.dart` | depois dos primeiros passos |
| 8 | Política de privacidade | `lib/view/profile/politica_privacidade.dart` | Privacidade e dados › Ler a política |
| 9 | Menu lateral | `lib/widgets/app_drawer.dart` | Início › menu |
| 10 | Leque do botão + | `lib/widgets/bottom_navigation.dart` | Início › + |
| 11 | Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | `lib/view/home/home_screen.dart` | raiz do app |
| 12 | Seletor de mês | `lib/view/monthly/month_picker_sheet.dart` | Início › nome do mês |
| 13 | Folha de transações | `lib/view/home/components/transactions_sheet.dart` | Início › Economia mensal |
| 14 | Tendência da categoria | `lib/view/home/components/category_trend_sheet.dart` | Início › Despesas por categoria |
| 15 | Tags da categoria | `lib/view/home/components/category_trend_sheet.dart` | Início › Despesas por categoria |
| 16 | Editar categoria | `lib/view/home/components/category_trend_sheet.dart` | Início › Despesas por categoria › ⋮ |
| 17 | Resumo mensal (rota /monthly) | `lib/view/monthly/monthly_screen.dart` | nenhum caminho hoje |
| 18 | Receitas | `lib/view/wallet/entry_list_screen.dart` | menu |
| 19 | Despesas | `lib/view/wallet/entry_list_screen.dart` | menu |
| 20 | Fluxo: efetivar no próprio mês | `lib/view/wallet/settle_action.dart` | Despesas › ícone de status |
| 21 | Fluxo: voltar para pendente | `lib/view/wallet/settle_action.dart` | Despesas › ícone de status |
| 22 | Fluxo: efetivar vencida de outro mês (diálogo) | `lib/view/wallet/settle_action.dart` | Despesas › ícone de status |
| 23 | Fluxo: efetivar conta fixa de outro mês (diálogo) | `lib/view/wallet/settle_action.dart` | Despesas › ícone de status |
| 24 | Fluxo: desfazer a efetivação | `lib/view/wallet/settle_action.dart` | SnackBar › Desfazer |
| 25 | Detalhes do lançamento | `lib/view/wallet/entry_detail_screen.dart` | Despesas › item |
| 26 | Menu do lançamento e alterar valor | `lib/view/wallet/entry_menu.dart` | Despesas › ⋮ |
| 27 | Fluxo: duplicar | `lib/view/wallet/entry_menu.dart` | Despesas › ⋮ › Duplicar |
| 28 | Fluxo: pagamento parcial | `lib/view/wallet/entry_menu.dart` | Despesas › ⋮ › Pagamento parcial |
| 29 | Fluxo: transformar em reembolso | `lib/view/wallet/entry_menu.dart` | Despesas › ⋮ › Reembolso |
| 30 | Fluxo: excluir lançamento | `lib/view/wallet/entry_menu.dart` | Despesas › ⋮ › Excluir |
| 31 | Nova despesa | `lib/view/wallet/new_entry_screen.dart` | + › Despesa |
| 32 | Nova receita | `lib/view/wallet/new_entry_screen.dart` | + › Receita |
| 33 | Folhas do formulário (repetição, calculadora, categoria, conta, tags, data) | `lib/view/wallet/new_entry_sheets.dart` | Nova despesa |
| 34 | Editar lançamento | `lib/view/wallet/new_entry_screen.dart` | Despesas › ⋮ › Editar |
| 35 | Lançamento rápido e entrada por áudio | `lib/view/wallet/add_transaction_screen.dart` | Detalhes da transação › editar |
| 36 | Editar transação (tela antiga) | `lib/view/wallet/edit_transaction_screen.dart` | nenhum caminho hoje |
| 37 | Todos os lançamentos | `lib/view/wallet/all_transaction_screen.dart` | Relatórios › Ver os lançamentos |
| 38 | Detalhes da transação | `lib/view/wallet/transaction_details_screen.dart` | Todos os lançamentos › item |
| 39 | Importar SMS | `lib/view/wallet/sms_import_screen.dart` | nenhum caminho hoje |
| 40 | Folha antiga de lançamento (CommonBottomSheet) | `lib/widgets/common_bottom_sheet.dart` | nenhum caminho hoje |
| 41 | Contas | `lib/view/accounts/accounts_screen.dart` | menu |
| 42 | Detalhes da conta | `lib/view/accounts/account_detail_screen.dart` | Contas › conta |
| 43 | Formulário da conta | `lib/view/accounts/account_form_screen.dart` | Contas › + |
| 44 | Escolher imagem da conta | `lib/view/accounts/image_picker_screen.dart` | Formulário da conta › imagem |
| 45 | Detalhamento das contas | `lib/view/accounts/accounts_breakdown_sheet.dart` | Contas › detalhamento |
| 46 | Evolução do saldo da conta | `lib/view/accounts/account_chart_sheet.dart` | Detalhes da conta › gráfico |
| 47 | Movimentações da conta | `lib/view/accounts/account_entries_sheet.dart` | Contas › movimentações |
| 48 | Ações da conta e transferir | `lib/view/accounts/account_actions_sheet.dart` | Detalhes da conta › + |
| 49 | Diálogos da conta (ajustar saldo, arquivar, excluir, ordem) | `lib/view/accounts/accounts_dialogs.dart` | Contas › ⋮ |
| 50 | Transferência entre contas | `lib/view/finance/accounts_screen.dart` | + › Transferência |
| 51 | Cartões e faturas | `lib/view/finance/cards_screen.dart` | menu |
| 52 | Detalhes do cartão | `lib/view/cards/card_detail_screen.dart` | Cartões › cartão |
| 53 | Formulário do cartão | `lib/view/cards/card_form_screen.dart` | Cartões › + |
| 54 | Fluxo: pagar fatura | `lib/view/cards/pay_invoice_sheet.dart` | Cartões › Pagar |
| 55 | Detalhamento da fatura | `lib/view/cards/invoice_breakdown_sheet.dart` | Detalhes do cartão › Detalhamento |
| 56 | Diálogos do cartão (ordem, arquivados, arquivar, excluir, dia, conta) | `lib/view/cards/cards_dialogs.dart` | Cartões › ⋮ |
| 57 | A confirmar | `lib/view/finance/pending_screen.dart` | menu |
| 58 | Contas fixas | `lib/view/finance/recurrences_screen.dart` | menu |
| 59 | Dívidas | `lib/view/finance/debts_screen.dart` | menu |
| 60 | Fluxo: importar planilha | `lib/view/finance/csv_import_screen.dart` | menu |
| 61 | Fechamento do mês | `lib/view/finance/closure_screen.dart` | menu |
| 62 | Relatório do mês e exportar PDF | `lib/view/finance/report_screen.dart` | menu |
| 63 | Meu plano | `lib/view/finance/my_advice_screen.dart` | menu |
| 64 | Relatórios | `lib/view/wallet/statistics_screen.dart` | menu |
| 65 | Metas: orçamento por categoria | `lib/view/goals/goals_screen.dart` | menu |
| 66 | Metas: poupança | `lib/view/goals/goals_screen.dart` | Metas › Poupança |
| 67 | Perfil | `lib/view/profile/profile_screen.dart` | menu |
| 68 | Editar preferências | `lib/view/profile/edit_profile_screen.dart` | Perfil |
| 69 | Avisos | `lib/view/profile/notification_prefs_screen.dart` | Perfil |
| 70 | Privacidade e dados | `lib/view/profile/privacy_screen.dart` | Perfil |
| 71 | Ajuda e suporte | `lib/view/profile/support_screen.dart` | Perfil |
| 72 | Dividir conta: grupos | `lib/view/splits/splits_screen.dart` | + › Dividir conta |
| 73 | Dividir conta: grupo | `lib/view/splits/group_detail_screen.dart` | Grupos › grupo |
| 74 | Dividir conta: nova despesa | `lib/view/splits/add_split_screen.dart` | Grupo › Nova despesa |
| 75 | Profissional: meus clientes | `lib/view/professional/professional_home.dart` | raiz do profissional |
| 76 | Profissional: cliente | `lib/view/professional/client_detail_screen.dart` | Meus clientes › cliente |
| 77 | Profissional: relatório do cliente | `lib/view/finance/report_screen.dart` | Cliente › Relatório do mês |
| 78 | Profissional: plano de ações | `lib/view/professional/advice_screen.dart` | Cliente › Plano de ações |
| 79 | Nova categoria, ícone e cor | `lib/view/shared` | Nova despesa › Categoria › + |
<!-- fim -->

## 3. Linha de base

Tempos em milissegundos. "Requisições" é o maior número que um único toque
naquela tela disparou.

<!-- tabela: tabela -->
| Nº | Tela ou fluxo | Abrir a frio (ms) | Abrir a quente (ms) | Trocar de mês (ms) | Pior ação: 1ª reação (ms) | Pior ação: pronto (ms) | Requisições no pior passo | Rolagem (fps) | Quadros > 100 ms |
| --: | --- | --: | --: | --: | --: | --: | --: | --: | --: |
| 1 | Abrir o app com sessão (vinheta e sincronização inicial) | 6001 | 6197 |  |  |  | 37 |  | 6 |
| 2 | Primeira abertura: vinheta e boas-vindas | 2053 |  |  |  |  | 0 |  | 0 |
| 3 | Entrar | 56 |  |  | 23 | 4763 (entrar) | 36 |  | 4 |
| 4 | Criar conta | 481 | 210 |  |  |  | 0 |  | 3 |
| 5 | Esqueci a senha | 204 | 220 |  | 20 | 379 (enviar link) | 1 |  | 3 |
| 6 | Primeiros passos (onboarding) | 2692 |  |  | 19 | 378 (avançar para as categorias) | 2 | 60 | 0 |
| 7 | Diagnóstico | 2677 |  |  | 37 | 2075 (concluir) | 36 |  | 0 |
| 8 | Política de privacidade | 226 | 232 |  |  |  | 0 | 60 | 3 |
| 9 | Menu lateral | 703 | 229 |  |  |  | 3 | 60 | 3 |
| 10 | Leque do botão + | 116 |  |  |  |  | 0 |  | 0 |
| 11 | Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) |  |  | 2558 | 115 | 2323 (5 toques rápidos para a frente) | 16 | 51 | 5 |
| 12 | Seletor de mês | 233 | 221 | 1670 |  |  | 8 |  | 4 |
| 13 | Folha de transações | 219 | 222 |  |  |  | 0 |  | 1 |
| 14 | Tendência da categoria | 568 | 560 |  |  |  | 1 |  | 2 |
| 15 | Tags da categoria | 187 | 203 |  |  |  | 0 |  | 2 |
| 16 | Editar categoria | 54 |  |  |  |  | 0 |  | 1 |
| 17 | Resumo mensal (rota /monthly) | 399 | 300 | 932 |  |  | 8 | 57 | 7 |
| 18 | Receitas | 969 | 887 | 866 |  |  | 17 |  | 4 |
| 19 | Despesas | 1019 | 977 | 825 | 86 | 242 (limpar o filtro) | 26 | 51 | 4 |
| 20 | Fluxo: efetivar no próprio mês |  |  |  | 500 | 1114 (efetivar) | 13 |  | 0 |
| 21 | Fluxo: voltar para pendente |  |  |  | 25 | 1019 (confirmar no diálogo) | 12 |  | 0 |
| 22 | Fluxo: efetivar vencida de outro mês (diálogo) |  |  |  | 23 | 1001 (contabilizar no vencimento) | 12 |  | 0 |
| 23 | Fluxo: efetivar conta fixa de outro mês (diálogo) |  |  |  | 24 | 1032 (contabilizar no mês atual) | 12 |  | 0 |
| 24 | Fluxo: desfazer a efetivação |  |  |  | 247 | 1161 (desfazer (mesmo mês)) | 12 |  | 1 |
| 25 | Detalhes do lançamento | 484 | 395 |  | 344 | 674 (efetivar pelo detalhe) | 2 | 60 | 0 |
| 26 | Menu do lançamento e alterar valor |  |  |  | 26 | 1008 (salvar o valor) | 12 |  | 0 |
| 27 | Fluxo: duplicar | 41 |  |  | 29 | 1036 (duplicar para hoje) | 12 |  | 0 |
| 28 | Fluxo: pagamento parcial | 48 |  |  | 26 | 1377 (confirmar) | 13 |  | 0 |
| 29 | Fluxo: transformar em reembolso | 36 |  |  | 34 | 1043 (confirmar no diálogo) | 12 |  | 0 |
| 30 | Fluxo: excluir lançamento | 27 |  |  | 23 | 1005 (confirmar) | 12 |  | 1 |
| 31 | Nova despesa | 264 | 242 |  | 34 | 1975 (salvar despesa) | 17 | 60 | 2 |
| 32 | Nova receita | 258 | 251 |  | 45 | 1907 (salvar receita) | 17 |  | 3 |
| 33 | Folhas do formulário (repetição, calculadora, categoria, conta, tags, data) |  |  |  | 124 | 124 (abrir data de vencimento) | 0 |  | 0 |
| 34 | Editar lançamento | 100 |  |  | 24 | 2057 (salvar) | 21 |  | 2 |
| 35 | Lançamento rápido e entrada por áudio | 264 | 212 |  | 30 | 341 (ditar) | 2 |  | 3 |
| 36 | Editar transação (tela antiga) | 242 | 232 |  |  |  | 0 |  | 4 |
| 37 | Todos os lançamentos | 131 | 96 |  | 78 | 78 (limpar a busca) | 0 | 57 | 1 |
| 38 | Detalhes da transação | 47 | 30 |  |  |  | 0 |  | 0 |
| 39 | Importar SMS | 986 | 959 |  |  |  | 3 | 60 | 3 |
| 40 | Folha antiga de lançamento (CommonBottomSheet) | 231 | 221 |  |  |  | 0 |  | 3 |
| 41 | Contas | 335 | 269 | 1569 | 54 | 54 (buscar) | 8 | 59 | 7 |
| 42 | Detalhes da conta | 86 | 59 | 1785 |  |  | 8 | 60 | 5 |
| 43 | Formulário da conta | 141 | 79 |  | 26 | 1691 (salvar) | 12 | 60 | 3 |
| 44 | Escolher imagem da conta | 67 | 57 |  |  |  | 0 | 59 | 0 |
| 45 | Detalhamento das contas |  |  |  | 59 | 59 (abrir detalhamento) | 0 |  | 0 |
| 46 | Evolução do saldo da conta |  |  |  | 34 | 34 (abrir gráfico) | 0 |  | 0 |
| 47 | Movimentações da conta |  |  |  | 95 | 95 (abrir movimentações) | 0 |  | 0 |
| 48 | Ações da conta e transferir |  |  |  | 46 | 46 (abrir transferir) | 0 |  | 0 |
| 49 | Diálogos da conta (ajustar saldo, arquivar, excluir, ordem) |  |  |  | 96 | 96 (salvar a ordem) | 6 |  | 0 |
| 50 | Transferência entre contas | 677 | 586 |  |  |  | 1 |  | 1 |
| 51 | Cartões e faturas | 325 | 260 |  | 50 | 50 (buscar) | 0 | 60 | 2 |
| 52 | Detalhes do cartão | 90 | 63 |  |  |  | 0 | 60 | 0 |
| 53 | Formulário do cartão | 85 | 109 |  | 48 | 1460 (salvar) | 6 |  | 1 |
| 54 | Fluxo: pagar fatura | 47 |  |  | 29 | 2258 (confirmar pagamento) | 15 |  | 2 |
| 55 | Detalhamento da fatura |  |  |  | 2 | 56 (abrir detalhamento) | 0 |  | 0 |
| 56 | Diálogos do cartão (ordem, arquivados, arquivar, excluir, dia, conta) |  |  |  | 102 | 102 (abrir dia de fechamento) | 7 |  | 0 |
| 57 | A confirmar | 293 | 253 |  | 23 | 6933 (confirmar no diálogo) | 25 | 58 | 2 |
| 58 | Contas fixas | 686 | 240 |  | 73 | 73 (abrir nova conta fixa) | 3 | 60 | 1 |
| 59 | Dívidas | 241 | 234 |  | 57 | 57 (abrir nova dívida) | 0 |  | 1 |
| 60 | Fluxo: importar planilha | 1503 | 212 |  | 51 | 1023 (enviar para conferir) | 5 | 59 | 1 |
| 61 | Fechamento do mês | 1228 | 229 | 965 |  |  | 3 |  | 1 |
| 62 | Relatório do mês e exportar PDF | 612 | 210 | 393 | 20 | 811 (exportar PDF) | 2 | 60 | 1 |
| 63 | Meu plano | 891 | 226 |  | 639 | 935 (abrir "Topo") | 4 | 60 | 1 |
| 64 | Relatórios | 579 | 290 | 66 |  |  | 0 | 58 | 2 |
| 65 | Metas: orçamento por categoria | 352 | 338 |  | 63 | 63 (abrir definir limite) | 0 |  | 1 |
| 66 | Metas: poupança | 424 |  |  | 33 | 394 (abrir guardar dinheiro) | 1 |  | 1 |
| 67 | Perfil | 703 | 228 |  |  |  | 2 |  | 1 |
| 68 | Editar preferências | 437 | 359 |  | 19 | 348 (salvar) | 1 | 60 | 0 |
| 69 | Avisos | 388 | 355 |  | 27 | 326 (ligar ou desligar um aviso) | 2 |  | 0 |
| 70 | Privacidade e dados | 640 | 644 |  | 28 | 1783 (exportar meus dados) | 2 |  | 0 |
| 71 | Ajuda e suporte | 55 | 48 |  | 26 | 345 (enviar) | 1 |  | 0 |
| 72 | Dividir conta: grupos | 228 | 201 |  | 54 | 54 (abrir novo grupo) | 0 |  | 1 |
| 73 | Dividir conta: grupo | 502 | 393 |  |  |  | 2 | 59 | 0 |
| 74 | Dividir conta: nova despesa | 64 | 54 |  | 20 | 2559 (salvar) | 7 |  | 1 |
| 75 | Profissional: meus clientes | 2997 |  |  |  |  | 2 | 60 | 0 |
| 76 | Profissional: cliente | 1225 | 1147 |  |  |  | 4 | 60 | 0 |
| 77 | Profissional: relatório do cliente | 419 | 358 | 25 |  |  | 2 |  | 0 |
| 78 | Profissional: plano de ações | 670 | 631 |  | 43 | 43 (abrir recomendar) | 2 |  | 0 |
| 79 | Nova categoria, ícone e cor | 44 | 35 |  |  |  | 0 |  | 0 |
<!-- fim -->

### Em rede ruim

<!-- tabela: rede -->
| Tela ou fluxo | Passo | 1ª reação (ms) | Pronto (ms) | Requisições |
| --- | --- | --: | --: | --: |
| 1. Abrir o app com sessão (vinheta e sincronização inicial) | abrir (3G) | 78 | 10056 | 37 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | mês anterior (3G) | 125 | 3567 | 8 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao mês (3G) | 115 | 3548 | 8 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao Início (sem rede) | 194 | 316 | 6 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao Início (a rede voltou) | 183 | 1165 | 8 |
| 19. Despesas | abrir (3G) | 238 | 1898 | 4 |
| 19. Despesas | abrir, última vez com rede | 346 | 1148 | 4 |
| 19. Despesas | mês anterior (sem rede) | 173 | 503 | 7 |
| 19. Despesas | voltar ao mês (sem rede) | 88 | 88 | 7 |
| 19. Despesas | abrir (a rede voltou) | 226 | 983 | 3 |
| 20. Fluxo: efetivar no próprio mês | efetivar (3G) | 807 | 2300 | 12 |
| 20. Fluxo: efetivar no próprio mês | efetivar (sem rede) | 53 | 53 | 1 |
| 20. Fluxo: efetivar no próprio mês | efetivar (a rede voltou) | 409 | 1056 | 12 |
| 24. Fluxo: desfazer a efetivação | desfazer (3G) | 255 | 2435 | 12 |
| 41. Contas | abrir (sem rede) | 291 | 291 | 0 |
<!-- fim -->

### Ranking por impacto

Impacto = tempo até ficar pronto × vezes por mês. As vezes por mês são
**estimativa** minha, porque o app não coleta uso; servem para ordenar, não para
prometer minutos. P0: mais de 1 s, ou engasgo visível na rolagem. P1: de 300 ms a
1 s. P2: abaixo disso.

<!-- tabela: ranking -->
| # | Tela ou fluxo | Passo | 1ª reação | Pronto em | Requisições (em série) | kB | Vezes/mês | Espera/mês | Classe |
| --: | --- | --- | --: | --: | --: | --: | --: | --: | :-: |
| 1 | 1. Abrir o app com sessão (vinheta e sincronização inicial) | abrir de novo | 3 ms | 6197 ms | 37 (14) | 3761 | 40 | 248 s | P0 |
| 2 | 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | mês anterior | 442 ms | 2558 ms | 8 (4) | 987 | 60 | 153 s | P0 |
| 3 | 31. Nova despesa | salvar despesa | 34 ms | 1975 ms | 17 (7) | 1930 | 60 | 119 s | P0 |
| 4 | 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar de outra tela | 213 ms | 709 ms | 8 (4) | 964 | 150 | 106 s | P1 |
| 5 | 75. Profissional: meus clientes | abrir | 37 ms | 2997 ms | 2 (2) | 5 | 30 | 90 s | P0 |
| 6 | 57. A confirmar | confirmar no diálogo | 23 ms | 6933 ms | 25 (23) | 4 | 12 | 83 s | P0 |
| 7 | 19. Despesas | abrir a frio | 236 ms | 1019 ms | 3 (3) | 62 | 45 | 46 s | P0 |
| 8 | 20. Fluxo: efetivar no próprio mês | efetivar | 500 ms | 1114 ms | 12 (8) | 1027 | 40 | 45 s | P0 |
| 9 | 76. Profissional: cliente | abrir a frio | 43 ms | 1225 ms | 4 (4) | 5 | 30 | 37 s | P0 |
| 10 | 9. Menu lateral | abrir a frio | 259 ms | 703 ms | 3 (1) | 24 | 40 | 28 s | P1 |
<!-- fim -->

## 4. Causas raiz

Agrupadas pelo que as provoca, não por tela.

### 4.1. Requisições em série até um servidor longe

O projeto está em `us-west-2` (Oregon). Cada ida e volta custa ~0,29 s do
aparelho, e o app fazia de 3 a 15 delas uma atrás da outra: abrir Despesas eram
3 em série, abrir o app eram 15, e "Confirmar todas" as pendências, 23.

O banco não é o culpado. Com 1.735 lançamentos e a RLS ligada, as consultas do
app levam de 2 a 10 ms (`EXPLAIN ANALYZE`): o resto é distância multiplicada por
chamadas em fila.

### 4.2. Nada fica guardado

Voltar para o Início, trocar de mês e voltar, reabrir uma tela: tudo baixava de
novo o que já tinha chegado. Uma volta ao Início eram 8 requisições e quase 1 MB,
sempre. A abertura do app baixava 3,8 MB, porque o razão inteiro vinha duas vezes
e com todas as colunas.

### 4.3. A tela espera a rede para mudar

Efetivar, salvar, excluir, pagar: a tela só mudava depois de o servidor gravar
**e** de o mês, as contas e os cartões serem relidos. Um toque em "efetivar" eram
12 requisições, 8 em fila. Cada lista de lançamentos já fechada continuava
escutando o mês, e trocar de mês chegou a 26 requisições.

### 4.4. A tela inicial se reconstrói inteira em toda navegação

Abrir qualquer tela, folha ou diálogo custava um quadro de 170 a 300 ms. A tela
inicial pergunta ao Flutter em que rota está (`ModalRoute.of`) para saber quando
voltaram a ela, e essa pergunta também a inscreve em "outra rota passou por
cima": os cinco cards, o gráfico e o cabeçalho eram refeitos, por baixo, a cada
abertura e a cada volta.

### 4.5. Contas refeitas dentro do `build`

Totais, agrupamentos por dia e por categoria, faturas e limites recalculados a
cada reconstrução, com as datas lidas de texto de novo em cada volta. Pesa em
Relatórios, Metas, Contas e Cartões.

## 5. Plano de ondas

As causas transversais vêm antes, porque cada uma conserta várias telas.

| Onda | O que ataca | Itens que mudam |
| --- | --- | --- |
| 1. Ações sem espera | 4.3 | 20 a 34, 48, 54, 55, 57, 58 |
| 2. Dados e rede | 4.1 e 4.2 | 1, 3, 7, 11, 12, 14, 17 a 19, 41, 42, 50, 51, 57 a 63, 66 a 73, 75 a 78 |
| 3. Renderização | 4.4 e 4.5 | toda abertura e toda volta; 11, 37, 51, 64, 65 |
| 4. O que sobrar | P0 e P1 fora da meta, na ordem do ranking | conforme a medição |
| 5. Validação | o mesmo roteiro, os testes e a conferência dos totais | todos |
