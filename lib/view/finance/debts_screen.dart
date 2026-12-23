// Dívidas: quanto ainda se deve e quanto sai por mês.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/commitments_controller.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/na_frente.dart';

class DebtsScreen extends StatelessWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context) => NaFrente(child: _tela(context));

  Widget _tela(BuildContext context) {
    final ctrl = Get.put(CommitmentsController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Dívidas',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColor.primary,
        onPressed: () => _folhaDeDivida(context, ctrl, cores),
        icon: const Icon(PhosphorIconsLight.plus, color: Colors.white, size: 19),
        label: const Text('Nova dívida',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 104, altura: 92);
        }
        if (ctrl.dividas.isEmpty) {
          return FinCartaoVazio(
            emoji: '🫰',
            texto: 'Nenhuma dívida cadastrada.\n'
                'Se existe alguma, vale registrar: ela come o mês antes de '
                'ele começar.',
            cores: cores,
          );
        }
        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            children: [
              _ResumoDaDivida(ctrl: ctrl, cores: cores),
              const SizedBox(height: 18),
              ...ctrl.dividas.map((d) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LinhaDeDivida(
                      divida: d,
                      cores: cores,
                      onPagar: () => _folhaDeParcela(context, ctrl, d, cores),
                    ),
                  )),
            ],
          ),
        );
      }),
    );
  }
}

class _ResumoDaDivida extends StatelessWidget {
  final CommitmentsController ctrl;
  final FinCores cores;
  const _ResumoDaDivida({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColor.expense.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColor.expense.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ainda devo',
              style: TextStyle(color: cores.apagado, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            Fmt.money(ctrl.totalDevido),
            style: TextStyle(
              color: cores.texto,
              fontSize: 27,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          if (ctrl.parcelasPorMes > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${Fmt.money(ctrl.parcelasPorMes)} por mês em parcelas',
              style: TextStyle(color: cores.apagado, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _LinhaDeDivida extends StatelessWidget {
  final DebtModel divida;
  final FinCores cores;
  final VoidCallback onPagar;

  const _LinhaDeDivida({
    required this.divida,
    required this.cores,
    required this.onPagar,
  });

  @override
  Widget build(BuildContext context) {
    final quitada =
        divida.status == 'settled' || divida.remainingAmount <= 0;
    final total = divida.originalAmount;
    final pago = (total - divida.remainingAmount).clamp(0.0, total);
    final fracao = total <= 0 ? 0.0 : (pago / total).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(divida.name,
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        divida.creditor,
                        if (divida.dueDay != null) 'vence dia ${divida.dueDay}',
                        if (divida.interestRate != null)
                          '${Fmt.number(divida.interestRate!)}% a.m.',
                      ].join(' · '),
                      style: TextStyle(color: cores.apagado, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (quitada)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColor.income.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('Quitada',
                      style: TextStyle(
                          color: AppColor.income,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                )
              else
                Text(
                  Fmt.money(divida.remainingAmount),
                  style: const TextStyle(
                      color: AppColor.expense,
                      fontSize: 16,
                      fontWeight: FontWeight.w700),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fracao,
              minHeight: 6,
              backgroundColor: cores.borda,
              valueColor: const AlwaysStoppedAnimation(AppColor.income),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  divida.installmentsTotal == null
                      ? '${Fmt.money(pago)} pagos de ${Fmt.money(total)}'
                      : '${divida.installmentsPaid} de '
                          '${divida.installmentsTotal} parcelas · '
                          '${Fmt.money(pago)} pagos',
                  style: TextStyle(color: cores.apagado, fontSize: 12),
                ),
              ),
              if (!quitada)
                TextButton(
                  onPressed: onPagar,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Pagar parcela',
                      style: TextStyle(
                          color: AppColor.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── folhas ───────────────────────────────────────────────────────────────────

void _folhaDeDivida(
    BuildContext context, CommitmentsController ctrl, FinCores cores) {
  final nome = TextEditingController();
  final credor = TextEditingController();
  final total = TextEditingController();
  final parcela = TextEditingController();
  final parcelas = TextEditingController();
  final dia = TextEditingController();

  abrirFolha(
    context,
    titulo: 'Nova dívida',
    cores: cores,
    rotuloBotao: 'Cadastrar',
    campos: [
      FinCampo(
          controller: nome,
          label: 'O que é (ex: Empréstimo consignado)',
          cores: cores),
      const SizedBox(height: 12),
      FinCampo(controller: credor, label: 'Para quem', cores: cores),
      const SizedBox(height: 12),
      FinCampo(
        controller: total,
        label: 'Quanto ainda deve',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FinCampo(
              controller: parcela,
              label: 'Parcela',
              prefixo: 'R\$ ',
              tipo: const TextInputType.numberWithOptions(decimal: true),
              cores: cores,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FinCampo(
              controller: parcelas,
              label: 'Nº de parcelas',
              tipo: TextInputType.number,
              cores: cores,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FinCampo(
        controller: dia,
        label: 'Dia do vencimento (opcional)',
        tipo: TextInputType.number,
        cores: cores,
      ),
    ],
    onConfirmar: () {
      final p = parseValorBr(parcela.text);
      final n = int.tryParse(parcelas.text);
      final d = int.tryParse(dia.text);
      ctrl.criarDivida(
        nome: nome.text,
        credor: credor.text,
        total: parseValorBr(total.text),
        parcela: p > 0 ? p : null,
        parcelas: (n != null && n > 0) ? n : null,
        diaDoVencimento: (d != null && d >= 1 && d <= 31) ? d : null,
      );
    },
  );
}

void _folhaDeParcela(BuildContext context, CommitmentsController ctrl,
    DebtModel divida, FinCores cores) {
  if (ctrl.contas.isEmpty) {
    abrirFolha(
      context,
      titulo: 'Falta uma conta',
      cores: cores,
      rotuloBotao: 'Entendi',
      campos: [
        Text(
          'Para registrar a parcela é preciso dizer de onde o dinheiro sai. '
          'Cadastre uma conta em Perfil › Minhas finanças.',
          style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.5),
        ),
      ],
      onConfirmar: () {},
    );
    return;
  }

  final sugestao = divida.installmentAmount ?? divida.remainingAmount;
  final valor = TextEditingController(
    text: sugestao.toStringAsFixed(2).replaceAll('.', ','),
  );
  final conta = ctrl.contas.first.id!.obs;

  abrirFolha(
    context,
    titulo: 'Pagar parcela',
    cores: cores,
    rotuloBotao: 'Registrar pagamento',
    campos: [
      Text(
        'A parcela entra como despesa do mês — diferente da fatura do cartão, '
        'esta dívida nunca passou pelo mês antes.',
        style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 14),
      Obx(() => DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: conta.value,
            dropdownColor: cores.elevado,
            decoration: InputDecoration(
              labelText: 'Pagar com',
              labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
              filled: true,
              fillColor: cores.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: ctrl.contas
                .map((c) => DropdownMenuItem(
                      value: c.id,
                      child: RotuloDaConta(
 conta: c, texto: '${c.name} · ${Fmt.money(c.balance ?? 0)}'),
                    ))
                .toList(),
            onChanged: (v) => conta.value = v ?? conta.value,
          )),
      const SizedBox(height: 12),
      FinCampo(
        controller: valor,
        label: 'Valor',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
    ],
    onConfirmar: () => ctrl.pagarParcela(
      divida: divida,
      contaId: conta.value,
      valor: parseValorBr(valor.text),
    ),
  );
}
