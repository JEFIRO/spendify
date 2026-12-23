// Contas do cliente, com saldo derivado do ledger.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:spendify/view/accounts/account_label.dart';

String nomeDoTipoDeConta(AccountKind k) => switch (k) {
      AccountKind.checking => 'Conta corrente',
      AccountKind.savings => 'Poupança',
      AccountKind.cash => 'Dinheiro',
      AccountKind.investment => 'Investimento',
      AccountKind.other => 'Outra',
    };

IconData iconeDoTipoDeConta(AccountKind k) => switch (k) {
      AccountKind.checking => PhosphorIconsLight.bank,
      AccountKind.savings => PhosphorIconsLight.piggyBank,
      AccountKind.cash => PhosphorIconsLight.money,
      AccountKind.investment => PhosphorIconsLight.chartLineUp,
      AccountKind.other => PhosphorIconsLight.wallet,
    };

class AccountsScreen extends StatefulWidget {
  /// Abre a folha de transferência assim que as contas carregam. É como o
  /// item "Transferência" do menu do "+" chega aqui.
  final bool abrirTransferencia;

  const AccountsScreen({super.key, this.abrirTransferencia = false});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  late final AccountsController ctrl = Get.put(AccountsController());

  @override
  void initState() {
    super.initState();
    if (!widget.abrirTransferencia) return;
    // Espera o carregamento: a folha precisa de pelo menos duas contas.
    once<bool>(ctrl.carregando, (_) {
      if (!mounted) return;
      final cores = FinCores(Theme.of(context).brightness == Brightness.dark);
      if (ctrl.contas.length >= 2) {
        _folhaDeTransferencia(context, ctrl, cores);
      } else {
        CustomToast.errorToast(
          'Faltam contas',
          'Cadastre duas contas para poder transferir.',
        );
      }
    }, condition: () => !ctrl.carregando.value);
  }

  @override
  Widget build(BuildContext context) {
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Contas',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
        actions: [
          Obx(() => ctrl.contas.length < 2
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Transferir entre contas',
                  icon: Icon(PhosphorIconsLight.arrowsLeftRight,
                      size: 21, color: cores.texto),
                  onPressed: () => _folhaDeTransferencia(context, ctrl, cores),
                )),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColor.primary,
        onPressed: () => _folhaDeConta(context, ctrl, cores),
        icon: const Icon(PhosphorIconsLight.plus, color: Colors.white, size: 19),
        label: const Text('Nova conta',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 96);
        }
        if (ctrl.contas.isEmpty) {
          return FinCartaoVazio(
            emoji: '🏦',
            texto: 'Nenhuma conta ainda.\nCadastre onde o seu dinheiro fica.',
            cores: cores,
          );
        }
        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            children: [
              _Total(total: ctrl.saldoTotal, cores: cores),
              const SizedBox(height: 18),
              ...ctrl.contas.map((c) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LinhaDeConta(
                      conta: c,
                      cores: cores,
                      onArquivar: () => _confirmarArquivamento(context, ctrl, c, cores),
                    ),
                  )),
            ],
          ),
        );
      }),
    );
  }
}

class _Total extends StatelessWidget {
  final double total;
  final FinCores cores;
  const _Total({required this.total, required this.cores});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColor.primaryExtraSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColor.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Saldo consolidado',
              style: TextStyle(color: cores.apagado, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            Fmt.money(total),
            style: TextStyle(
              color: cores.texto,
              fontSize: 27,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text('Somado a partir das movimentações, não digitado',
              style: TextStyle(color: cores.apagado, fontSize: 12)),
        ],
      ),
    );
  }
}

class _LinhaDeConta extends StatelessWidget {
  final AccountModel conta;
  final FinCores cores;
  final VoidCallback onArquivar;

  const _LinhaDeConta({
    required this.conta,
    required this.cores,
    required this.onArquivar,
  });

  @override
  Widget build(BuildContext context) {
    final saldo = conta.balance ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cores.borda),
      ),
      child: Row(
        children: [
          // O mesmo avatar do módulo Contas: sem ele esta lista mostrava um
          // ícone igual para todas, e a logo escolhida pelo usuário só
          // aparecia lá.
          SeloDaConta(conta: conta, tamanho: 42, quadrado: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(conta.name,
                    style: TextStyle(
                        color: cores.texto,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(nomeDoTipoDeConta(conta.kind),
                    style: TextStyle(color: cores.apagado, fontSize: 13)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Fmt.money(saldo),
                style: TextStyle(
                  color: saldo < 0 ? AppColor.expense : cores.texto,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              InkWell(
                onTap: onArquivar,
                child: Text('Arquivar',
                    style: TextStyle(color: cores.apagado, fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── folhas ───────────────────────────────────────────────────────────────────

void _folhaDeConta(BuildContext context, AccountsController ctrl, FinCores cores) {
  final nome = TextEditingController();
  final saldo = TextEditingController();
  final tipo = AccountKind.checking.obs;

  abrirFolha(
    context,
    titulo: 'Nova conta',
    cores: cores,
    rotuloBotao: 'Criar conta',
    campos: [
      FinCampo(controller: nome, label: 'Nome (ex: Nubank)', cores: cores),
      const SizedBox(height: 12),
      Obx(() => DropdownButtonFormField<AccountKind>(
            initialValue: tipo.value,
            dropdownColor: cores.elevado,
            decoration: InputDecoration(
              labelText: 'Tipo',
              labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
              filled: true,
              fillColor: cores.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: AccountKind.values
                .map((k) => DropdownMenuItem(
                      value: k,
                      child: Text(nomeDoTipoDeConta(k)),
                    ))
                .toList(),
            onChanged: (v) => tipo.value = v ?? AccountKind.checking,
          )),
      const SizedBox(height: 12),
      FinCampo(
        controller: saldo,
        label: 'Saldo de hoje',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
    ],
    onConfirmar: () => ctrl.criar(
      nome: nome.text,
      tipo: tipo.value,
      saldoInicial: parseValorBr(saldo.text),
    ),
  );
}

void _folhaDeTransferencia(
    BuildContext context, AccountsController ctrl, FinCores cores) {
  final valor = TextEditingController();
  final de = ctrl.contas.first.id!.obs;
  final para = ctrl.contas[1].id!.obs;

  InputDecoration deco(String label) => InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
        filled: true,
        fillColor: cores.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cores.borda),
        ),
      );

  abrirFolha(
    context,
    titulo: 'Transferir entre contas',
    cores: cores,
    rotuloBotao: 'Transferir',
    campos: [
      Text(
        'Transferência não é receita nem despesa: ela só move o dinheiro '
        'de lugar, e o total continua o mesmo.',
        style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 14),
      Obx(() => DropdownButtonFormField<String>(
            initialValue: de.value,
            dropdownColor: cores.elevado,
            decoration: deco('De'),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: ctrl.contas
                .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                .toList(),
            onChanged: (v) => de.value = v ?? de.value,
          )),
      const SizedBox(height: 12),
      Obx(() => DropdownButtonFormField<String>(
            initialValue: para.value,
            dropdownColor: cores.elevado,
            decoration: deco('Para'),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: ctrl.contas
                .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                .toList(),
            onChanged: (v) => para.value = v ?? para.value,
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
    onConfirmar: () => AccountsMonthController.instancia.transferir(
      context,
      deId: de.value,
      paraId: para.value,
      valor: parseValorBr(valor.text),
      data: DateTime.now(),
    ),
  );
}

void _confirmarArquivamento(BuildContext context, AccountsController ctrl,
    AccountModel conta, FinCores cores) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cores.elevado,
      title: Text('Arquivar ${conta.name}?',
          style: TextStyle(color: cores.texto, fontSize: 18)),
      content: Text(
        'A conta sai da lista, mas as movimentações dela continuam no '
        'histórico. Nada é apagado.',
        style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            ctrl.arquivar(conta);
          },
          child: const Text('Arquivar',
              style: TextStyle(color: AppColor.primary, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}
