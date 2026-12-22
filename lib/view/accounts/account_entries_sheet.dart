// As movimentações de uma conta dentro do mês — o que o ícone de lista do
// card abre.
//
// A lista sai do mesmo histórico que alimenta `computeAccountMonth`: o que
// aparece aqui é exatamente o que formou o saldo mostrado no card. Pendente
// vem marcado, porque é ele que explica a diferença entre saldo e previsto.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/monthly/monthly_format.dart';

Future<void> abrirMovimentacoesDaConta(BuildContext context, Account conta) {
  return abrirFolhaDoModulo<void>(
    context,
    alturaInicial: 0.8,
    conteudo: (ctx) => _FolhaDeMovimentacoes(conta: conta),
  );
}

class _FolhaDeMovimentacoes extends StatelessWidget {
  final Account conta;
  const _FolhaDeMovimentacoes({required this.conta});

  @override
  Widget build(BuildContext context) {
    final ctrl = AccountsMonthController.instancia;

    return Obx(() {
      ctrl.geracao.value;
      final linhas = ctrl.movimentacoesDe(conta);
      final mes = MonthlyFmt.nomeDoMes(ctrl.mesSelecionado);

      return Column(
        children: [
          const AlcaDaFolha(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                AvatarDaConta(conta: conta, tamanho: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(conta.nome,
                          style: ContasTokens.nomeDaConta(ContasTokens.texto)),
                      Text('$mes · ${linhas.length} movimentações',
                          style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: linhas.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'Nenhuma movimentação nesta conta em $mes.',
                        textAlign: TextAlign.center,
                        style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: linhas.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: ContasTokens.linhaFina),
                    itemBuilder: (_, i) => _Linha(t: linhas[i]),
                  ),
          ),
        ],
      );
    });
  }
}

class _Linha extends StatelessWidget {
  final Transaction t;
  const _Linha({required this.t});

  @override
  Widget build(BuildContext context) {
    final cor = t.ehTransferencia
        ? ContasTokens.rotulo
        : ContasTokens.corDoValor(t.valor);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F1F),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              t.ehTransferencia
                  ? Icons.swap_horiz
                  : iconeDaCategoria(t.categoria),
              size: 18,
              color: ContasTokens.rotulo,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.descricao,
                  style: ContasTokens.rotuloTexto(ContasTokens.texto),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${Fmt.dayMonth(t.data)} · ${t.categoria}',
                  style: ContasTokens.rotuloPequeno(ContasTokens.rotulo),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Fmt.money(t.valor), style: ContasTokens.valorPequeno(cor)),
              if (t.pendente) ...[
                const SizedBox(height: 3),
                Text('Pendente',
                    style: ContasTokens.rotuloPequeno(ContasTokens.apagado)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
