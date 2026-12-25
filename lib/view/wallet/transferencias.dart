// A aba Transfs e o que se faz com uma transferência: criar, corrigir, repetir
// e excluir. As duas pernas mudam sempre juntas.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/wallet/extrato_linha.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class TransferenciasView extends StatelessWidget {
  const TransferenciasView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ExtratoController.instancia;
    return Obx(() {
      if (c.falhou) return NaoCarregou(c);
      if (c.esperando || c.mesNaTela.value == null) {
        return const Esqueleto.tela(linhas: 8, altura: 64);
      }
      final linhas = c.transferencias;
      return RefreshIndicator(
        onRefresh: c.atualizar,
        child: linhas.isEmpty
            ? ListView(
                children: [
                  NadaAqui(
                    icone: PhosphorIconsLight.arrowsLeftRight,
                    texto: 'Nenhuma transferência encontrada',
                    acao: 'Nova transferência',
                    aoAgir: () => abrirNovaTransferencia(context),
                  ),
                ],
              )
            : ListView.builder(
                key: const PageStorageKey('transferencias'),
                primary: false,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: recuoDoBotaoDeCriar),
                itemCount: linhas.length,
                itemBuilder: (_, i) {
                  final l = linhas[i];
                  final primeira = i == 0 || linhas[i - 1].dia != l.dia;
                  final ultima =
                      i == linhas.length - 1 || linhas[i + 1].dia != l.dia;
                  return Column(
                    key: ValueKey(Mudancas.instancia.chaveDe(l.t.id!)),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (primeira) CabecalhoDoDia(l.dia),
                      LinhaDoExtratoView(
                        linha: l,
                        c: c,
                        primeira: primeira,
                        ultima: ultima,
                      ),
                    ],
                  );
                },
              ),
      );
    });
  }
}

// ── Ações ──────────────────────────────────────────────────────────────────

List<LinhaMudada> _comCampos(Iterable<TransactionModel> pernas, Linha campos) => [
      for (final p in pernas)
        LinhaMudada(antes: p.toLinha(), depois: corrigida(p.toLinha(), campos)),
    ];

/// As duas pernas de uma vez: efetivar só a saída deixaria o dinheiro no ar.
void efetivarTransferencia(
    BuildContext context, ExtratoController c, LinhaDoExtrato l) {
  final hoje = DateTime.now();
  final d = l.t.date;
  // Fora do mês dela, conta no vencimento: a data da efetivação não pode levar
  // uma perna para outro mês.
  final quando = hoje.year == d.year && hoje.month == d.month ? hoje : d;
  final linhas = _comCampos(c.pernasDe(l.t), {
    'confirmation_status': 'confirmed',
    'settled_date': diaNoBanco(quando),
  });
  mudarNaHora(
    context,
    'situação',
    linhas,
    gravar: () =>
        audited('efetivar', () => TransactionRepository().gravar(linhas)),
    feito: 'Transferência efetivada',
    falhou: 'Não deu para efetivar.',
  );
}

Future<bool> _confirmar(BuildContext context,
    {required String titulo, required String texto, required String acao}) async {
  final cs = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(foregroundColor: cs.despesa),
          child: Text(acao),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<void> _excluir(
    BuildContext context, List<TransactionModel> pernas) async {
  final ok = await _confirmar(
    context,
    titulo: 'Excluir a transferência?',
    texto: 'O valor volta para a conta de origem e sai da conta de destino.',
    acao: 'Excluir',
  );
  if (!ok || !context.mounted) return;
  mudarNaHora(
    context,
    'excluir',
    [for (final p in pernas) LinhaMudada(antes: p.toLinha())],
    feito: 'Transferência excluída',
    falhou: 'Não deu para excluir.',
  );
}

Future<void> _desfazerPagamento(BuildContext context, TransactionModel t) async {
  final ok = await _confirmar(
    context,
    titulo: 'Desfazer o pagamento?',
    texto: 'O valor volta para a conta, e a fatura fica em aberto de novo.',
    acao: 'Desfazer pagamento',
  );
  if (!ok || !context.mounted) return;
  mudarNaHora(
    context,
    'excluir',
    [LinhaMudada(antes: t.toLinha())],
    // O banco desfaz a fatura junto. Regravar só a linha não a pagaria de novo.
    comDesfazer: false,
    gravar: () async {
      await TransactionRepository()
          .undoInvoicePayment(Mudancas.instancia.idNoServidor(t.id!));
      return const [null];
    },
    feito: 'Pagamento desfeito',
    falhou: 'Não deu para desfazer o pagamento.',
  );
}

/// Os detalhes de uma transferência, com o que dá para fazer com ela.
Future<void> abrirTransferenciaDetalhes(
    BuildContext tela, ExtratoController c, LinhaDoExtrato l) {
  final cs = Theme.of(tela).colorScheme;
  final t = l.t;
  final pernas = c.pernasDe(t);
  final inteira = pernas.length == 2;
  final fatura = t.source == 'invoice_payment';
  String conta(String flow) {
    final p = pernas.firstWhereOrNull((p) => p.flow == flow);
    return c.contas.porId(p?.accountId)?.nome ?? '';
  }

  return showModalBottomSheet<void>(
    context: tela,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: cs.surfaceContainerLow,
    builder: (ctx) {
      Widget dado(String rotulo, String valor) => Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimens.spaceSM),
            child: Row(
              children: [
                Text(rotulo, style: AppTypography.body(cs.onSurfaceVariant)),
                const SizedBox(width: AppDimens.spaceLG),
                Expanded(
                  child: Text(valor,
                      textAlign: TextAlign.end,
                      style: AppTypography.bodySemiBold(cs.onSurface)),
                ),
              ],
            ),
          );
      Widget acao(IconData icone, String rotulo, VoidCallback agir,
              {Color? cor}) =>
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icone, color: cor ?? cs.onSurfaceVariant),
            title: Text(rotulo,
                style: AppTypography.bodyLarge(cor ?? cs.onSurface)),
            onTap: () {
              Navigator.of(ctx).pop();
              if (tela.mounted) agir();
            },
          );

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppDimens.spaceXL, 0, AppDimens.spaceXL, AppDimens.spaceLG),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.description, style: AppTypography.heading2(cs.onSurface)),
            Text(Fmt.money(t.amount),
                style: AppTypography.amountLarge(cs.onSurface)),
            const SizedBox(height: AppDimens.spaceSM),
            if (conta('out').isNotEmpty) dado('De', conta('out')),
            if (conta('in').isNotEmpty) dado('Para', conta('in')),
            dado('Data', Fmt.fullDate(l.dia)),
            dado('Situação', l.efetivada ? 'Efetivada' : 'Pendente'),
            const SizedBox(height: AppDimens.spaceSM),
            if (!l.efetivada && !fatura)
              acao(PhosphorIconsLight.checkCircle, 'Efetivar',
                  () => efetivarTransferencia(tela, c, l)),
            if (inteira) ...[
              acao(PhosphorIconsLight.pencilSimple, 'Editar',
                  () => abrirNovaTransferencia(tela, editando: pernas)),
              acao(PhosphorIconsLight.copy, 'Duplicar',
                  () => abrirNovaTransferencia(tela, modelo: pernas)),
              acao(PhosphorIconsLight.trash, 'Excluir',
                  () => _excluir(tela, pernas),
                  cor: cs.despesa),
            ] else if (fatura)
              acao(PhosphorIconsLight.arrowUUpLeft, 'Desfazer pagamento',
                  () => _desfazerPagamento(tela, t),
                  cor: cs.despesa)
            else
              Text('Para mudar este valor, abra a meta que o recebeu.',
                  style: AppTypography.body(cs.onSurfaceVariant)),
          ],
        ),
      );
    },
  );
}

/// O cadastro. Com [editando], corrige aquelas duas pernas; com [modelo], só
/// começa preenchido por elas.
Future<void> abrirNovaTransferencia(
  BuildContext context, {
  List<TransactionModel>? editando,
  List<TransactionModel>? modelo,
}) async {
  if (AccountsMonthController.instancia.contas.length < 2) {
    CustomToast.errorToast(
        'Faltam contas', 'Cadastre outra conta para poder transferir.');
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    builder: (_) =>
        _FormDeTransferencia(tela: context, editando: editando, modelo: modelo),
  );
}

class _FormDeTransferencia extends StatefulWidget {
  /// Quem abriu: é nela que sai o aviso, depois de a folha fechar.
  final BuildContext tela;
  final List<TransactionModel>? editando;
  final List<TransactionModel>? modelo;

  const _FormDeTransferencia(
      {required this.tela, this.editando, this.modelo});

  @override
  State<_FormDeTransferencia> createState() => _FormDeTransferenciaState();
}

class _FormDeTransferenciaState extends State<_FormDeTransferencia> {
  final _contas = AccountsMonthController.instancia;
  late final _base = widget.editando ?? widget.modelo;
  late final _valor =
      TextEditingController(text: textoDeMoeda(_base?.first.amount ?? 0));

  String? _daPerna(String flow) {
    final id = _base?.firstWhereOrNull((p) => p.flow == flow)?.accountId;
    return _contas.porId(id)?.id;
  }

  late String _de = _daPerna('out') ?? _contas.contas.first.id!;
  late String _para = _daPerna('in') ??
      _contas.contas.firstWhere((c) => c.id != _de).id!;
  late DateTime _data = widget.editando?.first.date ?? DateTime.now();
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  void _salvar() {
    final valor = valorDeMoeda(_valor.text);
    final erro = valor <= 0
        ? 'Digite quanto quer transferir.'
        : _de == _para
            ? 'Escolha duas contas diferentes.'
            : null;
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    Navigator.of(context).pop();
    if (!widget.tela.mounted) return;

    final pernas = widget.editando;
    if (pernas == null) {
      _contas.transferir(widget.tela,
          deId: _de, paraId: _para, valor: valor, data: _data);
      return;
    }
    mudarNaHora(
      widget.tela,
      'corrigir',
      [
        for (final p in pernas)
          LinhaMudada(
            antes: p.toLinha(),
            depois: corrigida(p.toLinha(), {
              'amount': valor,
              'account_id': p.flow == 'in' ? _para : _de,
              'date': diaNoBanco(_data),
              if (p.dueDate != null) 'due_date': diaNoBanco(_data),
              if (p.settledDate != null) 'settled_date': diaNoBanco(_data),
            }),
          ),
      ],
      feito: 'Transferência alterada',
      falhou: 'Não deu para alterar a transferência.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget conta(String rotulo, String atual, ValueChanged<String> mudou) =>
        DropdownButtonFormField<String>(
          initialValue: atual,
          isExpanded: true,
          decoration: InputDecoration(labelText: rotulo),
          style: AppTypography.bodyLarge(cs.onSurface),
          dropdownColor: cs.surfaceContainerLow,
          items: [
            for (final c in _contas.contas)
              DropdownMenuItem(
                value: c.id,
                child: Text(c.nome, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            mudou(v!);
            _erro = null;
          }),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppDimens.spaceXL, 0, AppDimens.spaceXL, AppDimens.spaceLG),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                widget.editando == null
                    ? 'Nova transferência'
                    : 'Editar transferência',
                style: AppTypography.heading2(cs.onSurface)),
            const SizedBox(height: AppDimens.spaceXS),
            Text('Não é receita nem despesa: o dinheiro só muda de conta.',
                style: AppTypography.body(cs.onSurfaceVariant)),
            const SizedBox(height: AppDimens.spaceLG),
            CampoDeMoeda(
              controller: _valor,
              aceitaNegativo: false,
              alinhamento: TextAlign.start,
              semanticaLabel: 'Valor da transferência',
              corDoCursor: cs.primary,
              estilo: AppTypography.amountLarge(cs.onSurface),
              onChanged: (_) {
                if (_erro != null) setState(() => _erro = null);
              },
            ),
            const SizedBox(height: AppDimens.spaceLG),
            conta('De', _de, (v) => _de = v),
            const SizedBox(height: AppDimens.spaceMD),
            conta('Para', _para, (v) => _para = v),
            const SizedBox(height: AppDimens.spaceSM),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(PhosphorIconsLight.calendarBlank,
                  color: cs.onSurfaceVariant),
              title: Text(Fmt.fullDate(_data),
                  style: AppTypography.bodyLarge(cs.onSurface)),
              onTap: () async {
                final hoje = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  initialDate: _data,
                  firstDate: DateTime(hoje.year - 3),
                  lastDate: DateTime(hoje.year + 3, 12, 31),
                );
                if (d != null && mounted) setState(() => _data = d);
              },
            ),
            if (_erro case final erro?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimens.spaceSM),
                child: Semantics(
                  liveRegion: true,
                  child: Text(erro, style: AppTypography.body(cs.despesa)),
                ),
              ),
            const SizedBox(height: AppDimens.spaceSM),
            FilledButton(
              onPressed: _salvar,
              child: Text(widget.editando == null ? 'Transferir' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}
