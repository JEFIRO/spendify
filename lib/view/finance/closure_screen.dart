// Fechamento do mês.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/closure_controller.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/finance/pending_screen.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class ClosureScreen extends StatelessWidget {
  const ClosureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(ClosureController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Fechamento do mês',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        final mes = ctrl.mes.value;
        final outros = ctrl.historico
            .where((f) =>
                f.month.year != mes.year || f.month.month != mes.month)
            .toList();

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              _Navegador(ctrl: ctrl, cores: cores),
              const SizedBox(height: 18),
              if (ctrl.esperando)
                const Esqueleto(bloco: 120, linhas: 2, altura: 56)
              else ...[
                _Estado(ctrl: ctrl, cores: cores),
                const SizedBox(height: 16),
                if (ctrl.revisor.value == Revisor.semAutorizacao &&
                    ctrl.status != ClosureStatus.approved) ...[
                  _Autorizar(ctrl: ctrl, cores: cores),
                  const SizedBox(height: 16),
                ],
                if (ctrl.editavel) ...[
                  _Pendentes(ctrl: ctrl, cores: cores),
                  const SizedBox(height: 16),
                  _BotaoEncerrar(ctrl: ctrl, cores: cores),
                ],
                if (ctrl.status == ClosureStatus.submitted &&
                    !ctrl.temRevisor)
                  _BotaoReabrir(ctrl: ctrl),
              ],
              // "Meses anteriores" sem o mês que a tela já mostra inteiro
              // logo acima. Sem este filtro, dezembro aparecia duas vezes na
              // mesma tela — a segunda sob um título dizendo que era outro.
              if (outros.isNotEmpty) ...[
                const SizedBox(height: 26),
                Text('Meses anteriores',
                    style: TextStyle(
                        color: cores.texto,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                ...outros.map((f) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _LinhaHistorico(f: f, ctrl: ctrl, cores: cores),
                    )),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _Navegador extends StatelessWidget {
  final ClosureController ctrl;
  final FinCores cores;
  const _Navegador({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: ctrl.mesAnterior,
            icon: Icon(Icons.chevron_left, color: cores.texto),
          ),
          Text(
            Fmt.monthYear(ctrl.mes.value),
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          IconButton(
            onPressed: ctrl.eMesCorrente ? null : ctrl.proximoMes,
            icon: Icon(Icons.chevron_right,
                color: ctrl.eMesCorrente ? cores.borda : cores.texto),
          ),
        ],
      ));
}

class _Estado extends StatelessWidget {
  final ClosureController ctrl;
  final FinCores cores;
  const _Estado({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => _conteudo(context));

  Widget _conteudo(BuildContext context) {
    final f = ctrl.fechamento.value;
    final status = ctrl.status;

    final (cor, texto) = switch (status) {
      ClosureStatus.open => (
          AppColor.primary,
          ctrl.eMesCorrente
              ? 'O mês ainda está correndo. Quando terminar de lançar tudo, '
                  '${ctrl.temRevisor ? 'encerre para o seu profissional revisar.' : 'encerre para ver o resumo.'}'
              : 'Este mês nunca foi encerrado. Confira os lançamentos e '
                  'encerre quando estiver completo.',
        ),
      ClosureStatus.submitted => (
          ctrl.temRevisor ? AppColor.warning : AppColor.income,
          ctrl.temRevisor
              ? 'Enviado para revisão. Até o seu profissional responder, este '
                  'mês não aceita mudanças — nem suas, nem de importação, nem '
                  'das contas fixas.'
              : 'O resumo está em Relatório do mês. Este mês não aceita '
                  'mudanças; se faltou alguma coisa, é só reabrir.',
        ),
      ClosureStatus.changesRequested => (
          AppColor.expense,
          'Seu profissional pediu complementação. O mês voltou a aceitar '
              'mudanças: ajuste o que ele pediu e encerre de novo.',
        ),
      ClosureStatus.approved => (
          AppColor.income,
          'Aprovado pelo seu profissional. O mês está fechado e o relatório '
              'liberado.',
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ctrl.rotuloDe(status),
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(texto,
              style:
                  TextStyle(color: cores.apagado, fontSize: 13, height: 1.5)),
          if (status == ClosureStatus.changesRequested &&
              (f?.reviewNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cores.card,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('O que ele pediu',
                      style: TextStyle(color: cores.apagado, fontSize: 11)),
                  const SizedBox(height: 4),
                  Text(f!.reviewNote!,
                      style: TextStyle(
                          color: cores.texto, fontSize: 14, height: 1.45)),
                ],
              ),
            ),
          ],
          if (status == ClosureStatus.approved && f?.approvedAt != null) ...[
            const SizedBox(height: 8),
            Text('Aprovado em ${Fmt.dayMonthYear(f!.approvedAt!)}',
                style: TextStyle(color: cores.apagado, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _Pendentes extends StatelessWidget {
  final ClosureController ctrl;
  final FinCores cores;
  const _Pendentes({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => _conteudo(context));

  Widget _conteudo(BuildContext context) {
    final n = ctrl.pendentesDoMes.length;
    if (n == 0) {
      return Row(
        children: [
          const Text('✅', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Nada esperando confirmação neste mês.',
                style: TextStyle(color: cores.apagado, fontSize: 13)),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColor.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            n == 1
                ? '1 movimentação ainda esperando você'
                : '$n movimentações ainda esperando você',
            style: TextStyle(
                color: cores.texto, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            ctrl.temRevisor
                ? 'Elas não entraram em nada. Encerrando assim, seu '
                    'profissional revisa um mês incompleto sem saber disso.'
                : 'Elas não entraram em nada. Encerrando assim, o resumo sai '
                    'sem elas.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Get.to(() => const PendingScreen()),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Conferir agora',
                style: TextStyle(color: AppColor.primary, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _BotaoEncerrar extends StatelessWidget {
  final ClosureController ctrl;
  final FinCores cores;
  const _BotaoEncerrar({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => SizedBox(
        height: 54,
        child: ElevatedButton(
          onPressed: ctrl.podeEncerrar ? () => _confirmar(context) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColor.primary,
            disabledBackgroundColor: cores.borda,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15)),
          ),
          child: ctrl.enviando.value
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : Text(
                  ctrl.temRevisor
                      ? 'Encerrar e mandar revisar'
                      : 'Encerrar o mês',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
        ),
      ));

  void _confirmar(BuildContext context) {
    final n = ctrl.pendentesDoMes.length;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cores.elevado,
        title: Text('Encerrar ${Fmt.monthYear(ctrl.mes.value)}?',
            style: TextStyle(color: cores.texto, fontSize: 18)),
        content: Text(
          switch ((n, ctrl.temRevisor)) {
            (0, true) =>
              'Depois disso o mês para de aceitar mudanças, até seu '
                  'profissional revisar. Importação e contas fixas também '
                  'ficam bloqueadas neste mês.',
            (0, false) =>
              'Depois disso o mês para de aceitar mudanças, inclusive de '
                  'importação e contas fixas. Se faltar algo, você pode '
                  'reabrir.',
            (_, true) =>
              'Você ainda tem $n esperando confirmação. Elas não entraram '
                  'em nada, e encerrar agora manda o mês incompleto para '
                  'revisão.',
            (_, false) =>
              'Você ainda tem $n esperando confirmação. Elas não entraram '
                  'em nada, e o resumo sai sem elas.',
          },
          style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ctrl.encerrar();
            },
            child: Text(n == 0 ? 'Encerrar' : 'Encerrar assim mesmo',
                style: const TextStyle(
                    color: AppColor.primary, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// Há um profissional vinculado, mas ele não vê nada até o cliente autorizar.
/// O pedido fica aqui porque é encerrando o mês que a falta dele aparece.
class _Autorizar extends StatelessWidget {
  final ClosureController ctrl;
  final FinCores cores;
  const _Autorizar({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: AppDimens.cardPadding,
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(AppDimens.radiusXL),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Falta você autorizar o acompanhamento',
                style: AppTypography.bodyLarge(cores.texto)),
            const SizedBox(height: AppDimens.spaceSM),
            Text(
              '$textoDoAceiteProfissional Sem isso, ele não vê nada seu.',
              style: AppTypography.body(cores.apagado),
            ),
            const SizedBox(height: AppDimens.spaceLG),
            Obx(() => OutlinedButton(
                  onPressed: ctrl.enviando.value ? null : ctrl.autorizar,
                  child: const Text('Autorizar'),
                )),
          ],
        ),
      );
}

/// Só para quem não tem revisor. Não pede confirmação: encerrar de novo desfaz.
class _BotaoReabrir extends StatelessWidget {
  final ClosureController ctrl;
  const _BotaoReabrir({required this.ctrl});

  @override
  Widget build(BuildContext context) => Obx(() => OutlinedButton(
        onPressed: ctrl.podeReabrir ? ctrl.reabrir : null,
        child: const Text('Reabrir o mês'),
      ));
}

class _LinhaHistorico extends StatelessWidget {
  final MonthClosure f;
  final ClosureController ctrl;
  final FinCores cores;
  const _LinhaHistorico(
      {required this.f, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final cor = switch (f.status) {
      ClosureStatus.approved => AppColor.income,
      ClosureStatus.submitted =>
        ctrl.temRevisor ? AppColor.warning : AppColor.income,
      ClosureStatus.changesRequested => AppColor.expense,
      ClosureStatus.open => cores.apagado,
    };

    return InkWell(
      onTap: () => ctrl.irPara(f.month),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cores.borda),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(Fmt.monthYear(f.month),
                  style: TextStyle(color: cores.texto, fontSize: 14)),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(ctrl.rotuloDe(f.status),
                  style: TextStyle(
                      color: cor, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
