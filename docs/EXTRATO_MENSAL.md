# Transações e Extrato mensal

A seção "Transações" junta Despesas, Receitas, Transferências e Extrato num
contêiner só, com abas embaixo. Este documento guarda o levantamento feito antes
do código, as decisões, a regra do saldo acumulado, as medições e os limites.

## 1. Levantamento (Fase 0, 25/12/2026)

Feito antes de qualquer mudança de código, sobre o commit `a06ed24`.

### O que já existia e foi reaproveitado

| Assunto | Onde | O que faz |
| --- | --- | --- |
| Drawer e pilha | `lib/widgets/app_navigation.dart`, `app_drawer.dart` | `DestinoApp`, `destinoAtual` (destaque), `abrirDestino` (push sobre o Início), `DestinoHospedado` (`PopScope`) |
| Mês selecionado | `lib/controller/monthly/selected_month_controller.dart` | fonte única do mês; lê os vizinhos por trás |
| Cálculo do mês da conta | `lib/model/finance/account_month.dart` | `computeAccountMonth` e `computeAccountsMonth`, puras |
| Contas e saldo de abertura | `AccountsMonthController`, `AccountsRepository` | contas ativas e uma linha `abertura-<conta>` por conta |
| Linhas do mês | `lib/data/repositories/livro_do_mes.dart` | uma consulta por mês, dividida por todas as telas |
| Despesas e Receitas | `lib/view/wallet/entry_list_screen.dart` | uma tela só, trocando o tipo |
| Efetivar | `lib/view/wallet/settle_action.dart` | otimista, com "Desfazer", volta atrás e o diálogo do outro mês |
| Menu do lançamento | `lib/view/wallet/entry_menu.dart` | editar, duplicar, excluir com confirmação |
| Transferir | `AccountsMonthController.transferir` | duas pernas, um `transfer_group_id` |
| PDF e CSV | `pdf_report_service.dart`, `csv_seguro.dart` | tabela, rodapé, proteção contra fórmula |
| Peças de lista | `view/shared/` e `back_to_top_button.dart` | esqueleto, valor contado, voltar ao topo |
| Cache | `lib/services/cache_de_leitura.dart` | mostra o guardado e confere por trás; sem rede, serve o guardado |

### O que faltava

- Os itens Transferências e Extrato no Drawer, e as duas telas.
- Um contêiner com abas. O botão "Extrato" da lista só dizia que ainda não existia.
- O saldo acumulado por dia.
- Exportar um mês por conta.
- Cores de tema em Despesas e Receitas: eram pretas também no tema claro.

### O que o levantamento revelou

- **Mais de mil lançamentos no mês:** `LivroDoMes.linhasDe` não paginava, e o
  PostgREST corta em 1.000 linhas sem avisar.
- **Pagamento recusado não chega ao banco.** `sms_parser_service.dart` descarta a
  mensagem, e a tabela só conhece `pending` e `confirmed`.
- **O índice pedido já existe:** `transactions_user_date_idx (user_id, date desc)`,
  da migração 0001. Nenhum SQL novo é necessário.
- **Realtime** só existe em "Dividir conta". O extrato não o usa (seção 5).

## 2. Situação em 25/12/2026

- **Análise estática:** saída 0, 105 avisos.
- **Suíte completa:** 812 testes passaram, nenhum falhou.

## 3. A regra do saldo acumulado

- Começa no "Inicial" e soma, dia a dia, efetivados e pendentes, em centavos.
- O saldo do último dia é sempre igual ao "Previsto".
- O dia é o da efetivação, ou o do vencimento quando pendente. Se ele cai fora do
  mês, vale a data do lançamento.

## 4. Decisões

- Compra no cartão aparece na data da compra e não mexe no saldo. Pagar a fatura é
  transferência.
- Em "Todas as contas", a transferência é uma linha só. Com uma conta escolhida,
  aparece apenas o lado dela.
- Vencidos de outros meses aparecem em Despesas e Receitas, e não no Extrato: lá
  cada lançamento fica no mês dele. Por isso a pergunta "Contabilizar no mês da
  efetivação?" surge nas listas, e efetivar no Extrato conta no mês aberto.
- Efetivar uma transferência efetiva os dois lados juntos.
- A exportação leva o mês inteiro da conta escolhida, sem os filtros da tela.
- A auditoria guarda só nomes fechados de ações, sem valor nem descrição.

## 5. Limitações

- Sem realtime: o que muda noutro aparelho aparece na próxima leitura.
- Detalhes e cadastro continuam com as cores escuras de antes.
- Nada foi visto em aparelho. As metas de tempo no SM-A115M não foram medidas, e o
  teste de integração com 1.000 lançamentos não foi escrito.
