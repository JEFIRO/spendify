// Cartões e faturas.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';

String rotuloDaFatura(InvoiceStatus s) => switch (s) {
      InvoiceStatus.open => 'Aberta',
      InvoiceStatus.closed => 'Fechada',
      InvoiceStatus.paid => 'Paga',
    };

Color corDaFatura(InvoiceStatus s) => switch (s) {
      InvoiceStatus.open => AppColor.warning,
      InvoiceStatus.closed => AppColor.expense,
      InvoiceStatus.paid => AppColor.income,
    };

class CardsScreen extends StatelessWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(CardsController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Cartões',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColor.primary,
        onPressed: () => _folhaDeCartao(context, ctrl, cores),
        icon:
            const Icon(PhosphorIconsLight.plus, color: Colors.white, size: 19),
        label: const Text('Novo cartão',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.carregando.value && ctrl.cartoes.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (ctrl.cartoes.isEmpty) {
          return FinCartaoVazio(
            emoji: '💳',
            texto: 'Nenhum cartão ainda.\nO dia do fechamento é o que põe a '
                'compra na fatura certa.',
            cores: cores,
          );
        }
        return RefreshIndicator(
          onRefresh: ctrl.carregar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            children: ctrl.cartoes
                .map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _CartaoResumo(cartao: c, ctrl: ctrl, cores: cores),
                    ))
                .toList(),
          ),
        );
      }),
    );
  }
}

class _CartaoResumo extends StatelessWidget {
  final CardModel cartao;
  final CardsController ctrl;
  final FinCores cores;

  const _CartaoResumo({
    required this.cartao,
    required this.ctrl,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) {
    final atual = ctrl.faturaAtualDe(cartao.id ?? '');

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Get.to(() => InvoicesScreen(cartao: cartao)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cores.borda),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColor.primaryExtraSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(PhosphorIconsLight.creditCard,
                      size: 21, color: AppColor.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cartao.name,
                          style: TextStyle(
                              color: cores.texto,
                              fontSize: 16,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        'Fecha dia ${cartao.closingDay} · vence dia ${cartao.dueDay}',
                        style: TextStyle(color: cores.apagado, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(PhosphorIconsLight.caretRight,
                    size: 18, color: cores.apagado),
              ],
            ),
            const SizedBox(height: 14),
            Divider(color: cores.borda, height: 1),
            const SizedBox(height: 14),
            if (atual == null)
              Text('Nenhuma fatura em aberto',
                  style: TextStyle(color: cores.apagado, fontSize: 13))
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Fatura de ${Fmt.monthName(atual.referenceMonth)}',
                            style:
                                TextStyle(color: cores.apagado, fontSize: 12)),
                        const SizedBox(height: 3),
                        Text(
                          Fmt.money(atual.total),
                          style: TextStyle(
                            color: cores.texto,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _Etiqueta(status: atual.status),
                ],
              ),
            if (cartao.creditLimit != null) ...[
              const SizedBox(height: 10),
              _BarraDeLimite(
                usado: atual?.total ?? 0,
                limite: cartao.creditLimit!,
                cores: cores,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  final InvoiceStatus status;
  const _Etiqueta({required this.status});

  @override
  Widget build(BuildContext context) {
    final cor = corDaFatura(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        rotuloDaFatura(status),
        style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _BarraDeLimite extends StatelessWidget {
  final double usado;
  final double limite;
  final FinCores cores;

  const _BarraDeLimite({
    required this.usado,
    required this.limite,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) {
    final fracao = limite <= 0 ? 0.0 : (usado / limite).clamp(0.0, 1.0);
    final apertado = fracao >= 0.8;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: fracao,
            minHeight: 6,
            backgroundColor: cores.borda,
            valueColor: AlwaysStoppedAnimation(
                apertado ? AppColor.expense : AppColor.primary),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${Fmt.money(usado)} de ${Fmt.money(limite)} · '
          'resta ${Fmt.money(limite - usado)}',
          style: TextStyle(color: cores.apagado, fontSize: 12),
        ),
      ],
    );
  }
}

// ── faturas de um cartão ─────────────────────────────────────────────────────

class InvoicesScreen extends StatelessWidget {
  final CardModel cartao;
  const InvoicesScreen({super.key, required this.cartao});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<CardsController>();
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text(cartao.name,
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        final lista = ctrl.faturasDe(cartao.id ?? '');
        if (lista.isEmpty) {
          return FinCartaoVazio(
            emoji: '🧾',
            texto: 'Nenhuma fatura ainda.\nEla nasce na primeira compra '
                'lançada neste cartão.',
            cores: cores,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: lista
              .map((f) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LinhaDeFatura(fatura: f, cores: cores),
                  ))
              .toList(),
        );
      }),
    );
  }
}

class _LinhaDeFatura extends StatelessWidget {
  final CardInvoiceModel fatura;
  final FinCores cores;
  const _LinhaDeFatura({required this.fatura, required this.cores});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Get.to(() => InvoiceDetailScreen(fatura: fatura)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cores.borda),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Fmt.fullMonthYear(fatura.referenceMonth),
                    style: TextStyle(
                        color: cores.texto,
                        fontSize: 15,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text('Vence em ${Fmt.dayMonthYear(fatura.dueDate)}',
                      style: TextStyle(color: cores.apagado, fontSize: 13)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Fmt.money(fatura.total),
                  style: TextStyle(
                      color: cores.texto,
                      fontSize: 15,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                _Etiqueta(status: fatura.status),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── detalhe da fatura ────────────────────────────────────────────────────────

class InvoiceDetailScreen extends StatefulWidget {
  final CardInvoiceModel fatura;
  const InvoiceDetailScreen({super.key, required this.fatura});

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  final ctrl = Get.find<CardsController>();

  @override
  void initState() {
    super.initState();
    ctrl.abrirFatura(widget.fatura);
  }

  @override
  Widget build(BuildContext context) {
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Obx(() {
      // Lê a fatura viva da lista do controller, não a cópia que veio pelo
      // construtor: depois de pagar, a cópia continuaria dizendo "aberta" e
      // o botão de pagar seguiria na tela, convidando a pagar de novo.
      final f =
          ctrl.faturas.firstWhereOrNull((x) => x.id == widget.fatura.id) ??
              widget.fatura;
      final paga = f.status == InvoiceStatus.paid;

      return Scaffold(
        backgroundColor: cores.fundo,
        appBar: AppBar(
          backgroundColor: cores.fundo,
          elevation: 0,
          title: Text(
            Fmt.fullMonthYear(f.referenceMonth),
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
        bottomNavigationBar: paga || f.total <= 0
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: ctrl.contas.isEmpty
                          ? null
                          : () => _folhaDePagamento(context, ctrl, f, cores),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColor.primary,
                        disabledBackgroundColor:
                            AppColor.primary.withValues(alpha: 0.4),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: Text(
                        ctrl.contas.isEmpty
                            ? 'Cadastre uma conta para pagar'
                            : 'Pagar fatura',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cores.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cores.borda),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Total da fatura',
                          style: TextStyle(color: cores.apagado, fontSize: 13)),
                      const Spacer(),
                      _Etiqueta(status: f.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Fmt.money(f.total),
                    style: TextStyle(
                      color: cores.texto,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Fecha em ${Fmt.dayMonthYear(f.closingDate)} · '
                    'vence em ${Fmt.dayMonthYear(f.dueDate)}',
                    style: TextStyle(color: cores.apagado, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Estas compras já entraram como despesa na data em que '
                    'foram feitas. Pagar a fatura move dinheiro da conta e não '
                    'conta de novo.',
                    style: TextStyle(
                        color: cores.apagado, fontSize: 12, height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Compras',
                style: TextStyle(
                    color: cores.apagado,
                    fontSize: 12,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            Obx(() {
              if (ctrl.movimentosDaFatura.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Nenhuma compra nesta fatura.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cores.apagado, fontSize: 14),
                  ),
                );
              }
              return Column(
                children: ctrl.movimentosDaFatura
                    .map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: cores.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: cores.borda),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(t.description,
                                          style: TextStyle(
                                              color: cores.texto,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${t.category} · ${Fmt.dayMonth(t.date)}',
                                        style: TextStyle(
                                            color: cores.apagado, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Fmt.money(t.amount),
                                  style: TextStyle(
                                      color: cores.texto,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ))
                    .toList(),
              );
            }),
          ],
        ),
      );
    });
  }
}

// ── folhas ───────────────────────────────────────────────────────────────────

void _folhaDeCartao(
    BuildContext context, CardsController ctrl, FinCores cores) {
  final nome = TextEditingController();
  final limite = TextEditingController();
  final fechamento = TextEditingController(text: '1');
  final vencimento = TextEditingController(text: '10');

  abrirFolha(
    context,
    titulo: 'Novo cartão',
    cores: cores,
    rotuloBotao: 'Cadastrar cartão',
    campos: [
      FinCampo(controller: nome, label: 'Nome (ex: Itaú Visa)', cores: cores),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FinCampo(
              controller: fechamento,
              label: 'Dia do fechamento',
              tipo: TextInputType.number,
              cores: cores,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FinCampo(
              controller: vencimento,
              label: 'Dia do vencimento',
              tipo: TextInputType.number,
              cores: cores,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FinCampo(
        controller: limite,
        label: 'Limite (opcional)',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
    ],
    onConfirmar: () {
      final lim = parseValorBr(limite.text);
      ctrl.criarCartao(
        nome: nome.text,
        limite: lim > 0 ? lim : null,
        fechamento: (int.tryParse(fechamento.text) ?? 1).clamp(1, 28),
        vencimento: (int.tryParse(vencimento.text) ?? 10).clamp(1, 28),
      );
    },
  );
}

void _folhaDePagamento(BuildContext context, CardsController ctrl,
    CardInvoiceModel fatura, FinCores cores) {
  // Já vem preenchido com o total: pagar a fatura inteira é o caso comum,
  // e o campo editável cobre o pagamento parcial.
  final valor = TextEditingController(
    text: fatura.total.toStringAsFixed(2).replaceAll('.', ','),
  );
  final conta = ctrl.contas.first.id!.obs;

  abrirFolha(
    context,
    titulo: 'Pagar fatura',
    cores: cores,
    rotuloBotao: 'Confirmar pagamento',
    campos: [
      Text(
        'O valor sai da conta escolhida. Não entra como despesa: as compras '
        'desta fatura já foram contadas quando aconteceram.',
        style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 14),
      Obx(() => DropdownButtonFormField<String>(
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
                      child: Text('${c.name} · ${Fmt.money(c.balance ?? 0)}'),
                    ))
                .toList(),
            onChanged: (v) => conta.value = v ?? conta.value,
          )),
      const SizedBox(height: 12),
      FinCampo(
        controller: valor,
        label: 'Valor do pagamento',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
    ],
    onConfirmar: () => ctrl.pagarFatura(
      fatura: fatura,
      contaId: conta.value,
      valor: parseValorBr(valor.text),
    ),
  );
}
