// Pagar a fatura.
//
// Pagar é transferir da conta para o cartão: o saldo da conta desce, a fatura
// abate e nenhuma despesa nasce, porque as compras já foram lançadas uma a uma.
// O que falta depois de um pagamento parcial é cobrado na fatura seguinte.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/main.dart' show scaffoldMessengerKey;
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';
import 'package:spendify/view/shared/acao_imediata.dart';

Future<void> abrirPagamentoDaFatura(BuildContext context, FaturaDoCartao f) =>
    abrirFolhaDoModulo<void>(
      context,
      esquema: Theme.of(context).colorScheme,
      rolavel: false,
      conteudo: (_) => PayInvoiceSheet(fatura: f),
    );

enum ValorDoPagamento { total, minimo, outro }

/// Quanto do mínimo ainda falta. Nulo quando não foi informado, quando já foi
/// pago ou quando ele não é menor que o total: aí o atalho não serve.
double? minimoQueFalta(FaturaDoCartao f) {
  final m = f.minimo;
  if (m == null) return null;
  final falta = m - f.pagamentos;
  return falta > 0.005 && falta < f.aPagar - 0.005 ? falta : null;
}

class PayInvoiceSheet extends StatefulWidget {
  final FaturaDoCartao fatura;
  const PayInvoiceSheet({super.key, required this.fatura});

  @override
  State<PayInvoiceSheet> createState() => _PayInvoiceSheetState();
}

class _PayInvoiceSheetState extends State<PayInvoiceSheet> {
  final ctrl = CardsController.instancia;
  final _outro = TextEditingController(text: textoDeMoeda(0));
  final _focoDoOutro = FocusNode();

  /// Um por folha aberta: tocar duas vezes é o mesmo pagamento.
  late final String _pagamentoId = ctrl.novoPagamento();
  late String? _contaId = _contaInicial();
  late DateTime _data = ctrl.hoje;
  var _opcao = ValorDoPagamento.total;

  FaturaDoCartao get f => widget.fatura;

  String? _contaInicial() {
    final contas = ctrl.contas;
    bool existe(String? id) => contas.any((c) => c.id == id);
    if (existe(f.cartao.paymentAccountId)) return f.cartao.paymentAccountId;
    return contas.isEmpty ? null : contas.first.id;
  }

  double get _valor => switch (_opcao) {
        ValorDoPagamento.total => f.aPagar,
        ValorDoPagamento.minimo => minimoQueFalta(f) ?? 0,
        ValorDoPagamento.outro => valorDeMoeda(_outro.text),
      };

  /// Por que não dá para confirmar agora. Nulo = pode.
  String? get _impedimento {
    if (_contaId == null) return 'Cadastre uma conta para pagar por ela.';
    if (_valor <= 0) return 'Informe quanto vai pagar.';
    if (_valor > f.aPagar + 0.005) {
      return 'Faltam só ${Fmt.money(f.aPagar)} nesta fatura.';
    }
    return null;
  }

  @override
  void dispose() {
    _outro.dispose();
    _focoDoOutro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final minimo = minimoQueFalta(f);
    final conta = ctrl.contaPorId(_contaId);
    final vencida = f.ciclo.vencimento.isBefore(ctrl.hoje);
    final parcial = _valor > 0 && _valor < f.aPagar - 0.005;
    final impedimento = _impedimento;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            0, 0, 0, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AlcaDaFolha(esquema: cs),
            const TituloDaFolha('Pagar fatura'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${f.cartao.name} · ${textoDoVencimento(f, ctrl.hoje)}',
                    style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
                  ),
                  if (vencida) ...[
                    const SizedBox(height: 14),
                    AvisoDeVencida(fatura: f, hoje: ctrl.hoje),
                  ],
                  const SizedBox(height: 18),
                  if (_opcao == ValorDoPagamento.outro)
                    CampoDeMoeda(
                      controller: _outro,
                      aceitaNegativo: false,
                      alinhamento: TextAlign.start,
                      semanticaLabel: 'Valor do pagamento',
                      corDoCursor: cs.primary,
                      estilo: ContasTokens.valorGrande(cs.onSurface),
                      onChanged: (_) => setState(() {}),
                    )
                  else
                    Text(Fmt.money(_valor),
                        style: ContasTokens.valorGrande(cs.onSurface)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      _opcaoDeValor(ValorDoPagamento.total, 'Total'),
                      if (minimo != null)
                        _opcaoDeValor(ValorDoPagamento.minimo, 'Mínimo'),
                      _opcaoDeValor(ValorDoPagamento.outro, 'Outro valor'),
                    ],
                  ),
                  if (parcial) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Os ${Fmt.money(f.aPagar - _valor)} que faltam passam '
                      'para a próxima fatura.',
                      style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: cs.outlineVariant),
            _LinhaDeEscolha(
              inicio: conta == null
                  ? Icon(PhosphorIconsLight.bank,
                      size: 24, color: cs.onSurfaceVariant)
                  : SeloDaConta(conta: conta, tamanho: 36),
              rotulo: 'Conta de pagamento',
              valor: conta?.name ?? 'Nenhuma conta cadastrada',
              detalhe: conta == null ? null : _textoDoSaldo(conta),
              aoTocar: ctrl.contas.isEmpty ? null : _escolherConta,
            ),
            Divider(height: 1, color: cs.outlineVariant),
            _LinhaDeEscolha(
              inicio: Icon(PhosphorIconsLight.calendarBlank,
                  size: 24, color: cs.onSurfaceVariant),
              rotulo: 'Data do pagamento',
              valor: _data == ctrl.hoje ? 'Hoje' : Fmt.date(_data),
              aoTocar: _escolherData,
            ),
            Divider(height: 1, color: cs.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                children: [
                  if (impedimento != null) ...[
                    Text(impedimento,
                        textAlign: TextAlign.center,
                        style: ContasTokens.rotuloTexto(cs.onSurfaceVariant)),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: Obx(() {
                      final salvando = ctrl.salvando.value;
                      return FilledButton(
                        style: estiloDaPilula(cs),
                        onPressed:
                            salvando || impedimento != null ? null : _pagar,
                        child:
                            Text(salvando ? 'Pagando…' : 'Confirmar pagamento'),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _opcaoDeValor(ValorDoPagamento o, String rotulo) {
    final cs = Theme.of(context).colorScheme;
    final marcada = _opcao == o;
    return ChoiceChip(
      label: Text(rotulo),
      selected: marcada,
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      labelStyle: ContasTokens.rotuloTexto(
              marcada ? cs.onPrimaryContainer : cs.onSurface)
          .copyWith(fontWeight: FontWeight.w500),
      backgroundColor: cs.surfaceContainerLow,
      selectedColor: cs.primaryContainer,
      side: BorderSide(color: marcada ? cs.primary : cs.outlineVariant),
      shape: const StadiumBorder(),
      onSelected: (_) {
        setState(() => _opcao = o);
        if (o == ValorDoPagamento.outro) return;
        FocusScope.of(context).unfocus();
      },
    );
  }

  String _textoDoSaldo(AccountModel conta) {
    final saldo = conta.balance ?? 0;
    final depois = saldo - _valor;
    return _valor > 0
        ? 'Saldo ${Fmt.money(saldo)}, fica em ${Fmt.money(depois)}'
        : 'Saldo ${Fmt.money(saldo)}';
  }

  Future<void> _escolherConta() async {
    final id = await escolherContaDoCartao(
      context,
      titulo: 'Conta de pagamento',
      contas: ctrl.contas,
      atual: _contaId,
    );
    if (id != null && mounted) setState(() => _contaId = id);
  }

  Future<void> _escolherData() async {
    final hoje = ctrl.hoje;
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(hoje.year - 2),
      lastDate: hoje,
    );
    if (d != null && mounted) setState(() => _data = soODia(d));
  }

  Future<void> _pagar() async {
    // O segundo toque chega com a folha já saindo.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final valor = _valor;
    final feito = 'Pagamento de ${Fmt.money(valor)} registrado';
    final naHora = ctrl.pagamentoNaHora(
      pagamentoId: _pagamentoId,
      fatura: f,
      contaId: _contaId!,
      valor: valor,
      data: _data,
    );
    if (naHora != null) {
      agirNaHora(
        context,
        operacao: naHora,
        feito: feito,
        falhou: 'Não foi possível pagar a fatura.',
        desfazer: () =>
            ctrl.desfazerNaHora(naHora.mudanca.linhas.single.depois!),
      );
      Navigator.of(context).pop();
      return;
    }

    // Fatura que ainda não existe no banco: a folha espera ela nascer.
    final ok = await ctrl.pagar(
      pagamentoId: _pagamentoId,
      fatura: f,
      contaId: _contaId!,
      valor: valor,
      data: _data,
    );
    if (!ok || !mounted) return;
    Navigator.of(context).pop();

    // Pelo mensageiro do app, e não pelo da tela: o cliente pode sair daqui e
    // ainda ter o "Desfazer" à mão.
    scaffoldMessengerKey.currentState
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(feito),
        duration: const Duration(seconds: 6),
        behavior: SnackBarBehavior.floating,
        persist: false,
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () => ctrl.desfazerPagamento(_pagamentoId),
        ),
      ));
  }
}

/// O aviso de fatura vencida. O PRD não prevê cálculo de juros, então o app
/// diz como registrá-los em vez de inventar um número.
class AvisoDeVencida extends StatelessWidget {
  final FaturaDoCartao fatura;
  final DateTime hoje;
  const AvisoDeVencida({super.key, required this.fatura, required this.hoje});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fundo = Color.alphaBlend(
        cs.error.withValues(alpha: 0.12), cs.surfaceContainerLow);
    final tinta = tintaLegivel(cs.error, fundo);
    final dias = diasEntre(fatura.ciclo.vencimento, hoje);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(PhosphorIconsLight.warningCircle, size: 22, color: tinta),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Venceu há $dias ${dias == 1 ? 'dia' : 'dias'}. Se o banco '
              'cobrar juros ou multa, lance como despesa deste cartão numa '
              'categoria de juros: o app não calcula sozinho.',
              style: ContasTokens.rotuloTexto(tinta),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaDeEscolha extends StatelessWidget {
  final Widget inicio;
  final String rotulo;
  final String valor;
  final String? detalhe;
  final VoidCallback? aoTocar;

  const _LinhaDeEscolha({
    required this.inicio,
    required this.rotulo,
    required this.valor,
    this.detalhe,
    this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: aoTocar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            SizedBox(width: 36, child: Center(child: inicio)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rotulo,
                      style: ContasTokens.rotuloPequeno(cs.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(valor,
                      style: ContasTokens.rotuloTexto(cs.onSurface)
                          .copyWith(fontSize: 16)),
                  if (detalhe != null)
                    Text(detalhe!,
                        style: ContasTokens.valorPequeno(cs.onSurfaceVariant)),
                ],
              ),
            ),
            if (aoTocar != null)
              Icon(Icons.keyboard_arrow_down,
                  size: 24, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
