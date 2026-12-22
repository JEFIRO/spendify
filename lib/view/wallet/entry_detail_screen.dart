// A tela de Detalhes de uma movimentação.
//
// Ela relê a linha do banco ao abrir e depois de cada ação: a tela de lista
// pode estar mostrando um retrato velho, e aqui o cliente mexe em coisas que
// mudam o mês da linha. O switch "Pendente" chama a mesma função de efetivar
// das outras duas telas, diálogo incluso.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/view/wallet/entry_menu.dart';
import 'package:spendify/view/wallet/new_entry_sheets.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/cards/card_detail_screen.dart';

const _fundo = Color(0xFF0A0A0A);
const _card = Color(0xFF161616);
const _cinzaIcone = Color(0xFFB0B0B0);
const _cinzaTexto = Color(0xFF9A9A9A);
const _linha = Color(0x14FFFFFF);
const _azul = Color(0xFF4DA3FF);
const _verde = Color(0xFF81C995);
const _coral = Color(0xFFE57373);

class EntryDetailScreen extends StatefulWidget {
  final String id;
  final TransactionType tipo;

  const EntryDetailScreen({super.key, required this.id, required this.tipo});

  @override
  State<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends State<EntryDetailScreen> {
  final _repo = TransactionRepository();
  late final AccountsController _contas;

  TransactionModel? _t;
  List<TransactionModel> _serie = const [];
  var _carregando = true;
  var _mudou = false;
  VoidCallback? _desfazerDeBaixo;

  @override
  void initState() {
    super.initState();
    _contas = Get.isRegistered<AccountsController>()
        ? Get.find<AccountsController>()
        : Get.put(AccountsController());
    _desfazerDeBaixo = assumirDesfazer(() {
      _mudou = true;
      if (_t != null) _carregar(_t!.id!);
    });
    _carregar(widget.id);
  }

  @override
  void dispose() {
    aoDesfazerEfetivacao = _desfazerDeBaixo;
    super.dispose();
  }

  Future<void> _carregar(String id) async {
    setState(() => _carregando = true);
    try {
      final t = await _repo.byId(id);
      final serie = t?.recurrenceId == null
          ? <TransactionModel>[]
          : await _repo.daSerie(t!.recurrenceId!);
      if (!mounted) return;
      // Estava aberta e sumiu: acabou de ser excluída, pela lixeira ou pelo
      // menu. Não sobra o que mostrar, então volta para quem abriu.
      if (t == null && _t?.id == id) {
        Get.back<bool>(result: true);
        return;
      }
      setState(() {
        _t = t;
        _serie = serie;
        _carregando = false;
      });
    } catch (e) {
      debugPrint('EntryDetailScreen: $e');
      if (mounted) setState(() => _carregando = false);
    }
  }

  AccountModel? get _conta => _contas.contas
      .firstWhereOrNull((a) => a.id == _t?.accountId);

  CardModel? get _cartao => CardsController.instancia.porId(_t?.cardId);

  String get _nomeDaConta {
    if (_t?.cardId != null) return _cartao?.name ?? 'Cartão removido';
    final id = _t?.accountId;
    if (id == null) return 'Sem conta';
    return _contas.contas.firstWhereOrNull((a) => a.id == id)?.name ??
        'Conta removida';
  }

  Situacao get _situacao => situacaoDe(
        confirmada: _t!.confirmationStatus == 'confirmed',
        vencimento: _t!.dueDate ?? _t!.date,
        hoje: DateTime.now(),
      );

  // ── Ações ────────────────────────────────────────────────────────────────

  Future<void> _trocarPendencia(bool paraEfetivada) async {
    final t = _t!;
    if (paraEfetivada) {
      final nova = await efetivar(context, t: t, tipo: widget.tipo);
      if (nova != null) {
        _mudou = true;
        // No modo "mover" a linha é outra: seguimos a nova.
        await _carregar(nova.id!);
      }
    } else {
      final volta = await voltarParaPendente(context, t: t, tipo: widget.tipo);
      if (volta != null) {
        _mudou = true;
        await _carregar(volta.id!);
      }
    }
  }

  Future<void> _alternar(String coluna, bool valor) async {
    try {
      await _repo.marcar(_t!.id!, {coluna: valor});
      _mudou = true;
      await _carregar(_t!.id!);
    } catch (e) {
      debugPrint('alternar $coluna: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não deu para salvar essa mudança.'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  /// O lápis do topo abre a tela inteira; o laço ao lado da descrição
  /// continua servindo para a correção rápida de uma palavra.
  Future<void> _editar() async {
    final t = _t;
    if (t == null) return;
    if (await abrirEdicao(context, t, widget.tipo)) {
      _mudou = true;
      await _carregar(t.id!);
    }
  }

  Future<void> _editarDescricao() async {
    final ctrl = TextEditingController(text: _t!.description);
    final novo = await abrirSheet<String>(
      context,
      titulo: 'Descrição',
      construir: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 18),
              cursorColor: widget.tipo.destaque,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                filled: false,
                border:
                    UnderlineInputBorder(borderSide: BorderSide(color: _linha)),
                enabledBorder:
                    UnderlineInputBorder(borderSide: BorderSide(color: _linha)),
              ),
              onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: widget.tipo.destaque,
                foregroundColor: _fundo,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (novo == null || novo.isEmpty || novo == _t!.description) return;
    await _repo.adjust(id: _t!.id!, description: novo);
    _mudou = true;
    await _carregar(_t!.id!);
  }

  /// As setas do seletor andam pelas ocorrências da série, não pelos meses
  /// do calendário: fora de uma série não há para onde ir.
  TransactionModel? _vizinha(int passo) {
    if (_serie.length < 2) return null;
    final i = _serie.indexWhere((o) => o.id == _t!.id);
    if (i < 0) return null;
    final alvo = i + passo;
    if (alvo < 0 || alvo >= _serie.length) return null;
    return _serie[alvo];
  }

  // ── Tela ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (_, __) {},
      child: Scaffold(
        backgroundColor: _fundo,
        appBar: AppBar(
          backgroundColor: _fundo,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(PhosphorIconsLight.arrowLeft, color: Colors.white),
            tooltip: 'Voltar',
            onPressed: () => Get.back<bool>(result: _mudou),
          ),
          title: const Text('Detalhes',
              style: TextStyle(color: Colors.white, fontSize: 20)),
          actions: _t == null
              ? null
              : [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Material(
                      color: widget.tipo.destaque,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _editar,
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(PhosphorIconsLight.pencilSimple,
                              color: _fundo, size: 20),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(PhosphorIconsLight.trash,
                        color: Colors.white),
                    tooltip: 'Excluir',
                    onPressed: () async {
                      await abrirMenuDoLancamento(
                        context,
                        onde: const Offset(0, 0),
                        t: _t!,
                        tipo: widget.tipo,
                        soExcluir: true,
                      );
                      _mudou = true;
                      if (mounted) await _carregar(_t!.id!);
                    },
                  ),
                  Builder(
                    builder: (ctx) => IconButton(
                      icon: const Icon(Icons.more_vert, color: Colors.white),
                      tooltip: 'Mais opções',
                      onPressed: () async {
                        final caixa = ctx.findRenderObject() as RenderBox?;
                        await abrirMenuDoLancamento(
                          context,
                          onde:
                              caixa?.localToGlobal(Offset.zero) ?? Offset.zero,
                          t: _t!,
                          tipo: widget.tipo,
                        );
                        _mudou = true;
                        if (mounted) await _carregar(_t!.id!);
                      },
                    ),
                  ),
                ],
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : _t == null
                ? const Center(
                    child: Text('Movimentação não encontrada',
                        style: TextStyle(color: _cinzaTexto)),
                  )
                : _corpo(),
      ),
    );
  }

  Widget _corpo() {
    final t = _t!;
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final vencimento = t.dueDate ?? t.date;
    final atraso = diasDeAtraso(vencimento: vencimento, hoje: DateTime.now());
    final anterior = _vizinha(-1);
    final proxima = _vizinha(1);

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _seletorDeOcorrencia(vencimento, anterior, proxima),
        _Cartao(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.description,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, height: 1.3),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(PhosphorIconsLight.pencilSimple,
                        color: _cinzaIcone, size: 18),
                    tooltip: 'Editar descrição',
                    onPressed: _editarDescricao,
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: widget.tipo.destaque,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                moeda.format(t.amount),
                style: TextStyle(
                  color: widget.tipo.destaque,
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        _Secao(titulo: 'Detalhes', filhos: [
          _Linha(
            icone: t.cardId == null
                ? PhosphorIconsLight.bank
                : PhosphorIconsLight.creditCard,
            selo: _conta == null
                ? null
                : SeloDaConta(conta: _conta!, tamanho: 24),
            rotulo: t.cardId == null ? 'Conta' : 'Cartão',
            valor: _nomeDaConta,
            comChevron: true,
            aoTocar: () => t.cardId == null
                ? Get.toNamed<void>('/accounts')
                : Get.to<void>(() => CartaoDetalhesScreen(cartaoId: t.cardId!)),
          ),
          _Linha(
            icone: PhosphorIconsLight.flag,
            rotulo: 'Situação',
            valor: _situacao.rotulo,
            corDoValor: switch (_situacao) {
              Situacao.atrasada => _coral,
              Situacao.efetivada => _verde,
              Situacao.pendente => Colors.white,
            },
          ),
          _Linha(
            icone: PhosphorIconsLight.repeat,
            rotulo: 'Recorrência',
            valor: t.ehFixa
                ? 'Fixa mensal'
                : t.installmentsTotal != null
                    ? 'Parcelada ${t.installmentNumber}/${t.installmentsTotal}'
                    : 'Não recorrente',
          ),
        ]),
        _Secao(titulo: 'Datas', filhos: [
          _Linha(
            icone: PhosphorIconsLight.calendarPlus,
            rotulo: 'Data lançamento',
            valor: t.createdAt == null
                ? '—'
                : DateFormat('dd/MM/yyyy HH:mm').format(t.createdAt!),
          ),
          _Linha(
            icone: PhosphorIconsLight.calendarBlank,
            rotulo: t.cardId == null ? 'Data vencimento' : 'Data da compra',
            valor: DateFormat('dd/MM/yyyy').format(vencimento),
          ),
          if (_situacao == Situacao.atrasada)
            _Linha(
              icone: PhosphorIconsLight.warningCircle,
              rotulo: 'Dias de atraso',
              valor: '$atraso',
              corDoValor: _coral,
            ),
          if (t.settledDate != null)
            _Linha(
              icone: PhosphorIconsLight.calendarCheck,
              rotulo: 'Data efetivação',
              valor: DateFormat('dd/MM/yyyy').format(t.settledDate!),
              corDoValor: _verde,
            ),
        ]),
        _Secao(titulo: 'Mais informações', filhos: [
          _SimNao(
            rotulo: 'Considerar nas estatísticas?',
            valor: t.countInStats,
            aoTrocar: (v) => _alternar('count_in_stats', v),
          ),
          _SimNao(
            rotulo: 'Efetivar automaticamente quando vencer?',
            valor: t.autoSettle,
            // "Não" em vermelho: é o único destes que muda o que o app faz
            // sozinho com o dinheiro do cliente.
            vermelhoQuandoNao: true,
            aoTrocar: (v) => _alternar('auto_settle', v),
          ),
          _SimNao(
            rotulo: 'Somado ao total?',
            valor: t.countInTotal,
            aoTrocar: (v) => _alternar('count_in_total', v),
          ),
          _SimNao(
            rotulo: 'Considerar nos orçamentos?',
            valor: t.countInBudget,
            aoTrocar: (v) => _alternar('count_in_budget', v),
          ),
          _SimNao(
            rotulo: 'Considerar na economia mensal?',
            valor: t.countInSavings,
            aoTrocar: (v) => _alternar('count_in_savings', v),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
            child: Row(
              children: [
                const Text('Categoria',
                    style: TextStyle(color: _cinzaTexto, fontSize: 13)),
                const Spacer(),
                _Chip(rotulo: t.category, cor: _azul),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
            child: Row(
              children: [
                const Text('Subcategoria',
                    style: TextStyle(color: _cinzaTexto, fontSize: 13)),
                const Spacer(),
                _Chip(rotulo: t.subcategory ?? 'Outros', cor: _verde),
              ],
            ),
          ),
          _Linha(
            icone: PhosphorIconsLight.note,
            rotulo: 'Observações',
            valor: (t.notes?.trim().isEmpty ?? true) ? 'Nenhuma' : t.notes!,
          ),
        ]),
        _cartaoDePendencia(t),
        if (_serie.length > 1) _cartaoDeHistorico(moeda),
      ],
    );
  }

  Widget _seletorDeOcorrencia(DateTime vencimento, TransactionModel? anterior,
      TransactionModel? proxima) {
    final nome = DateFormat.MMMM('pt_BR').format(vencimento);
    final titulo = '${nome[0].toUpperCase()}${nome.substring(1)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(PhosphorIconsLight.caretLeft),
            color: anterior == null ? const Color(0xFF3A3A3A) : Colors.white,
            tooltip: 'Ocorrência anterior',
            onPressed: anterior == null ? null : () => _carregar(anterior.id!),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 140),
            alignment: Alignment.center,
            padding: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: widget.tipo.destaque, width: 2)),
            ),
            child: Text(titulo,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600)),
          ),
          IconButton(
            icon: const Icon(PhosphorIconsLight.caretRight),
            color: proxima == null ? const Color(0xFF3A3A3A) : Colors.white,
            tooltip: 'Próxima ocorrência',
            onPressed: proxima == null ? null : () => _carregar(proxima.id!),
          ),
        ],
      ),
    );
  }

  Widget _cartaoDePendencia(TransactionModel t) {
    final efetivada = _situacao == Situacao.efetivada;
    return _Cartao(
      child: Row(
        children: [
          Icon(
            efetivada
                ? PhosphorIconsLight.checkCircle
                : PhosphorIconsLight.clock,
            color: efetivada ? _verde : _cinzaIcone,
            size: 24,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              efetivada ? 'Efetivada' : 'Pendente',
              style: const TextStyle(color: Colors.white, fontSize: 17),
            ),
          ),
          Semantics(
            label: efetivada
                ? 'Voltar ${widget.tipo.artigoSubstantivo} para pendente'
                : 'Marcar ${widget.tipo.artigoSubstantivo} como efetivada',
            child: Switch(
              value: efetivada,
              activeThumbColor: widget.tipo.destaque,
              onChanged: _trocarPendencia,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoDeHistorico(NumberFormat moeda) {
    final total = _serie.fold<double>(0, (acc, o) => acc + o.amount);
    return _Cartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Histórico',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            '${_serie.length} ocorrências · ${moeda.format(total)} no total',
            style: const TextStyle(color: _cinzaTexto, fontSize: 13),
          ),
          const SizedBox(height: 8),
          for (final o in _serie.reversed.take(12))
            InkWell(
              onTap: o.id == _t!.id ? null : () => _carregar(o.id!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      switch (situacaoDe(
                        confirmada: o.confirmationStatus == 'confirmed',
                        vencimento: o.dueDate ?? o.date,
                        hoje: DateTime.now(),
                      )) {
                        Situacao.efetivada => Icons.check_circle,
                        Situacao.atrasada => Icons.event_busy,
                        Situacao.pendente => Icons.schedule,
                      },
                      size: 18,
                      color: switch (situacaoDe(
                        confirmada: o.confirmationStatus == 'confirmed',
                        vencimento: o.dueDate ?? o.date,
                        hoje: DateTime.now(),
                      )) {
                        Situacao.efetivada => _verde,
                        Situacao.atrasada => _coral,
                        Situacao.pendente => _cinzaIcone,
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        DateFormat('MMMM yyyy', 'pt_BR')
                            .format(o.dueDate ?? o.date),
                        style: TextStyle(
                          color: o.id == _t!.id ? Colors.white : _cinzaTexto,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Text(
                      moeda.format(o.amount),
                      style: const TextStyle(
                        color: _cinzaTexto,
                        fontSize: 14,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Peças ──────────────────────────────────────────────────────────────────

class _Cartao extends StatelessWidget {
  final Widget child;
  const _Cartao({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(24),
        ),
        child: child,
      );
}

class _Secao extends StatelessWidget {
  final String titulo;
  final List<Widget> filhos;
  const _Secao({required this.titulo, required this.filhos});

  @override
  Widget build(BuildContext context) => _Cartao(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 4),
              child: Text(titulo,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ),
            ...filhos,
          ],
        ),
      );
}

class _Linha extends StatelessWidget {
  final IconData icone;

  /// Entra no lugar do ícone — a logo da conta.
  final Widget? selo;
  final String rotulo;
  final String valor;
  final Color? corDoValor;
  final bool comChevron;
  final VoidCallback? aoTocar;

  const _Linha({
    required this.icone,
    this.selo,
    required this.rotulo,
    required this.valor,
    this.corDoValor,
    this.comChevron = false,
    this.aoTocar,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: aoTocar,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              selo ?? Icon(icone, color: _cinzaIcone, size: 20),
              SizedBox(width: selo == null ? 14 : 10),
              Expanded(
                flex: 4,
                child: Text(rotulo,
                    style: const TextStyle(color: _cinzaTexto, fontSize: 14)),
              ),
              const SizedBox(width: 8),
              // Expanded, e não Flexible: com Flexible o valor curto parava
              // no meio da linha em vez de encostar na direita.
              Expanded(
                flex: 5,
                child: Text(
                  valor,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      color: corDoValor ?? Colors.white, fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (comChevron)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(PhosphorIconsLight.caretRight,
                      color: _cinzaIcone, size: 16),
                ),
            ],
          ),
        ),
      );
}

/// Pergunta de Sim/Não. Toca para trocar — sem switch, porque são cinco
/// seguidas e cinco switches viram uma parede de botões.
class _SimNao extends StatelessWidget {
  final String rotulo;
  final bool valor;
  final bool vermelhoQuandoNao;
  final ValueChanged<bool> aoTrocar;

  const _SimNao({
    required this.rotulo,
    required this.valor,
    required this.aoTrocar,
    this.vermelhoQuandoNao = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => aoTrocar(!valor),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(rotulo,
                    style: const TextStyle(
                        color: _cinzaTexto, fontSize: 14, height: 1.35)),
              ),
              const SizedBox(width: 12),
              Text(
                valor ? 'Sim' : 'Não',
                style: TextStyle(
                  color: !valor && vermelhoQuandoNao ? _coral : Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
}

class _Chip extends StatelessWidget {
  final String rotulo;
  final Color cor;
  const _Chip({required this.rotulo, required this.cor});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(rotulo, style: TextStyle(color: cor, fontSize: 13)),
            Icon(PhosphorIconsLight.caretRight, color: cor, size: 13),
          ],
        ),
      );
}
