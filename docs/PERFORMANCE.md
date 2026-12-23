# Desempenho e resposta visual

Medido num Samsung SM-A115M (Galaxy A11: 3 GB de RAM, Android 12, 720×1560 a
60 Hz), com o app compilado em PROFILE. O aparelho é de entrada de propósito: o
que fica bom nele fica bom em qualquer outro.

**Em resumo**

| | Antes | Depois |
| --- | --: | --: |
| Efetivar um lançamento | 1,1 s | 0,07 s |
| Salvar uma despesa | 2,0 s | 0,06 s |
| Confirmar todas as pendências | 6,9 s | 0,06 s |
| Voltar para o Início | 0,7 s | 0,03 s |
| Abrir o app de novo | 6,2 s | 3,3 s |

De 320 passos medidos, 291 reagem em até 100 ms (eram 195 de 322). Nem tudo
chegou à meta: o que falta está na seção 8.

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
# 3. o roteiro direto no aparelho (deixe aberto, ou saia com "d")
flutter run --profile -t integration_test/roteiro_test.dart \
  --android-project-arg=perf=true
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

Dados brutos: [`docs/perf/baseline.csv`](perf/baseline.csv) e
[`docs/perf/after.csv`](perf/after.csv).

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

## 3. Antes e depois

Tempos em milissegundos, `antes → depois`. A linha de base foi medida antes de
qualquer mudança e o depois, com tudo pronto, no mesmo aparelho, com a mesma
massa e a mesma rede. "Requisições" é o maior número que um único toque
naquela tela disparou.

<!-- tabela: tabela -->
| Nº | Tela ou fluxo | Abrir a frio (ms) | Abrir a quente (ms) | Trocar de mês (ms) | Pior ação: 1ª reação (ms) | Pior ação: pronto (ms) | Requisições no pior passo | Rolagem (fps) | Quadros > 100 ms |
| --: | --- | --: | --: | --: | --: | --: | --: | --: | --: |
| 1 | Abrir o app com sessão (vinheta e sincronização inicial) | 6001 → 3726 | 6197 → 3250 |  |  |  | 37 → 22 |  | 6 → 6 |
| 2 | Primeira abertura: vinheta e boas-vindas | 2053 → 2053 |  |  |  |  | 0 → 0 |  | 0 → 0 |
| 3 | Entrar | 56 → 87 |  |  | 23 → 23 | 4763 → 2681 (entrar) | 36 → 20 |  | 4 → 2 |
| 4 | Criar conta | 481 → 58 | 210 → 34 |  |  |  | 0 → 0 |  | 3 → 0 |
| 5 | Esqueci a senha | 204 → 39 | 220 → 28 |  | 20 → 26 | 379 → 386 (enviar link) | 1 → 1 |  | 3 → 0 |
| 6 | Primeiros passos (onboarding) | 2692 → 2083 |  |  | 19 → 23 | 378 → 361 (avançar para as categorias) | 2 → 4 | 60 → 60 | 0 → 0 |
| 7 | Diagnóstico | 2677 → 2073 |  |  | 37 → 20 | 2075 → 1257 (concluir) | 36 → 26 |  | 0 → 0 |
| 8 | Política de privacidade | 226 → 50 | 232 → 39 |  |  |  | 0 → 0 | 60 → 60 | 3 → 0 |
| 9 | Menu lateral | 703 → 450 | 229 → 66 |  |  |  | 3 → 3 | 60 → 59 | 3 → 0 |
| 10 | Leque do botão + | 116 → 31 |  |  |  |  | 0 → 0 |  | 0 → 0 |
| 11 | Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) |  |  | 2558 → 1265 | 115 → 22 | 2323 → 961 (5 toques rápidos para a frente) | 16 → 6 | 51 → 54 | 5 → 0 |
| 12 | Seletor de mês | 233 → 57 | 221 → 48 | 1670 → 827 |  |  | 8 → 5 |  | 4 → 0 |
| 13 | Folha de transações | 219 → 53 | 222 → 42 |  |  |  | 0 → 0 |  | 1 → 0 |
| 14 | Tendência da categoria | 568 → 388 | 560 → 58 |  |  |  | 1 → 1 |  | 2 → 0 |
| 15 | Tags da categoria | 187 → 25 | 203 → 22 |  |  |  | 0 → 0 |  | 2 → 0 |
| 16 | Editar categoria | 54 → 47 |  |  |  |  | 0 → 0 |  | 1 → 0 |
| 17 | Resumo mensal (rota /monthly) | 399 → 88 | 300 → 80 | 932 → 563 |  |  | 8 → 5 | 57 → 57 | 7 → 1 |
| 18 | Receitas | 969 → 1248 | 887 → 343 | 866 → 763 |  |  | 17 → 5 |  | 4 → 0 |
| 19 | Despesas | 1019 → 733 | 977 → 340 | 825 → 586 | 86 → 133 | 242 → 257 (limpar o filtro) | 26 → 6 | 51 → 51 | 4 → 2 |
| 20 | Fluxo: efetivar no próprio mês |  |  |  | 500 → 72 | 1114 → 72 (efetivar) | 13 → 1 |  | 0 → 0 |
| 21 | Fluxo: voltar para pendente |  |  |  | 25 → 216 | 1019 → 235 (confirmar no diálogo) | 12 → 1 |  | 0 → 0 |
| 22 | Fluxo: efetivar vencida de outro mês (diálogo) |  |  |  | 23 → 61 | 1001 → 288 (contabilizar no vencimento) | 12 → 1 |  | 0 → 0 |
| 23 | Fluxo: efetivar conta fixa de outro mês (diálogo) |  |  |  | 24 → 121 | 1032 → 121 (contabilizar no mês atual) | 12 → 1 |  | 0 → 0 |
| 24 | Fluxo: desfazer a efetivação |  |  |  | 247 → 213 | 1161 → 288 (desfazer (mesmo mês)) | 12 → 1 |  | 1 → 0 |
| 25 | Detalhes do lançamento | 484 → 68 | 395 → 80 |  | 344 → 56 | 674 → 327 (efetivar pelo detalhe) | 2 → 1 | 60 → 60 | 0 → 0 |
| 26 | Menu do lançamento e alterar valor |  |  |  | 26 → 81 | 1008 → 282 (salvar o valor) | 12 → 1 |  | 0 → 1 |
| 27 | Fluxo: duplicar | 41 → 34 |  |  | 29 → 96 | 1036 → 291 (duplicar para hoje) | 12 → 1 |  | 0 → 0 |
| 28 | Fluxo: pagamento parcial | 48 → 48 |  |  | 26 → 100 | 1377 → 100 (confirmar) | 13 → 2 |  | 0 → 0 |
| 29 | Fluxo: transformar em reembolso | 36 → 286 |  |  | 34 → 69 | 1043 → 286 (confirmar no diálogo) | 12 → 1 |  | 0 → 0 |
| 30 | Fluxo: excluir lançamento | 27 → 62 |  |  | 23 → 71 | 1005 → 439 (confirmar) | 12 → 1 |  | 1 → 0 |
| 31 | Nova despesa | 264 → 85 | 242 → 72 |  | 34 → 64 | 1975 → 64 (salvar despesa) | 17 → 8 | 60 → 60 | 2 → 0 |
| 32 | Nova receita | 258 → 79 | 251 → 67 |  | 45 → 54 | 1907 → 791 (salvar receita) | 17 → 1 |  | 3 → 0 |
| 33 | Folhas do formulário (repetição, calculadora, categoria, conta, tags, data) |  |  |  | 124 → 104 | 124 → 104 (abrir data de vencimento) | 0 → 0 |  | 0 → 0 |
| 34 | Editar lançamento | 100 → 76 |  |  | 24 → 70 | 2057 → 358 (salvar) | 21 → 1 |  | 2 → 0 |
| 35 | Lançamento rápido e entrada por áudio | 264 → 74 | 212 → 43 |  | 30 → 30 | 341 → 355 (ditar) | 2 → 2 |  | 3 → 0 |
| 36 | Editar transação (tela antiga) | 242 → 72 | 232 → 59 |  |  |  | 0 → 1 |  | 4 → 1 |
| 37 | Todos os lançamentos | 131 → 149 | 96 → 127 |  | 78 → 103 | 78 → 103 (limpar a busca) | 0 → 0 | 57 → 57 | 1 → 1 |
| 38 | Detalhes da transação | 47 → 37 | 30 → 30 |  |  |  | 0 → 0 |  | 0 → 0 |
| 39 | Importar SMS | 986 → 25 | 959 → 22 |  |  |  | 3 → 2 | 60 → — | 3 → 0 |
| 40 | Folha antiga de lançamento (CommonBottomSheet) | 231 → 59 | 221 → 47 |  |  |  | 0 → 0 |  | 3 → 0 |
| 41 | Contas | 335 → 111 | 269 → 103 | 1569 → 451 | 54 → 48 | 54 → 48 (buscar) | 8 → 4 | 59 → 60 | 7 → 0 |
| 42 | Detalhes da conta | 86 → 81 | 59 → 61 | 1785 → 533 |  |  | 8 → 5 | 60 → 60 | 5 → 0 |
| 43 | Formulário da conta | 141 → 98 | 79 → 103 |  | 26 → 21 | 1691 → 682 (salvar) | 12 → 13 | 60 → 60 | 3 → 0 |
| 44 | Escolher imagem da conta | 67 → 63 | 57 → 50 |  |  |  | 0 → 0 | 59 → 60 | 0 → 0 |
| 45 | Detalhamento das contas |  |  |  | 59 → 59 | 59 → 59 (abrir detalhamento) | 0 → 0 |  | 0 → 0 |
| 46 | Evolução do saldo da conta |  |  |  | 34 → 32 | 34 → 32 (abrir gráfico) | 0 → 0 |  | 0 → 0 |
| 47 | Movimentações da conta |  |  |  | 95 → 85 | 95 → 85 (abrir movimentações) | 0 → 0 |  | 0 → 0 |
| 48 | Ações da conta e transferir |  |  |  | 46 → 42 | 46 → 42 (abrir transferir) | 0 → 0 |  | 0 → 0 |
| 49 | Diálogos da conta (ajustar saldo, arquivar, excluir, ordem) |  |  |  | 96 → 69 | 96 → 69 (salvar a ordem) | 6 → 12 |  | 0 → 0 |
| 50 | Transferência entre contas | 677 → 500 | 586 → 166 |  |  |  | 1 → 1 |  | 1 → 0 |
| 51 | Cartões e faturas | 325 → 115 | 260 → 76 |  | 50 → 56 | 50 → 56 (buscar) | 0 → 0 | 60 → 60 | 2 → 0 |
| 52 | Detalhes do cartão | 90 → 79 | 63 → 66 |  |  |  | 0 → 0 | 60 → 60 | 0 → 0 |
| 53 | Formulário do cartão | 85 → 115 | 109 → 72 |  | 48 → 46 | 1460 → 761 (salvar) | 6 → 10 |  | 1 → 1 |
| 54 | Fluxo: pagar fatura | 47 → 39 |  |  | 29 → 136 | 2258 → 136 (confirmar pagamento) | 15 → 1 |  | 2 → 1 |
| 55 | Detalhamento da fatura |  |  |  | 2 → 50 | 56 → 50 (abrir detalhamento) | 0 → 0 |  | 0 → 0 |
| 56 | Diálogos do cartão (ordem, arquivados, arquivar, excluir, dia, conta) |  |  |  | 102 → 104 | 102 → 104 (abrir dia de fechamento) | 7 → 7 |  | 0 → 0 |
| 57 | A confirmar | 293 → 124 | 253 → 83 |  | 23 → 56 | 6933 → 56 (confirmar no diálogo) | 25 → 1 | 58 → 58 | 2 → 1 |
| 58 | Contas fixas | 686 → 513 | 240 → 63 |  | 73 → 63 | 73 → 63 (abrir nova conta fixa) | 3 → 3 | 60 → 60 | 1 → 0 |
| 59 | Dívidas | 241 → 86 | 234 → 46 |  | 57 → 54 | 57 → 54 (abrir nova dívida) | 0 → 0 |  | 1 → 0 |
| 60 | Fluxo: importar planilha | 1503 → 399 | 212 → 45 |  | 51 → 52 | 1023 → 744 (enviar para conferir) | 5 → 5 | 59 → 59 | 1 → 0 |
| 61 | Fechamento do mês | 1228 → 512 | 229 → 54 | 965 → 387 |  |  | 3 → 3 |  | 1 → 0 |
| 62 | Relatório do mês e exportar PDF | 612 → 474 | 210 → 44 | 393 → 447 | 20 → 22 | 811 → 510 (exportar PDF) | 2 → 2 | 60 → 59 | 1 → 0 |
| 63 | Meu plano | 891 → 708 | 226 → 55 |  | 639 → 34 | 935 → 334 (abrir "Topo") | 4 → 2 | 60 → 60 | 1 → 3 |
| 64 | Relatórios | 579 → 117 | 290 → 92 | 66 → 62 |  |  | 0 → 0 | 58 → 57 | 2 → 0 |
| 65 | Metas: orçamento por categoria | 352 → 113 | 338 → 105 |  | 63 → 64 | 63 → 64 (abrir definir limite) | 0 → 0 |  | 1 → 0 |
| 66 | Metas: poupança | 424 → 362 |  |  | 33 → 34 | 394 → 98 (abrir guardar dinheiro) | 1 → 1 |  | 1 → 0 |
| 67 | Perfil | 703 → 69 | 228 → 49 |  |  |  | 2 → 2 |  | 1 → 0 |
| 68 | Editar preferências | 437 → 441 | 359 → 98 |  | 19 → 27 | 348 → 27 (salvar) | 1 → 1 | 60 → 60 | 0 → 0 |
| 69 | Avisos | 388 → 408 | 355 → 84 |  | 27 → 41 | 326 → 308 (ligar ou desligar um aviso) | 2 → 2 |  | 0 → 0 |
| 70 | Privacidade e dados | 640 → 411 | 644 → 84 |  | 28 → 29 | 1783 → 1573 (exportar meus dados) | 2 → 2 |  | 0 → 0 |
| 71 | Ajuda e suporte | 55 → 62 | 48 → 48 |  | 26 → 28 | 345 → 315 (enviar) | 1 → 1 |  | 0 → 0 |
| 72 | Dividir conta: grupos | 228 → 54 | 201 → 33 |  | 54 → 49 | 54 → 49 (abrir novo grupo) | 0 → 0 |  | 1 → 0 |
| 73 | Dividir conta: grupo | 502 → 510 | 393 → 86 |  |  |  | 2 → 2 | 59 → 59 | 0 → 0 |
| 74 | Dividir conta: nova despesa | 64 → 72 | 54 → 52 |  | 20 → 21 | 2559 → 719 (salvar) | 7 → 19 |  | 1 → 0 |
| 75 | Profissional: meus clientes | 2997 → 2719 |  |  |  |  | 2 → 3 | 60 → 60 | 0 → 0 |
| 76 | Profissional: cliente | 1225 → 860 | 1147 → 92 |  |  |  | 4 → 4 | 60 → 60 | 0 → 1 |
| 77 | Profissional: relatório do cliente | 419 → 453 | 358 → 68 | 25 → 378 |  |  | 2 → 2 |  | 0 → 0 |
| 78 | Profissional: plano de ações | 670 → 442 | 631 → 83 |  | 43 → 43 | 43 → 43 (abrir recomendar) | 2 → 2 |  | 0 → 0 |
| 79 | Nova categoria, ícone e cor | 44 → 46 | 35 → 39 |  |  |  | 0 → 0 |  | 0 → 0 |
<!-- fim -->

### Em rede ruim

<!-- tabela: rede -->
| Tela ou fluxo | Passo | 1ª reação (ms) | Pronto (ms) | Requisições |
| --- | --- | --: | --: | --: |
| 1. Abrir o app com sessão (vinheta e sincronização inicial) | abrir (3G) | 78 → 68 | 10056 → 4810 | 37 → 22 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | mês anterior (3G) | 125 → 34 | 3567 → 1008 | 8 → 0 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao mês (3G) | 115 → 20 | 3548 → 1324 | 8 → 0 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao Início (sem rede) | 194 → 113 | 316 → 113 | 6 → 8 |
| 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao Início (a rede voltou) | 183 → 142 | 1165 → 142 | 8 → 8 |
| 19. Despesas | abrir (3G) | 238 → 65 | 1898 → 407 | 4 → 0 |
| 19. Despesas | abrir, última vez com rede | 346 → 61 | 1148 → 598 | 4 → 0 |
| 19. Despesas | mês anterior (sem rede) | 173 → 27 | 503 → 375 | 7 → 5 |
| 19. Despesas | voltar ao mês (sem rede) | 88 → 23 | 88 → 381 | 7 → 5 |
| 19. Despesas | abrir (a rede voltou) | 226 → 57 | 983 → 366 | 3 → 1 |
| 20. Fluxo: efetivar no próprio mês | efetivar (3G) | 807 → 71 | 2300 → 71 | 12 → 1 |
| 20. Fluxo: efetivar no próprio mês | efetivar (sem rede) | 53 → 103 | 53 → 103 | 1 → 3 |
| 20. Fluxo: efetivar no próprio mês | efetivar (a rede voltou) | 409 → 66 | 1056 → 263 | 12 → 1 |
| 24. Fluxo: desfazer a efetivação | desfazer (3G) | 255 → 212 | 2435 → 271 | 12 → 1 |
| 41. Contas | abrir (sem rede) | 291 → 119 | 291 → 119 | 0 → 0 |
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

## 6. O que mudou

### 6.1. Ações sem espera (causa 4.3)

A tela muda no quadro do toque; a gravação corre por trás, em fila.

- **Uma mudança é um dado.** `Mudanca` diz como cada lançamento era e como fica.
  Início, Contas, Cartões e listas aplicam essa diferença sobre o que já têm em
  memória, com funções puras (`model/wallet/mudanca.dart`). "Desfazer" e o
  retorno de uma falha são a mesma diferença ao contrário.
- **A fila** (`services/fila_de_operacoes.dart`) grava uma ação por vez em cada
  lançamento, ignora o toque repetido e tenta de novo sem duplicar: o id nasce no
  aparelho.
- **Efetivar e voltar para pendente** não perguntam nada. "Contabilizar no mês da
  efetivação?" só abre quando o vencimento é de outro mês, e abre sem rede.
  - vence no mês corrente: efetiva hoje, mesmo com outro mês na tela;
  - vence no mês que está na tela: efetiva com a data do vencimento;
  - qualquer outro caso: abre o diálogo.
- **Falhou:** a tela volta ao que era e o aviso "Tentar novamente" fica até a
  pessoa decidir. Recusa por regra (mês fechado, fatura paga) aparece com as
  palavras do próprio banco, sem oferecer repetição.

### 6.2. Dados e rede (causas 4.1 e 4.2)

- **Cache em memória e disco** (`services/cache_de_leitura.dart`), por usuário. A
  tela mostra o que está guardado e confere por trás. O que o faz vencer é a
  escrita nas tabelas de onde a leitura veio, não um prazo.
- **Uma leitura só vale para o mês que a pediu.** Resposta atrasada de um mês que
  já saiu da tela é ignorada.
- **Leituras independentes saem juntas**, e a tela lê apenas as colunas que usa.
- **O mês anterior e o seguinte são lidos por trás**, depois que o atual aparece.
  No CSV essas leituras vêm à parte, na coluna `observacao`.
- **Saldos por conta** partem do saldo de hoje e descontam o que veio depois, em
  vez de baixar o histórico inteiro. O resultado é igual ao da soma completa.
- **Mais de mil lançamentos:** o PostgREST corta a resposta em mil linhas sem
  avisar. As duas leituras que passavam disso agora são paginadas.
- **A leitura não espera a renovação do acesso** quando já há o que mostrar. Esse
  ganho não aparece na tabela: o servidor de mentira nunca deixa o acesso vencer.

O cache fica na pasta privada do app, fora do backup do Android, e é apagado ao
sair da conta e ao excluí-la.

### 6.3. Renderização (causas 4.4 e 4.5)

- A pergunta "voltaram para mim?" saiu da tela inicial para um widget vazio: abrir
  uma tela, folha ou diálogo não a refaz mais.
- O leque do "+" escurece com uma cor, sem desfocar a tela inteira.
- Formatadores de moeda e data são montados uma vez, não por linha da lista.
- Limite de cartão guardado até uma compra, fatura ou cartão mudar.
- Datas lidas uma vez, na carga, em vez de a cada filtro e total.
- Cada gráfico tem a própria camada: rolar ou animar o vizinho não o repinta.
- Os avisos do Android são agendados alguns segundos depois da abertura.

### 6.4. O que a medição ainda mostrava (onda 4)

Com as três primeiras fases no aparelho, quatro coisas continuavam fora da meta.

- **A ação mudava a tela em 210 a 270 ms.** Não era mais a rede: no quadro do
  toque, o app inteiro refazia as contas. Agora a tela da frente muda primeiro, e
  as de trás vêm nos quadros seguintes, uma por quadro
  (`services/mudancas.dart`, `view/shared/na_frente.dart`).
- **A seta do mês respondia em 110 a 570 ms.** O nome do mês muda no quadro do
  toque e os números vêm no seguinte. Vários toques antes de o quadro sair são uma
  troca só, a do último.
- **A troca de mês travava um quadro por 110 a 200 ms.** Os cards do Início se
  refazem um por quadro, de cima para baixo (`view/shared/obx_na_vez.dart`,
  `services/um_por_quadro.dart`). O mês já calculado fica guardado enquanto nada
  muda nele.
- **O primeiro toque depois da abertura esperava mais de 2 s.** Duas causas.
  - Os avisos do Android: cada agendamento para o app por 130 a 200 ms no A11, o
    primeiro por 0,9 s, e a abertura faz mais de vinte. Agora vão um por vez,
    quando a pessoa fica 10 s sem tocar na tela ou sai do app, e o que já está
    agendado igual não se repete (`services/folga.dart`,
    `services/notification_service.dart`).
  - O disco: a leitura do cache entrava na fila das gravações, e na abertura
    chegam dezenas delas. Quem lê agora passa na frente.

### 6.5. Antes e depois de cada correção

<!-- tabela: correcoes -->
| Mudança | Causa | Tela ou fluxo | Passo | Pronto (ms) | Requisições |
| --- | :-: | --- | --- | --: | --: |
| A tela muda no toque; a gravação corre por trás, em fila | 4.3 | 20. Fluxo: efetivar no próprio mês | efetivar | 1114 → 72 | 12 → 1 |
|  |  | 31. Nova despesa | salvar despesa | 1975 → 64 | 17 → 8 |
|  |  | 32. Nova receita | salvar receita | 1907 → 791 | 17 → 1 |
|  |  | 34. Editar lançamento | salvar | 2057 → 358 | 21 → 1 |
|  |  | 54. Fluxo: pagar fatura | confirmar pagamento | 2258 → 136 | 15 → 1 |
|  |  | 28. Fluxo: pagamento parcial | confirmar | 1377 → 100 | 13 → 2 |
|  |  | 26. Menu do lançamento e alterar valor | salvar o valor | 1008 → 282 | 12 → 1 |
| Sem a pergunta antes de voltar para pendente ou confirmar todas | 4.3 | 21. Fluxo: voltar para pendente | confirmar no diálogo | 1019 → 235 | 12 → 1 |
|  |  | 57. A confirmar | confirmar no diálogo | 6933 → 56 | 25 → 1 |
| Leitura guardada em memória e disco, conferida por trás | 4.2 | 19. Despesas | abrir a quente | 977 → 340 | 3 → 0 |
|  |  | 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | voltar ao mês | 1752 → 921 | 8 → 0 |
| Leituras independentes saem juntas, com menos colunas | 4.1 | 1. Abrir o app com sessão (vinheta e sincronização inicial) | abrir de novo | 6197 → 3250 | 37 → 22 |
|  |  | 3. Entrar | entrar | 4763 → 2681 | 36 → 20 |
|  |  | 19. Despesas | abrir a frio | 1019 → 733 | 3 → 3 |
| O mês ao lado e as telas mais usadas são lidos antes do toque | 4.1 | 11. Início (Visão geral, contas, cartões, economia, últimas despesas, categorias) | mês anterior | 2558 → 1265 | 8 → 0 |
|  |  | 18. Receitas | mês anterior | 866 → 763 | 17 → 5 |
|  |  | 58. Contas fixas | abrir a frio | 686 → 513 | 3 → 3 |
|  |  | 63. Meu plano | abrir a quente | 226 → 55 | 2 → 0 |
| A tela inicial não se refaz quando outra passa por cima | 4.4 | 4. Criar conta | voltar | 726 → 29 | 8 → 0 |
|  |  | 12. Seletor de mês | abrir a frio | 233 → 57 | 0 → 0 |
|  |  | 9. Menu lateral | abrir a quente | 229 → 66 | 0 → 0 |
|  |  | 17. Resumo mensal (rota /monthly) | abrir a quente | 300 → 80 | 0 → 0 |
| Contas do mês, limites e formatadores calculados uma vez | 4.5 | 41. Contas | mês anterior | 1569 → 451 | 8 → 4 |
|  |  | 51. Cartões e faturas | abrir a frio | 325 → 115 | 0 → 0 |
|  |  | 64. Relatórios | abrir a frio | 579 → 117 | 0 → 0 |
<!-- fim -->

## 7. Banco: índices e regras de acesso

Dois arquivos, para revisão. **Nenhum foi aplicado em produção.** O app desta
branch funciona com e sem eles.

- [`perf/0040_indices.sql`](perf/0040_indices.sql): 14 índices para os filtros que
  o app usa de fato: categoria, cartão, conta fixa, dívida e parcelamento.
- [`perf/0041_regras_de_acesso.sql`](perf/0041_regras_de_acesso.sql): as mesmas
  regras, avaliadas uma vez por consulta e não uma vez por linha. `auth.uid()`
  passa a `(select auth.uid())`, e "é meu cliente?" vira uma lista lida uma vez.

O segundo mexe em segurança. Por isso `tool/perf/acesso.sql` registra o que cada
tipo de pessoa vê, cria, altera e exclui em cada tabela: antes e depois deram
1.500 linhas idênticas.

Mediana em milissegundos e blocos lidos, no PostgreSQL local com a massa de teste
e a RLS ligada (`tool/perf/consultas.sql`):

| Consulta | Hoje | + 0040 | + 0041 |
| --- | ---: | ---: | ---: |
| Lançamentos de um mês | 0,41 · 48 | 0,39 · 48 | 0,30 · 48 |
| Todos os lançamentos (1.000 linhas) | 2,51 · 967 | 2,50 · 967 | 1,35 · 62 |
| Saldo do usuário | 3,78 · 190 | 3,87 · 190 | 2,28 · 64 |
| Saldo por conta | 3,64 · 190 | 3,89 · 190 | 2,06 · 64 |
| Faturas com totais | 3,67 · 683 | 5,77 · 683 | 2,19 · 46 |
| Tendência de uma categoria | 0,51 · 56 | 0,38 · 33 | 0,33 · 33 |
| A confirmar | 0,29 · 23 | 0,34 · 23 | 0,28 · 23 |
| Série de uma conta fixa | 0,81 · 60 | 0,52 · 4 | 0,45 · 4 |
| Movimentos do cartão | 2,13 · 59 | 1,89 · 44 | 0,70 · 44 |
| Resumo mensal | 10,77 · 59 | 7,05 · 59 | 1,75 · 62 |
| Relatório do mês | 42,93 · 1057 | 68,73 · 1057 | 17,99 · 420 |
| Painel do profissional | 234,79 · 5681 | 159,21 · 5681 | 16,18 · 263 |
| Lançamentos do cliente, pelo profissional | 30,13 · 929 | 26,37 · 929 | 0,81 · 63 |

Para o cliente comum a diferença é pequena perto dos 290 ms de cada ida ao
servidor. Quem ganha é o profissional. Onde a leitura de blocos não muda, a
variação do tempo entre as colunas é ruído.

## 8. Resultado

### Metas

Passos do roteiro que cumprem cada meta, em rede normal:

<!-- tabela: metas -->
| Meta | Antes | Depois |
| --- | --: | --: |
| Reação ao toque em até 100 ms | 195 de 322 | 291 de 320 |
| Tela aberta de novo em até 300 ms | 35 de 49 | 47 de 49 |
| Tela aberta a frio em até 1 s | 55 de 65 | 58 de 65 |
| Voltar a um mês já visto em até 300 ms | 2 de 10 | 7 de 10 |
| Rolagem a 50 fps ou mais | 26 de 26 | 25 de 25 |
| Passos sem quadro acima de 100 ms | 258 de 349 | 333 de 347 |
<!-- fim -->

### O que ainda passa da meta

| Tela ou fluxo | Medido | Motivo |
| --- | --: | --- |
| Abrir o app | 3,3 a 3,7 s | 2 s são a vinheta; o resto são as leituras do Início. Dois a três quadros longos (até 0,4 s) na primeira montagem |
| Entrar na conta | 2,7 s | O Início começa sem nada guardado |
| Mês anterior no Início, primeiro toque depois de abrir | 1,3 s (era 2,6) | O nome do mês muda em ~0,2 s; os cards se refazem um por quadro, com as animações |
| Voltar a um mês já visto, no Início | 0,9 s (era 1,8) | O mesmo |
| Abrir Receitas logo depois de abrir o app | 1,2 s (era 1,0) | Disputa com o que ainda está sendo lido. **Ficou pior.** Aberta de novo: 0,34 s (era 0,89) |
| Reabrir Despesas ou Receitas | 0,34 s (era 0,9 a 1,0) | A lista aparece em ~0,05 s; o fim é a montagem das linhas |
| Profissional: meus clientes | 2,7 s | 2 s são a vinheta; a consulta, de ~0,5 s, melhora com os arquivos da seção 7 |
| Exportar meus dados | 1,6 s | Toda a conta em uma resposta; o botão reage na hora |

Fora esses, 29 passos reagem entre 101 e 318 ms, quase todos até 150 ms, e 14 dos
347 têm um quadro acima de 100 ms.

### Alguma tela ficou pior?

Uma, em tempo: **Receitas na primeira abertura**, na tabela acima. O resto do que
`comparar.mjs piores` aponta não atrasa a tela:

- salvar, duplicar, confirmar e pagar reagem em 70 a 136 ms, e antes mostravam só
  o botão girando em ~25 ms. O resultado, que é o que se espera, saiu de 1 a 2 s
  para o mesmo quadro;
- filtrar por categoria termina em 0,28 s (era 0,08) porque a lista agora anima;
- sem rede, voltar a um mês termina em 0,38 s (era 0,09) porque a lista se
  refaz com o que está guardado;
- Meu plano e o detalhe do cliente têm um a três quadros longos (até 0,2 s)
  na primeira abertura, com o tempo total menor que antes;
- "mês anterior" no relatório do profissional passou de 0,03 para 0,38 s: a
  tela agora avisa que está lendo, e o roteiro conta até o aviso sair. A leitura
  em si é a mesma, de ~0,3 s.

### Conferido

- **Números iguais.** Total do Início, Contas e Visão geral são conferidos por
  teste contra a soma do banco, antes e depois de cada ação e de cada desfazer.
- **Regra de efetivar e pendente**, nos testes `efetivar_na_hora_test.dart`,
  `salvar_na_hora_test.dart` e `mudanca_test.dart`: a tela muda sem esperar a
  rede, "Desfazer" restaura, a falha volta atrás com aviso, o diálogo do mês só
  aparece com vencimento em outro mês e abre sem rede.
- **Cache**, em `cache_de_leitura_test.dart` e `leitura_das_telas_test.dart`: vence
  quando se grava, não mistura meses, resposta atrasada não cobre o mês atual.
- **Rede boa, 3G, sem rede e a volta da rede**; toque duplo rápido; cinco trocas
  de mês seguidas.

### Como ler os números

- **Mais requisições em alguns passos.** Depois de gravar, as telas que ficaram
  abertas atrás conferem os números com o banco. Isso acontece depois de a tela já
  ter respondido.
- **"Voltar para pendente" e "Desfazer" em ~200 ms.** O ícone muda no quadro do
  toque. O medidor lê textos, e o que ele vê é o aviso novo entrando quando o
  anterior termina de sair.
- **Fechar o menu lateral e o leque do "+"** são medidos no fim da animação.
- **Sem rede, num mês nunca aberto**, a tela mostra o esqueleto até a rede voltar.
  Antes ela mostrava um mês vazio, que era informação errada.
- **O diagnóstico do piloto ficou desligado** na medição, porque a tabela dele
  ainda não existe no banco usado. Ligado, custa cerca de 2,3 ms a mais por ação.

## 9. Pendências e riscos

| O quê | Por que não foi feito | Ganho esperado | Esforço |
| --- | --- | --- | --- |
| Levar o projeto para `sa-east-1` (São Paulo) | Decisão sua: é criar outro projeto e migrar dados e contas | Cada ida ao servidor de ~290 para ~30 a 60 ms; toda abertura a frio e toda gravação | 1 a 2 dias, com janela de manutenção |
| Aplicar `0040` e `0041` em produção | Pedido seu: revisar antes | Painel do profissional de 235 para 16 ms no banco | 1 h, com cópia de segurança |
| Guardar a fila de gravação no aparelho | Muda o que acontece com um lançamento pendente quando o app fecha | Hoje, o que falhou e ainda não foi repetido se perde se o app for fechado; o aviso fica na tela até a pessoa decidir | 1 a 2 dias |
| HTTP/2 (`cronet_http`) | Dependência nova | Abertura do app: as 22 chamadas dividem uma conexão | Meio dia |
| Receitas e a troca de mês logo depois de abrir o app | Os ganhos fáceis acabaram; falta aliviar a montagem dos cards do Início | De ~1,2 s para perto de 0,5 s | 2 a 3 dias |
| Agendar avisos fora da linha da tela | Está dentro do plugin | Some a pausa de até 0,2 s se um toque cair em cima de um agendamento | 1 dia |

Os tempos de ganho da região e do HTTP/2 são estimativas; os do banco foram
medidos.

## 10. Arquivos

Sete commits, todos com o prefixo `perf:`; o último traz esta página e a medição
final.

**Novos**

- `docs/`: `PERFORMANCE.md`
- `docs/perf/`: `0040_indices.sql`, `0041_regras_de_acesso.sql`, `after.csv`, `baseline.csv`
- `integration_test/apoio/`: `cache.dart`, `medidor.dart`, `plataforma.dart`
- `integration_test/`: `roteiro_test.dart`
- `lib/controller/`: `le_do_banco.dart`, `permanentes.dart`
- `lib/data/repositories/`: `livro_do_mes.dart`
- `lib/model/wallet/`: `mudanca.dart`
- `lib/services/`: `cache_de_leitura.dart`, `fila_de_operacoes.dart`, `folga.dart`, `leitura_adiantada.dart`, `mudancas.dart`, `registro_de_rede.dart`, `um_por_quadro.dart`
- `lib/view/shared/`: `acao_imediata.dart`, `esqueleto.dart`, `lista_animada.dart`, `na_frente.dart`, `obx_na_vez.dart`, `valor_contado.dart`
- `test/apoio/`: `banco_de_mentira.dart`, `letra_de_verdade.dart`, `supabase_de_mentira.dart`
- `test/`: `cache_de_leitura_test.dart`, `efetivar_na_hora_test.dart`, `folga_test.dart`, `leitura_das_telas_test.dart`, `mudanca_test.dart`, `salvar_na_hora_test.dart`, `senha_vencida_test.dart`, `tela_inicial_quieta_test.dart`, `telas_sem_espera_test.dart`
- `tool/perf/`: `acesso.sql`, `auth_stub.sql`, `comparar.mjs`, `consultas.sql`, `gateway.mjs`, `medir.mjs`, `preparar.sh`, `roteiro.mjs`, `semente.sql`

**Alterados**

- `android/app/`: `build.gradle.kts`
- `lib/auditoria/`: `audit_logger.dart`
- `lib/config/`: `formatters.dart`
- `lib/controller/all_transaction/`: `all_transaction_controller.dart`
- `lib/controller/auth_controller/`: `login_controller.dart`
- `lib/controller/diagnosis/`: `diagnosis_controller.dart`
- `lib/controller/edit_profile/`: `edit_profile_controller.dart`
- `lib/controller/finance/`: `accounts_controller.dart`, `accounts_month_controller.dart`, `cards_controller.dart`, `closure_controller.dart`, `commitments_controller.dart`, `csv_import_controller.dart`, `export_controller.dart`, `pending_controller.dart`, `report_controller.dart`
- `lib/controller/goals_controller/`: `goals_controller.dart`
- `lib/controller/groups_controller/`: `groups_controller.dart`
- `lib/controller/home_controller/`: `home_controller.dart`, `resumo_cards_controller.dart`
- `lib/controller/monthly/`: `selected_month_controller.dart`
- `lib/controller/`: `plan_controller.dart`, `privacy_controller.dart`
- `lib/controller/professional/`: `advice_controller.dart`, `professional_controller.dart`
- `lib/controller/savings_controller/`: `savings_controller.dart`
- `lib/controller/splash/`: `splash_controller.dart`
- `lib/controller/splits_controller/`: `splits_controller.dart`
- `lib/controller/wallet/`: `entry_list_controller.dart`
- `lib/controller/wallet_controller/`: `wallet_controller.dart`
- `lib/data/`: `monthly_source.dart`
- `lib/data/repositories/`: `accounts_repository.dart`, `advice_repository.dart`, `cards_repository.dart`, `categories_repository.dart`, `finance_repository.dart`, `monthly_ledger_repository.dart`, `plan_repository.dart`, `privacy_repository.dart`, `professional_repository.dart`, `settlement_repository.dart`, `transaction_repository.dart`
- `lib/`: `main.dart`
- `lib/model/`: `advice_models.dart`, `finance_models.dart`, `split_model.dart`, `transaction_model.dart`
- `lib/model/finance/`: `account.dart`
- `lib/model/monthly/`: `monthly_transaction.dart`
- `lib/model/wallet/`: `entry_form.dart`, `settlement.dart`
- `lib/services/`: `auto_settle_runner.dart`, `connectivity_service.dart`, `notification_service.dart`, `recurrence_runner.dart`, `sair_da_conta.dart`
- `lib/view/accounts/`: `account_actions_sheet.dart`, `account_chart_sheet.dart`, `account_detail_screen.dart`, `accounts_dialogs.dart`, `accounts_screen.dart`
- `lib/view/cards/`: `card_detail_screen.dart`, `cards_dialogs.dart`, `invoice_breakdown_sheet.dart`, `invoice_widgets.dart`, `pay_invoice_sheet.dart`
- `lib/view/finance/`: `accounts_screen.dart`, `cards_screen.dart`, `closure_screen.dart`, `csv_import_screen.dart`, `debts_screen.dart`, `finance_widgets.dart`, `my_advice_screen.dart`, `pending_screen.dart`, `recurrences_screen.dart`, `report_screen.dart`
- `lib/view/goals/`: `goals_screen.dart`
- `lib/view/home/components/`: `accounts_card.dart`, `cards_card.dart`, `category_expenses_card.dart`, `category_trend_sheet.dart`, `latest_expenses_card.dart`, `resumo_card.dart`, `savings_card.dart`, `transactions_sheet.dart`
- `lib/view/home/`: `home_screen.dart`
- `lib/view/monthly/`: `monthly_format.dart`, `monthly_screen.dart`, `monthly_summary_header.dart`
- `lib/view/onboarding/`: `onboarding_screen.dart`
- `lib/view/professional/`: `advice_screen.dart`, `client_detail_screen.dart`, `professional_home.dart`
- `lib/view/profile/`: `edit_profile_screen.dart`, `notification_prefs_screen.dart`, `privacy_screen.dart`
- `lib/view/splits/`: `add_split_screen.dart`, `group_detail_screen.dart`, `splits_screen.dart`
- `lib/view/wallet/`: `add_transaction_screen.dart`, `all_transaction_screen.dart`, `edit_transaction_screen.dart`, `entry_detail_screen.dart`, `entry_list_screen.dart`, `entry_menu.dart`, `new_entry_screen.dart`, `settle_action.dart`, `sms_import_screen.dart`, `transaction_details_screen.dart`
- `lib/widgets/`: `bottom_navigation.dart`, `common_bottom_sheet.dart`
- `./`: `pubspec.lock`, `pubspec.yaml`
- `test/`: `auditoria_listas_test.dart`, `home_numeros_batem_test.dart`, `settlement_test.dart`
