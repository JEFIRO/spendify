// Painel do profissional: a fila de revisão primeiro.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/main.dart';
import 'package:spendify/services/sair_da_conta.dart';
import 'package:spendify/view/professional/client_detail_screen.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class ProfessionalHome extends StatelessWidget {
  const ProfessionalHome({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(ProfessionalController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Meus clientes',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
        actions: [_MenuDaConta(cores: cores)],
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(altura: 108);
        }
        final faltam = ctrl.semAutorizacao.value;
        final avisoDosQueFaltam = faltam == 1
            ? '1 cliente vinculado ainda não autorizou o acompanhamento. Ele '
                'autoriza em Fechamento do mês.'
            : '$faltam clientes vinculados ainda não autorizaram o '
                'acompanhamento. Eles autorizam em Fechamento do mês.';
        if (ctrl.clientes.isEmpty) {
          return FinVazioPuxavel(
            emoji: '🧑‍🤝‍🧑',
            texto: faltam > 0
                ? avisoDosQueFaltam
                : 'Nenhum cliente vinculado ainda.\n'
                    'Quando houver, eles aparecem aqui com o mês deles.',
            cores: cores,
            aoPuxar: ctrl.atualizar,
          );
        }

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              if (ctrl.fila.isNotEmpty) ...[
                Text(
                  ctrl.fila.length == 1
                      ? '1 esperando sua revisão'
                      : '${ctrl.fila.length} esperando sua revisão',
                  style: TextStyle(
                      color: cores.texto,
                      fontSize: 16,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                ...ctrl.fila.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Cartao(c: c, cores: cores, destaque: true),
                    )),
                const SizedBox(height: 18),
              ],
              if (ctrl.demais.isNotEmpty) ...[
                // "Demais" só faz sentido se houve uma fila antes. Sem ela,
                // o cabeçalho ficava solto, contrastando com nada.
                Text(ctrl.fila.isEmpty ? 'Clientes' : 'Demais clientes',
                    style: TextStyle(
                        color: cores.apagado,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                ...ctrl.demais.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Cartao(c: c, cores: cores, destaque: false),
                    )),
              ],
              if (faltam > 0) ...[
                const SizedBox(height: 8),
                Text(avisoDosQueFaltam,
                    style: TextStyle(
                        color: cores.apagado, fontSize: 13, height: 1.45)),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _Cartao extends StatelessWidget {
  final ClientOverview c;
  final FinCores cores;
  final bool destaque;

  const _Cartao({required this.c, required this.cores, required this.destaque});

  @override
  Widget build(BuildContext context) {
    final corEstado = switch (c.closureStatus) {
      ClosureStatus.approved => AppColor.income,
      ClosureStatus.submitted => AppColor.warning,
      ClosureStatus.changesRequested => AppColor.expense,
      ClosureStatus.open => cores.apagado,
    };

    return InkWell(
      onTap: () => Get.to(() => ClientDetailScreen(clientId: c.clientId)),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: destaque
                  ? AppColor.warning.withValues(alpha: 0.5)
                  : cores.borda),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(c.name,
                      style: TextStyle(
                          color: cores.texto,
                          fontSize: 16,
                          fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: corEstado.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(c.closureStatus.rotulo,
                      style: TextStyle(
                          color: corEstado,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Metrica(
                    rotulo: c.mesJaPassou
                        ? 'Margem de ${Fmt.monthName(c.mes)}'
                        : 'Margem do mês',
                    valor: Fmt.money(c.monthMargin),
                    cor: c.noVermelho ? AppColor.expense : AppColor.income,
                    cores: cores),
                _Metrica(
                    rotulo: 'Saldo',
                    valor: Fmt.money(c.balance),
                    cor: cores.texto,
                    cores: cores),
              ],
            ),
            if (c.nextMeetingAt != null) ...[
              const SizedBox(height: 10),
              Text('Conversa ${Fmt.dayMonthHour(c.nextMeetingAt!)}',
                  style:
                      const TextStyle(color: AppColor.primary, fontSize: 12.5)),
            ],
            if (c.totalDebt > 0 ||
                c.openInvoices > 0 ||
                c.pendingCount > 0 ||
                c.pendingRecommendations > 0) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (c.totalDebt > 0)
                    _Pastilha(
                        texto: 'Dívida ${Fmt.money(c.totalDebt)}',
                        cor: AppColor.expense,
                        cores: cores),
                  if (c.openInvoices > 0)
                    _Pastilha(
                        texto: 'Faturas ${Fmt.money(c.openInvoices)}',
                        cor: AppColor.warning,
                        cores: cores),
                  if (c.pendingCount > 0)
                    _Pastilha(
                        texto: c.pendingCount == 1
                            ? '1 a confirmar'
                            : '${c.pendingCount} a confirmar',
                        cor: AppColor.warning,
                        cores: cores),
                  if (c.pendingRecommendations > 0)
                    _Pastilha(
                        texto: c.pendingRecommendations == 1
                            ? '1 sem resposta'
                            : '${c.pendingRecommendations} sem resposta',
                        cor: AppColor.primary,
                        cores: cores),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Metrica extends StatelessWidget {
  final String rotulo;
  final String valor;
  final Color cor;
  final FinCores cores;
  const _Metrica({
    required this.rotulo,
    required this.valor,
    required this.cor,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rotulo, style: TextStyle(color: cores.apagado, fontSize: 11)),
            const SizedBox(height: 2),
            Text(valor,
                style: TextStyle(
                    color: cor, fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _Pastilha extends StatelessWidget {
  final String texto;
  final Color cor;
  final FinCores cores;
  const _Pastilha(
      {required this.texto, required this.cor, required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(texto, style: TextStyle(color: cor, fontSize: 11.5)),
      );
}

/// A conta em que se está, e a porta para sair.
///
/// Esta tela é a raiz do profissional: não tem gaveta, e o voltar fecha o
/// app. Sem isto não havia como sair da conta nem saber em qual se está.
/// O perfil não entra aqui: aquela tela é da carteira pessoal — contas,
/// cartões, dívidas — e nada disso é do profissional.
class _MenuDaConta extends StatelessWidget {
  final FinCores cores;

  const _MenuDaConta({required this.cores});

  @override
  Widget build(BuildContext context) {
    final email = supabaseC.auth.currentUser?.email;

    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, color: cores.texto),
      tooltip: 'Conta',
      color: cores.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (v) {
        if (v == 'sair') _confirmarSaida(context);
      },
      itemBuilder: (_) => [
        if (email != null)
          PopupMenuItem<String>(
            enabled: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Conectado como',
                    style: TextStyle(color: cores.apagado, fontSize: 12)),
                const SizedBox(height: 2),
                Text(email, style: TextStyle(color: cores.texto, fontSize: 14)),
              ],
            ),
          ),
        if (email != null) const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'sair',
          child: Row(
            children: [
              Icon(PhosphorIconsLight.signOut,
                  color: AppColor.expense, size: 20),
              SizedBox(width: 12),
              Text('Sair',
                  style: TextStyle(color: AppColor.expense, fontSize: 15)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmarSaida(BuildContext context) async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cores.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Sair da conta?',
            style: TextStyle(color: cores.texto, fontSize: 18)),
        content: Text(
          'Você volta para a tela de entrada. Seus dados continuam salvos.',
          style: TextStyle(color: cores.apagado, fontSize: 15, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child:
                const Text('Sair', style: TextStyle(color: AppColor.expense)),
          ),
        ],
      ),
    );
    if (sair == true) await sairDaConta();
  }
}
