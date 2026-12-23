// O card "Contas" do Resumo.
//
// Os números saem de `computeAccountMonth`, a mesma função das telas de conta.
// É de propósito: enquanto cada tela somava do seu jeito, a lista dizia um
// saldo e o detalhamento dizia outro, e não havia como saber qual estava
// certo. Aqui o card não soma nada — ele pergunta ao mesmo lugar.
//
// Quem entra: só conta com "Exibir na tela de Resumo" ligado, na ordem de
// "Configurar ordem". Quem é somada no Total: todas essas menos as com
// "Ignorar nos totais" — que continuam na lista, porque escondê-las faria o
// cliente procurar uma conta que ele mesmo cadastrou.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/view/accounts/account_detail_screen.dart';
import 'package:spendify/view/accounts/account_entries_sheet.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';

class CardDeContas extends StatelessWidget {
  /// Mostra "R$ •••" no lugar das quantias — o mesmo olho da Visão geral.
  final bool valoresVisiveis;

  const CardDeContas({super.key, required this.valoresVisiveis});

  @override
  Widget build(BuildContext context) {
    final prefs = ResumoCardsController.instancia;
    final ctrl = AccountsMonthController.instancia;

    return ObxNaVez(() {
      if (!prefs.visivel(CardDoResumo.contas)) return const SizedBox.shrink();

      // Lidos dentro do Obx: é o que faz o card recalcular quando o mês muda e
      // quando a carga das contas termina.
      final geracao = ctrl.geracao.value;
      final esperando = ctrl.esperando;

      final doResumo = ctrl.contas.where((c) => c.exibirNoResumo).toList()
        ..sort((a, b) => a.ordem.compareTo(b.ordem));
      // Os saldos também: o Builder lá embaixo roda depois que o Obx parou de
      // escutar, e o card ficava com o número de antes do lançamento.
      final totais = ctrl.totaisDoResumo;
      final resumos = [for (final c in doResumo) ctrl.resumoDe(c)];

      return ResumoCard(
        titulo: 'Contas',
        rotuloDeAbrir: 'Abrir a tela de Contas',
        aoAbrir: () => Get.to(() => const ContasScreen()),
        acoes: [
          AcaoDoCard(
            rotulo: 'Configurar ordem',
            icone: PhosphorIconsLight.listNumbers,
            aoEscolher: () => abrirConfigurarOrdem(context),
          ),
          AcaoDoCard(
            rotulo: 'Ocultar card',
            icone: PhosphorIconsLight.eyeSlash,
            aoEscolher: () => prefs.ocultar(CardDoResumo.contas),
          ),
        ],
        filho: Builder(
          builder: (_) {
            if (esperando) {
              return const EsqueletoDoCard(linhas: 3, alturaDaLinha: 56);
            }
            if (doResumo.isEmpty) {
              return VazioDoCard(
                icone: PhosphorIconsLight.bank,
                mensagem: ctrl.contas.isEmpty
                    ? 'Você ainda não cadastrou nenhuma conta.'
                    : 'Nenhuma conta está marcada para aparecer no Resumo.',
                rotuloDaAcao: ctrl.contas.isEmpty
                    ? 'Cadastrar conta'
                    : 'Abrir Contas',
                aoAgir: () => Get.to(() => const ContasScreen()),
              );
            }

            return Column(
              children: [
                for (final (i, c) in doResumo.indexed)
                  _LinhaDaConta(
                    key: ValueKey(c.id ?? c.nome),
                    conta: c,
                    resumo: resumos[i],
                    geracao: geracao,
                    valoresVisiveis: valoresVisiveis,
                  ),
                const SizedBox(height: 10),
                _LinhaDoTotal(
                  totais: totais,
                  geracao: geracao,
                  valoresVisiveis: valoresVisiveis,
                ),
              ],
            );
          },
        ),
      );
    });
  }
}

/// Uma conta: avatar, nome, saldo do fim do mês e — quando há promessa no mês
/// — o previsto logo abaixo dos dois.
class _LinhaDaConta extends StatelessWidget {
  final Account conta;
  final AccountMonthSummary resumo;
  final int geracao;
  final bool valoresVisiveis;

  const _LinhaDaConta({
    super.key,
    required this.conta,
    required this.resumo,
    required this.geracao,
    required this.valoresVisiveis,
  });

  String _dinheiro(double v) => valoresVisiveis ? Fmt.money(v) : r'R$ •••';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final saldo = resumo.saldoFinal;
    // "Previsto" só aparece quando ele DIFERE do saldo. Repetir o mesmo número
    // duas vezes não informa nada e só rouba a linha de baixo.
    final mostrarPrevisto =
        resumo.temPendencias && resumo.saldoPrevisto != saldo;

    return Semantics(
      button: true,
      label: 'Abrir os detalhes de ${conta.nome}',
      child: InkWell(
        onTap: () =>
            Get.to(() => ContaDetalhesScreen(contaId: conta.id ?? '')),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              AvatarDaConta(
                conta: conta,
                tamanho: ResumoTokens.avatarConta,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      conta.nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ResumoTokens.nome(cs),
                    ),
                    if (mostrarPrevisto)
                      Text('Previsto', style: ResumoTokens.rotulo(cs)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Largura mínima garantida: sem ela um nome longo espremeria a
              // coluna de valores até o número quebrar no meio.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 92),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QuantiaAnimada(
                      texto: _dinheiro(saldo),
                      geracao: geracao,
                      estilo: ResumoTokens.valor(
                        ResumoTokens.corDoSaldo(saldo, cs),
                      ),
                    ),
                    if (mostrarPrevisto)
                      QuantiaAnimada(
                        texto: _dinheiro(resumo.saldoPrevisto),
                        geracao: geracao,
                        estilo: ResumoTokens.valorPequeno(cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              MenuDoCard(
                acoes: [
                  AcaoDoCard(
                    rotulo: 'Detalhes',
                    icone: PhosphorIconsLight.info,
                    aoEscolher: () => Get.to(
                      () => ContaDetalhesScreen(contaId: conta.id ?? ''),
                    ),
                  ),
                  AcaoDoCard(
                    rotulo: 'Extrato',
                    icone: PhosphorIconsLight.listBullets,
                    aoEscolher: () =>
                        abrirMovimentacoesDaConta(context, conta),
                  ),
                  AcaoDoCard(
                    rotulo: 'Ajustar saldo',
                    icone: PhosphorIconsLight.slidersHorizontal,
                    aoEscolher: () => abrirAjusteDeSaldo(context, conta),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A soma das contas do Resumo, sem as que pediram para ficar de fora dos
/// totais.
class _LinhaDoTotal extends StatelessWidget {
  final AccountsMonthTotals totais;
  final int geracao;
  final bool valoresVisiveis;

  const _LinhaDoTotal({
    required this.totais,
    required this.geracao,
    required this.valoresVisiveis,
  });

  String _dinheiro(double v) => valoresVisiveis ? Fmt.money(v) : r'R$ •••';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final saldo = totais.saldoAtual;
    final previsto = totais.saldoPrevisto;
    final mostrarPrevisto = totais.somadas.temPendencias && previsto != saldo;

    return BlocoInterno(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filho: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Total',
                  style: ResumoTokens.nome(cs).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (mostrarPrevisto)
                  Text('Previsto', style: ResumoTokens.rotulo(cs)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 92),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                QuantiaAnimada(
                  texto: _dinheiro(saldo),
                  geracao: geracao,
                  estilo: ResumoTokens.valor(
                    ResumoTokens.corDoSaldo(saldo, cs),
                  ).copyWith(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                if (mostrarPrevisto)
                  QuantiaAnimada(
                    texto: _dinheiro(previsto),
                    geracao: geracao,
                    estilo: ResumoTokens.valorPequeno(cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
