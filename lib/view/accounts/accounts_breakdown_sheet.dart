// A folha "Detalhamento das contas".
//
// É o consolidado do mês: a soma de `computeAccountMonth` sobre todas as
// contas, separada em efetivado (Consolidado) e prometido (Pendentes). As
// contas com "Ignorar nos totais" aparecem como "Não somadas" — separadas,
// nunca escondidas: dinheiro que existe e não entra na conta precisa ser
// visível, senão o total parece errado.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';

Future<void> abrirDetalhamentoDasContas(BuildContext context) {
  return abrirFolhaDoModulo<void>(
    context,
    alturaInicial: 0.85,
    conteudo: (ctx) => const DetalhamentoContasSheet(),
  );
}

class DetalhamentoContasSheet extends StatelessWidget {
  const DetalhamentoContasSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = AccountsMonthController.instancia;

    return Obx(() {
      ctrl.geracao.value;
      final t = ctrl.totais;
      final mes = ctrl.mesSelecionado;

      return Column(
        children: [
          const AlcaDaFolha(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Detalhamento das contas',
                style: ContasTokens.nomeGrande(ContasTokens.texto),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                CartaoDoDetalhamento(
                  titulo: 'Resumo',
                  filhos: [
                    LinhaDeValor(
                      rotulo: 'Referência',
                      valor: Fmt.fullMonthYear(mes),
                    ),
                    const Divider(height: 1, color: ContasTokens.linhaFina),
                    LinhaDeValor(
                      rotulo: 'Registros',
                      valor: '${t.registros}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CartaoDoDetalhamento(
                  titulo: 'Consolidado',
                  filhos: [
                    LinhaDeValor(
                      rotulo: 'Saldo Inicial',
                      valor: Fmt.money(t.somadas.saldoInicial),
                      corDoValor:
                          ContasTokens.corDoValor(t.somadas.saldoInicial),
                    ),
                    LinhaDeValor(
                      rotulo: 'Receitas efetivadas',
                      valor: Fmt.money(t.somadas.receitasEfetivadas),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.receitasEfetivadas, ContasTokens.positivo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Despesas pagas',
                      valor: Fmt.money(t.somadas.despesasEfetivadas),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.despesasEfetivadas, ContasTokens.negativo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Transf. creditadas efetivadas',
                      valor:
                          Fmt.money(t.somadas.transfCreditadasEfetivadas),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.transfCreditadasEfetivadas,
                          ContasTokens.positivo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Transf. debitadas efetivadas',
                      valor: Fmt.money(t.somadas.transfDebitadasEfetivadas),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.transfDebitadasEfetivadas,
                          ContasTokens.negativo),
                    ),
                    const SizedBox(height: 6),
                    DestaqueDoDetalhamento(rotulo: 'Saldo atual', valor: t.saldoAtual),
                    const SizedBox(height: 6),
                    LinhaDeValor(
                      rotulo: 'Não somadas',
                      valor: Fmt.money(t.saldoNaoSomado),
                      corDoValor: ContasTokens.corDoValor(t.saldoNaoSomado),
                    ),
                    LinhaDeValor(
                      rotulo: 'Total com Não somadas',
                      valor: Fmt.money(t.totalComNaoSomadas),
                      corDoValor:
                          ContasTokens.corDoValor(t.totalComNaoSomadas),
                      forte: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CartaoDoDetalhamento(
                  titulo: 'Pendentes',
                  filhos: [
                    LinhaDeValor(
                      rotulo: 'Receitas pendentes',
                      valor: Fmt.money(t.somadas.receitasPendentes),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.receitasPendentes, ContasTokens.positivo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Despesas pendentes',
                      valor: Fmt.money(t.somadas.despesasPendentes),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.despesasPendentes, ContasTokens.negativo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Transf. creditadas pendentes',
                      valor: Fmt.money(t.somadas.transfCreditadasPendentes),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.transfCreditadasPendentes, ContasTokens.positivo),
                    ),
                    LinhaDeValor(
                      rotulo: 'Transf. debitadas pendentes',
                      valor: Fmt.money(t.somadas.transfDebitadasPendentes),
                      corDoValor: ContasTokens.corDoPapel(
                          t.somadas.transfDebitadasPendentes, ContasTokens.negativo),
                    ),
                    const SizedBox(height: 6),
                    DestaqueDoDetalhamento(
                        rotulo: 'Saldo previsto', valor: t.saldoPrevisto),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Transferência não é receita nem despesa: ela só move o '
                  'dinheiro de lugar, e por isso aparece numa linha própria.',
                  style: ContasTokens.rotuloPequeno(ContasTokens.apagado),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

/// Um bloco do detalhamento. A fatura do cartão usa o mesmo.
class CartaoDoDetalhamento extends StatelessWidget {
  final String titulo;
  final List<Widget> filhos;
  final ColorScheme? esquema;

  const CartaoDoDetalhamento({
    super.key,
    required this.titulo,
    required this.filhos,
    this.esquema,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: esquema?.surfaceContainerLow ?? ContasTokens.cardAlto,
        borderRadius: BorderRadius.circular(ContasTokens.raioCardAlto),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: ContasTokens.nomeDaConta(
                esquema?.onSurface ?? ContasTokens.texto),
          ),
          const SizedBox(height: 6),
          ...filhos,
        ],
      ),
    );
  }
}

/// O número que o cartão existe para mostrar: grande, colorido pelo sinal,
/// sobre a faixa tintada.
class DestaqueDoDetalhamento extends StatelessWidget {
  final String rotulo;
  final double valor;

  /// Sem elas, a cor vem do sinal do valor: é saldo. Numa fatura, valor
  /// positivo é dívida, e quem chama diz a cor.
  final Color? cor;
  final Color? fundo;
  final ColorScheme? esquema;

  const DestaqueDoDetalhamento({
    super.key,
    required this.rotulo,
    required this.valor,
    this.cor,
    this.fundo,
    this.esquema,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: fundo ?? ContasTokens.faixaDoSaldo(valor),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rotulo,
            style: ContasTokens.rotuloPequeno(
                esquema?.onSurfaceVariant ?? ContasTokens.rotulo),
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: ContasTokens.troca,
            switchInCurve: ContasTokens.easeTroca,
            child: Text(
              Fmt.money(valor),
              key: ValueKey('$rotulo$valor'),
              style: ContasTokens.valorGrande(
                  cor ?? ContasTokens.corDoValor(valor)),
            ),
          ),
        ],
      ),
    );
  }
}
