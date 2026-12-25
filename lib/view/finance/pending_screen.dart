// A confirmar — nada aqui vale ainda.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/pending_controller.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/finance/csv_pecas.dart'
    show confirmarCsv, escolherNaFolha;
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/lista_animada.dart';
import 'package:spendify/view/shared/na_frente.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:spendify/widgets/app_navigation.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// Devolve sempre a mesma instância. O contador do Perfil observa este
/// controller; se a tela criasse outro por cima, o número do Perfil
/// continuaria preso ao antigo e pararia de atualizar.
PendingController pendingController() => Get.isRegistered<PendingController>()
    ? Get.find<PendingController>()
    : Get.put(PendingController());

/// Stateful pelo mesmo motivo de MyAdviceScreen: o controller é único, para
/// o contador do Perfil observar um só, então `onInit` roda uma vez na vida
/// do app. Sem o `initState` daqui, uma pendente criada depois — por um SMS,
/// por uma conta fixa gerada hoje — não apareceria até o app reiniciar.
class PendingScreen extends StatefulWidget {
  /// Mostra só o que veio desta importação de planilha.
  final String? lote;
  const PendingScreen({super.key, this.lote});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  @override
  void initState() {
    super.initState();
    pendingController().carregar();
  }

  @override
  Widget build(BuildContext context) => NaFrente(
        refazer: pendingController().refazer,
        child: _tela(context),
      );

  late final _lote = RxnString(widget.lote);

  /// As marcadas, pelo id. Nulo fora do modo de seleção.
  final _selecao = Rxn<Set<String>>();

  void _marcar(TransactionModel t) {
    final atual = _selecao.value ?? const <String>{};
    _selecao.value = atual.contains(t.id)
        ? ({...atual}..remove(t.id))
        : {...atual, t.id!};
  }

  List<TransactionModel> get _visiveis => pendingController().doLote(_lote.value);

  List<TransactionModel> get _marcadas {
    final marcadas = _selecao.value ?? const <String>{};
    return _visiveis.where((t) => marcadas.contains(t.id)).toList();
  }

  void _comMarcadas(void Function(List<TransactionModel>) acao) {
    final quais = _marcadas;
    if (quais.isEmpty) return;
    acao(quais);
    _selecao.value = null;
  }

  Future<void> _mudarCategoria() async {
    // Transferência não tem categoria.
    final quais = _marcadas.where((t) => !t.isTransfer).toList();
    final tipos = {for (final t in quais) t.type};
    if (tipos.length != 1) {
      CustomToast.errorToast('Um tipo por vez',
          'Marque só despesas ou só receitas para mudar a categoria.');
      return;
    }
    final List<Categoria> categorias;
    try {
      categorias = await CategoriesRepository().doTipo(tipos.single == 'income'
          ? TipoDeCategoria.receita
          : TipoDeCategoria.despesa);
    } catch (_) {
      CustomToast.errorToast('Erro', 'Não foi possível carregar.');
      return;
    }
    if (!mounted) return;
    final nova = await escolherNaFolha<String>(
      context,
      titulo: 'Categoria para ${quais.length}',
      opcoes: [for (final c in categorias) (null, c.nome, c.nome, null)],
    );
    if (nova == null || !mounted) return;
    pendingController().mudarCategoria(context, quais, nova);
    _selecao.value = null;
  }

  Future<void> _excluir() async {
    final quais = _marcadas;
    if (quais.isEmpty) return;
    final sim = await confirmarCsv(
      context,
      titulo: quais.length == 1
          ? 'Descartar 1 lançamento?'
          : 'Descartar ${quais.length} lançamentos?',
      texto: 'Eles saem desta lista. Como nunca foram confirmados, nada no seu '
          'saldo muda.',
      acao: 'Descartar',
    );
    if (!sim || !mounted) return;
    pendingController().descartarVarias(context, quais);
    _selecao.value = null;
  }

  AppBar _barra(FinCores cores) {
    final marcando = _selecao.value != null;
    final visiveis = _visiveis;
    final todas = marcando && _marcadas.length == visiveis.length;
    return AppBar(
      backgroundColor: cores.fundo,
      elevation: 0,
      leading: marcando
          ? IconButton(
              tooltip: 'Sair da seleção',
              onPressed: () => _selecao.value = null,
              icon: const PhosphorIcon(PhosphorIconsLight.x),
            )
          : null,
      title: Text(marcando ? '${_marcadas.length} marcadas' : 'A confirmar',
          style: TextStyle(
              color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      actions: [
        if (visiveis.isNotEmpty)
          TextButton(
            onPressed: () => _selecao.value = !marcando
                ? const {}
                : todas
                    ? const {}
                    : {for (final t in visiveis) t.id!},
            child: Text(
                !marcando
                    ? 'Selecionar'
                    : todas
                        ? 'Nenhuma'
                        : 'Todas',
                style: TextStyle(color: cores.texto, fontSize: 14)),
          ),
      ],
    );
  }

  Widget _tela(BuildContext context) {
    final ctrl = pendingController();
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);
    // Na gaveta, o canto de baixo à esquerda é do botão do menu.
    final esquerda =
        context.findAncestorWidgetOfExactType<DestinoHospedado>()?.gaveta ==
                null
            ? 20.0
            : 80.0;

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Obx(() => _barra(cores)),
      ),
      bottomNavigationBar: Obx(() {
        final visiveis = _visiveis;
        if (visiveis.isEmpty) return const SizedBox.shrink();
        final marcando = _selecao.value != null;
        final quantas = marcando ? _marcadas.length : visiveis.length;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(esquerda, 8, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (marcando)
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: quantas == 0 ? null : _mudarCategoria,
                        icon: const PhosphorIcon(PhosphorIconsLight.tag,
                            size: 20),
                        label: const Text('Categoria'),
                      ),
                      TextButton.icon(
                        onPressed: quantas == 0 ? null : _excluir,
                        icon: const PhosphorIcon(PhosphorIconsLight.trash,
                            size: 20),
                        label: const Text('Descartar'),
                      ),
                    ],
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: ElevatedButton(
                    onPressed: quantas == 0
                        ? null
                        : marcando
                            ? () => _comMarcadas(
                                (l) => ctrl.confirmarTodas(context, l))
                            : () => ctrl.confirmarTodas(context, visiveis),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColor.primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15)),
                    ),
                    child: Text(
                        marcando
                            ? 'Confirmar marcadas ($quantas)'
                            : 'Confirmar todas ($quantas)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 64, altura: 84);
        }
        final visiveis = _visiveis;
        final selecao = _selecao.value;
        final corpo = visiveis.isEmpty
            ? FinVazioPuxavel(
                emoji: '✅',
                texto: _lote.value != null
                    ? 'Nada desta importação está esperando.'
                    : 'Nada esperando confirmação.\n'
                        'O que o app adivinhar aparece aqui antes de valer.',
                cores: cores,
                aoPuxar: ctrl.atualizar,
              )
            : RefreshIndicator(
                onRefresh: ctrl.atualizar,
                // O aviso é o primeiro item (nulo): rola junto com os outros.
                child: ListaAnimada<TransactionModel?>(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  itens: [null, ...visiveis],
                  chave: (t) =>
                      t == null ? 'aviso' : Mudancas.instancia.chaveDe(t.id!),
                  construir: (_, t) => Padding(
                    padding: EdgeInsets.only(bottom: t == null ? 18 : 10),
                    child: t == null
                        ? _Aviso(ctrl: ctrl, cores: cores, lista: visiveis)
                        : _LinhaPendente(
                            t: t,
                            ctrl: ctrl,
                            cores: cores,
                            marcada: selecao?.contains(t.id),
                            aoMarcar: () => _marcar(t),
                          ),
                  ),
                ),
              );
        if (_lote.value == null) return corpo;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text('Só esta importação',
                      style: TextStyle(color: cores.texto, fontSize: 13)),
                  deleteButtonTooltipMessage: 'Mostrar todas',
                  onDeleted: () {
                    _lote.value = null;
                    _selecao.value = null;
                  },
                ),
              ),
            ),
            Expanded(child: corpo),
          ],
        );
      }),
    );
  }
}

class _Aviso extends StatelessWidget {
  final PendingController ctrl;
  final FinCores cores;
  final List<TransactionModel> lista;
  const _Aviso({required this.ctrl, required this.cores, required this.lista});

  @override
  Widget build(BuildContext context) {
    final semDestino = lista.where((t) => !ctrl.temDestino(t)).length;
    final saidas = PendingController.saidasDe(lista);
    final entradas = PendingController.entradasDe(lista);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColor.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColor.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${lista.length} esperando você',
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Nada disso entrou no seu saldo nem no total do mês. Só vale '
            'depois que você confirmar.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (saidas > 0)
                Expanded(
                  child: _Numero(
                    rotulo: 'Sai',
                    valor: saidas,
                    cor: AppColor.expense,
                    cores: cores,
                  ),
                ),
              if (entradas > 0)
                Expanded(
                  child: _Numero(
                    rotulo: 'Entra',
                    valor: entradas,
                    cor: AppColor.income,
                    cores: cores,
                  ),
                ),
            ],
          ),
          if (semDestino > 0) ...[
            const SizedBox(height: 10),
            Text(
              semDestino == 1
                  ? '1 delas ainda não tem conta ou cartão. Toque em Ajustar '
                      'para dizer de onde sai.'
                  : '$semDestino delas ainda não têm conta ou cartão. '
                      'Toque em Ajustar para dizer de onde saem.',
              style: const TextStyle(
                  color: AppColor.expense, fontSize: 12, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _Numero extends StatelessWidget {
  final String rotulo;
  final double valor;
  final Color cor;
  final FinCores cores;
  const _Numero({
    required this.rotulo,
    required this.valor,
    required this.cor,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: TextStyle(color: cores.apagado, fontSize: 12)),
          const SizedBox(height: 2),
          // Com letra grande o valor encolhe, em vez de partir ao meio.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(Fmt.money(valor),
                style: TextStyle(
                    color: cor, fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ],
      );
}

class _LinhaPendente extends StatelessWidget {
  final TransactionModel t;
  final PendingController ctrl;
  final FinCores cores;

  /// Nulo fora do modo de seleção.
  final bool? marcada;
  final VoidCallback aoMarcar;

  const _LinhaPendente({
    required this.t,
    required this.ctrl,
    required this.cores,
    required this.marcada,
    required this.aoMarcar,
  });

  /// O mesmo que o ícone de status das listas: pergunta em que mês conta quando o
  /// vencimento é de outro. Transferência não tem essa escolha.
  void _efetivar(BuildContext context) {
    if (t.isTransfer) {
      ctrl.confirmar(context, t);
    } else {
      efetivar(context,
          t: t,
          tipo: t.type == 'income'
              ? TransactionType.income
              : TransactionType.expense);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entrada = t.isTransfer ? t.flow == 'in' : t.type == 'income';
    final cor = t.isTransfer
        ? cores.texto
        : entrada
            ? AppColor.income
            : AppColor.expense;
    final semDestino = !ctrl.temDestino(t);

    String destino() {
      if (t.cardId != null) {
        final c = ctrl.cartoes.firstWhereOrNull((x) => x.id == t.cardId);
        return c?.name ?? 'Cartão';
      }
      if (t.accountId != null) {
        final a = ctrl.contas.firstWhereOrNull((x) => x.id == t.accountId);
        return a?.name ?? 'Conta';
      }
      return 'sem conta ou cartão';
    }

    final cartao = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: semDestino
                ? AppColor.expense.withValues(alpha: 0.5)
                : cores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox.square(
                  dimension: 48,
                  child: marcada != null
                      ? ExcludeSemantics(
                          child: IgnorePointer(
                              child: Checkbox(
                                  value: marcada, onChanged: (_) {})))
                      : IconButton(
                          tooltip: 'Marcar como efetivada',
                          onPressed: () => _efetivar(context),
                          style: IconButton.styleFrom(
                              backgroundColor: cores.elevado),
                          icon: Icon(Icons.schedule, color: cores.apagado),
                        ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.description,
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      '${ctrl.origem(t)} · ${Fmt.dayMonth(t.date)} · '
                      '${t.category}',
                      style: TextStyle(color: cores.apagado, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      destino(),
                      style: TextStyle(
                        color: semDestino ? AppColor.expense : cores.apagado,
                        fontSize: 12,
                        fontWeight:
                            semDestino ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${entrada ? '+' : '−'} ${Fmt.money(t.amount)}',
                style: TextStyle(
                    color: cor, fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (marcada == null) ...[
          const SizedBox(height: 10),
          Divider(color: cores.borda, height: 1),
          Row(
            children: [
              TextButton(
                onPressed: () => ctrl.confirmar(context, t),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Confirmar',
                    style: TextStyle(
                        color: AppColor.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => _folhaDeAjuste(context, ctrl, t, cores),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(48, 48),
                ),
                child: Text('Ajustar',
                    style: TextStyle(color: cores.texto, fontSize: 13)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _confirmarDescarte(context, ctrl, t, cores),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(48, 48),
                ),
                child: Text('Descartar',
                    style: TextStyle(color: cores.apagado, fontSize: 13)),
              ),
            ],
          ),
          ],
        ],
      ),
    );
    return Semantics(
      selected: marcada,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: marcada == null ? null : aoMarcar,
        onLongPress: marcada == null ? aoMarcar : null,
        child: cartao,
      ),
    );
  }
}

// ── folhas ───────────────────────────────────────────────────────────────────

void _folhaDeAjuste(BuildContext context, PendingController ctrl,
    TransactionModel t, FinCores cores) {
  final valor = TextEditingController(
    text: t.amount.toStringAsFixed(2).replaceAll('.', ','),
  );
  final descricao = TextEditingController(text: t.description);
  final categoria = TextEditingController(text: t.category);

  // null = nenhum escolhido ainda; prefixo 'c:' conta, 'k:' cartão.
  final destino = (t.cardId != null
          ? 'k:${t.cardId}'
          : t.accountId != null
              ? 'c:${t.accountId}'
              : '')
      .obs;

  abrirFolha(
    context,
    titulo: 'Ajustar antes de confirmar',
    cores: cores,
    rotuloBotao: 'Salvar ajuste',
    campos: [
      Text(
        'O app preencheu isto a partir de ${ctrl.origem(t).toLowerCase()}. '
        'Corrija o que estiver errado.',
        style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 14),
      FinCampo(controller: descricao, label: 'Descrição', cores: cores),
      const SizedBox(height: 12),
      FinCampo(
        controller: valor,
        label: 'Valor',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
      const SizedBox(height: 12),
      if (!t.isTransfer) ...[
        FinCampo(controller: categoria, label: 'Categoria', cores: cores),
        const SizedBox(height: 12),
      ],
      Obx(() => DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: destino.value.isEmpty ? null : destino.value,
            dropdownColor: cores.elevado,
            decoration: InputDecoration(
              labelText: 'De onde sai',
              labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
              filled: true,
              fillColor: cores.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: [
              ...ctrl.contas.map((a) => DropdownMenuItem(
                    value: 'c:${a.id}',
                    child: RotuloDaConta(
 conta: a, texto: '${a.name} · ${Fmt.money(a.balance ?? 0)}'),
                  )),
              if (!t.isTransfer)
                ...ctrl.cartoes.map((c) => DropdownMenuItem(
                      value: 'k:${c.id}',
                      child: Text('${c.name} · crédito'),
                    )),
            ],
            onChanged: (v) => destino.value = v ?? destino.value,
          )),
    ],
    onConfirmar: () {
      final d = destino.value;
      ctrl.ajustar(
        context,
        t: t,
        valor: parseValorBr(valor.text),
        descricao: descricao.text.trim().isEmpty ? null : descricao.text.trim(),
        categoria:
            categoria.text.trim().isEmpty ? null : categoria.text.trim(),
        contaId: d.startsWith('c:') ? d.substring(2) : null,
        cartaoId: d.startsWith('k:') ? d.substring(2) : null,
      );
    },
  );
}

void _confirmarDescarte(BuildContext context, PendingController ctrl,
    TransactionModel t, FinCores cores) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cores.elevado,
      title: Text('Descartar "${t.description}"?',
          style: TextStyle(color: cores.texto, fontSize: 18)),
      content: Text(
        'Ela sai desta lista. Como nunca foi confirmada, nada no seu saldo '
        'muda.',
        style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            ctrl.descartar(context, t);
          },
          child: const Text('Descartar',
              style: TextStyle(
                  color: AppColor.expense, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}
