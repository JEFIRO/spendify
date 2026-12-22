// A tela de Receitas — e a de Despesas, que é a mesma trocando o tipo.
//
// O mês vem do SelectedMonthController, o mesmo da tela inicial: o seletor
// daqui escreve nele, e a home se reorganiza junto. Nenhum valor é fixo;
// tudo que aparece sai do que foi carregado.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/wallet/entry_list_controller.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/forecast.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/entry_menu.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/view/wallet/settle_action.dart';

const fundoDaTela = Color(0xFF0A0A0A);
const fundoDoCard = Color(0xFF1E252B);
const cinzaDoIcone = Color(0xFFB0B0B0);
const cinzaDoTexto = Color(0xFF9A9A9A);
const linhaFina = Color(0x14FFFFFF);
const azulDaCategoria = Color(0xFF4DA3FF);
const verdeDaSubcategoria = Color(0xFF81C995);

class EntryListScreen extends StatefulWidget {
  final TransactionType tipo;
  const EntryListScreen({super.key, required this.tipo});

  @override
  State<EntryListScreen> createState() => _EntryListScreenState();
}

class _EntryListScreenState extends State<EntryListScreen> {
  late final EntryListController c;
  late final AccountsController _contas;
  final _busca = TextEditingController();
  var _buscando = false;

  @override
  void initState() {
    super.initState();
    c = Get.put(EntryListController(tipo: widget.tipo), tag: widget.tipo.name);
    _contas = Get.isRegistered<AccountsController>()
        ? Get.find<AccountsController>()
        : Get.put(AccountsController());
    // O "Desfazer" da SnackBar precisa recarregar esta lista.
    aoDesfazerEfetivacao = () => c.recarregarTudo();
  }

  @override
  void dispose() {
    aoDesfazerEfetivacao = null;
    _busca.dispose();
    Get.delete<EntryListController>(tag: widget.tipo.name);
    super.dispose();
  }

  String _nomeDaConta(TransactionModel t) {
    if (t.cardId != null) {
      return CardsController.instancia.porId(t.cardId)?.name ?? '';
    }
    final id = t.accountId;
    if (id == null) return '';
    final conta = _contas.contas.firstWhereOrNull((a) => a.id == id);
    return conta?.name ?? '';
  }

  // ── Ações ────────────────────────────────────────────────────────────────

  Future<void> _tocarNoStatus(TransactionModel t) async {
    final hoje = DateTime.now();
    final situacao = c.situacaoDa(t, hoje);

    if (situacao == Situacao.efetivada) {
      final volta = await voltarParaPendente(context, t: t, tipo: widget.tipo);
      if (volta != null) await c.recarregarTudo();
      return;
    }

    final nova = await efetivar(
      context,
      t: t,
      tipo: widget.tipo,
    );
    if (nova != null) await c.recarregarTudo();
  }

  Future<void> _abrirDetalhes(TransactionModel t) async {
    await Get.to(() => EntryDetailScreen(id: t.id!, tipo: widget.tipo));
    await c.recarregarTudo();
  }

  /// Previsões em que já se tocou e que ainda estão virando linha.
  ///
  /// Lançar leva uma ida ao servidor, e nesse intervalo a previsão continua
  /// na tela. Sem esta trava, dois toques viravam dois lançamentos iguais —
  /// foi o que aconteceu no primeiro teste.
  final _lancando = <String>{};

  /// O cliente tocou numa previsão.
  ///
  /// Previsão não se efetiva: primeiro ela vira lançamento de verdade, e
  /// aí sim segue o mesmo caminho de qualquer outro — diálogo de outro mês
  /// incluso, porque uma fixa de Março efetivada em Dezembro é exatamente
  /// o caso que esse diálogo existe para resolver.
  Future<void> _efetivarPrevista(LancamentoPrevisto p) async {
    if (!_trancar(p)) return;
    try {
      final nova = await c.lancar(p);
      if (!mounted) return;
      final feita = await efetivar(
        context,
        t: nova,
        tipo: widget.tipo,
      );
      // Desistiu no diálogo: a linha fica, pendente. É o que ele veria se
      // tivesse esperado o dia chegar.
      if (feita != null) await c.recarregarTudo();
    } catch (e) {
      debugPrint('efetivar prevista: $e');
      if (mounted) _avisarFalha();
    } finally {
      _destrancar(p);
    }
  }

  /// Tocar no corpo da previsão lança sem efetivar e abre os detalhes.
  Future<void> _lancarEAbrir(LancamentoPrevisto p) async {
    if (!_trancar(p)) return;
    try {
      final nova = await c.lancar(p);
      if (!mounted || nova.id == null) return;
      await _abrirDetalhes(nova);
    } catch (e) {
      debugPrint('lançar prevista: $e');
      if (mounted) _avisarFalha();
    } finally {
      _destrancar(p);
    }
  }

  /// Uma previsão por recorrência e mês: é o que identifica a linha que
  /// ainda não existe.
  String _chave(LancamentoPrevisto p) =>
      '${p.recorrenciaId}-${p.data.year}-${p.data.month}';

  bool _trancar(LancamentoPrevisto p) => _lancando.add(_chave(p));

  void _destrancar(LancamentoPrevisto p) => _lancando.remove(_chave(p));

  void _avisarFalha() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Não deu para lançar ${widget.tipo.artigoSubstantivo}.'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _abrirMenu(TransactionModel t, Offset onde) async {
    await abrirMenuDoLancamento(
      context,
      onde: onde,
      t: t,
      tipo: widget.tipo,
    );
    await c.recarregarTudo();
  }

  // ── Tela ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fundoDaTela,
      appBar: _barra(),
      floatingActionButton: FloatingActionButton(
        backgroundColor: widget.tipo.destaque,
        foregroundColor: fundoDaTela,
        // O tema do app deixa o FAB quadrado; aqui ele é redondo, como o
        // resto dos discos desta tela.
        shape: const CircleBorder(),
        onPressed: () async {
          await Get.to(() => NewEntryScreen(tipo: widget.tipo));
          await c.recarregarTudo();
        },
        child: const Icon(Icons.add, size: 28),
      ),
      body: Obx(() {
        final itens = c.visiveis;
        final previstas = c.previstasVisiveis;
        // As previstas vão depois das reais: primeiro o que aconteceu, depois
        // o que ainda vai acontecer.
        final total = itens.length + previstas.length;
        return Column(
          children: [
            _SeletorDeMes(
              mes: c.mes.mesSelecionado.value,
              destaque: widget.tipo.destaque,
              podeVoltar: c.mes.podeVoltar,
              podeAvancar: c.mes.podeAvancar,
              aoVoltar: c.mes.voltarUmMes,
              aoAvancar: c.mes.avancarUmMes,
            ),
            if (c.mostrarBanner)
              _BannerDeVencidas(
                tipo: widget.tipo,
                aoConfigurar: _abrirConfiguracao,
                aoEsconder: c.esconderBanner,
              ),
            if (c.filtroCategoria.value != null ||
                c.filtroSubcategoria.value != null)
              _FiltroAtivo(
                rotulo:
                    c.filtroCategoria.value ?? c.filtroSubcategoria.value ?? '',
                aoLimpar: c.limparFiltros,
              ),
            Expanded(
              child: c.carregando.value && total == 0
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : total == 0
                      ? _Vazio(tipo: widget.tipo)
                      : RefreshIndicator(
                          onRefresh: c.recarregarTudo,
                          backgroundColor: fundoDoCard,
                          color: widget.tipo.destaque,
                          child: ListView.separated(
                            // Espaço para o FAB não cobrir o último item.
                            padding: const EdgeInsets.only(bottom: 96),
                            itemCount: total,
                            separatorBuilder: (_, __) => const Divider(
                              height: 1,
                              thickness: 1,
                              color: linhaFina,
                            ),
                            itemBuilder: (ctx, i) {
                              if (i >= itens.length) {
                                final p = previstas[i - itens.length];
                                return _ItemPrevisto(
                                  p: p,
                                  tipo: widget.tipo,
                                  aoEfetivar: () => _efetivarPrevista(p),
                                  aoAbrir: () => _lancarEAbrir(p),
                                );
                              }
                              final t = itens[i];
                              return _ItemDeLancamento(
                                t: t,
                                tipo: widget.tipo,
                                situacao: c.situacaoDa(t, DateTime.now()),
                                deOutroMes: c.ehDeOutroMes(t),
                                nomeDaConta: _nomeDaConta(t),
                                aoTocarNoStatus: () => _tocarNoStatus(t),
                                aoAbrir: () => _abrirDetalhes(t),
                                aoAbrirMenu: (onde) => _abrirMenu(t, onde),
                                aoFiltrarCategoria: () =>
                                    c.filtrarPorCategoria(t.category),
                                aoFiltrarSubcategoria: () =>
                                    c.filtrarPorSubcategoria(
                                        t.subcategory ?? 'Outros'),
                              );
                            },
                          ),
                        ),
            ),
          ],
        );
      }),
    );
  }

  PreferredSizeWidget _barra() {
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    return AppBar(
      backgroundColor: fundoDaTela,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(PhosphorIconsLight.arrowLeft, color: Colors.white),
        tooltip: 'Voltar',
        onPressed: () => Get.back<void>(),
      ),
      titleSpacing: 0,
      title: _buscando
          ? TextField(
              controller: _busca,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 18),
              cursorColor: widget.tipo.destaque,
              decoration: const InputDecoration(
                hintText: 'Buscar',
                hintStyle: TextStyle(color: cinzaDoTexto),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onChanged: (v) => c.busca.value = v,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.tipo.plural,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Obx(() => Text(
                      // Com previsão na lista o total deixa de ser só o que
                      // já aconteceu; dizer isso evita o susto de ver um
                      // número que a soma das linhas reais não explica.
                      c.temPrevisao
                          ? '${moeda.format(c.total)} · com previsão'
                          : moeda.format(c.total),
                      style: const TextStyle(
                        color: cinzaDoTexto,
                        fontSize: 13,
                        // Números do mesmo tamanho não dançam quando o
                        // total muda ao efetivar.
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    )),
              ],
            ),
      actions: [
        IconButton(
          icon: Icon(
            _buscando
                ? PhosphorIconsLight.x
                : PhosphorIconsLight.magnifyingGlass,
            color: Colors.white,
          ),
          tooltip: _buscando ? 'Fechar busca' : 'Buscar',
          onPressed: () => setState(() {
            _buscando = !_buscando;
            if (!_buscando) {
              _busca.clear();
              c.busca.value = '';
            }
          }),
        ),
        IconButton(
          icon: const Icon(PhosphorIconsLight.receipt, color: Colors.white),
          tooltip: 'Extrato',
          onPressed: _abrirExtrato,
        ),
        IconButton(
          icon: const Icon(Icons.more_vert, color: Colors.white),
          tooltip: 'Mais opções',
          onPressed: _abrirMenuDaTela,
        ),
      ],
    );
  }

  void _abrirExtrato() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('O extrato ainda não está ligado nesta versão.'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _abrirConfiguracao() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF161616),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (ctx) => SafeArea(
          child: Obx(() => SwitchListTile(
                value: c.sempreVencidas.value,
                onChanged: (v) {
                  c.definirSempreVencidas(v);
                  Navigator.of(ctx).pop();
                },
                activeThumbColor: widget.tipo.destaque,
                title: const Text('Sempre listar vencidas',
                    style: TextStyle(color: Colors.white)),
                subtitle: const Text(
                  'Mostra o que venceu em meses anteriores e ainda não foi '
                  'efetivado.',
                  style: TextStyle(color: cinzaDoTexto, fontSize: 13),
                ),
              )),
        ),
      );

  void _abrirMenuDaTela() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF161616),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading:
                    const Icon(PhosphorIconsLight.gear, color: cinzaDoIcone),
                title: const Text('Sempre listar vencidas',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _abrirConfiguracao();
                },
              ),
              ListTile(
                leading:
                    const Icon(PhosphorIconsLight.funnel, color: cinzaDoIcone),
                title: const Text('Limpar filtros',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  c.limparFiltros();
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
}

// ── Seletor de mês ─────────────────────────────────────────────────────────

class _SeletorDeMes extends StatelessWidget {
  final DateTime mes;
  final Color destaque;
  final bool podeVoltar;
  final bool podeAvancar;
  final VoidCallback aoVoltar;
  final VoidCallback aoAvancar;

  const _SeletorDeMes({
    required this.mes,
    required this.destaque,
    required this.podeVoltar,
    required this.podeAvancar,
    required this.aoVoltar,
    required this.aoAvancar,
  });

  @override
  Widget build(BuildContext context) {
    final nome = DateFormat.MMMM('pt_BR').format(mes);
    final titulo = '${nome[0].toUpperCase()}${nome.substring(1)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(PhosphorIconsLight.caretLeft),
            color: podeVoltar ? Colors.white : const Color(0xFF3A3A3A),
            tooltip: 'Mês anterior',
            onPressed: podeVoltar ? aoVoltar : null,
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 150),
            alignment: Alignment.center,
            padding: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: destaque, width: 2)),
            ),
            child: Text(
              mes.year == DateTime.now().year ? titulo : '$titulo ${mes.year}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(PhosphorIconsLight.caretRight),
            color: podeAvancar ? Colors.white : const Color(0xFF3A3A3A),
            tooltip: 'Próximo mês',
            onPressed: podeAvancar ? aoAvancar : null,
          ),
        ],
      ),
    );
  }
}

// ── Banner ─────────────────────────────────────────────────────────────────

class _BannerDeVencidas extends StatelessWidget {
  final TransactionType tipo;
  final VoidCallback aoConfigurar;
  final VoidCallback aoEsconder;

  const _BannerDeVencidas({
    required this.tipo,
    required this.aoConfigurar,
    required this.aoEsconder,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: fundoDoCard,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(PhosphorIconsLight.info,
                    color: cinzaDoIcone, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Existem ${tipo.plural.toLowerCase()} vencidas de meses '
                  'anteriores, exibidas pela opção "Sempre listar vencidas". '
                  'Você pode desativá-la nas configurações.',
                  style: const TextStyle(
                    color: Color(0xFFD6D6D6),
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: aoEsconder,
                style: TextButton.styleFrom(foregroundColor: cinzaDoTexto),
                child: const Text('Não exibir novamente'),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: aoConfigurar,
                style: TextButton.styleFrom(foregroundColor: tipo.destaque),
                child: const Text('Configurações'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FiltroAtivo extends StatelessWidget {
  final String rotulo;
  final VoidCallback aoLimpar;

  const _FiltroAtivo({required this.rotulo, required this.aoLimpar});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Filtrando por "$rotulo"',
                style: const TextStyle(color: cinzaDoTexto, fontSize: 13),
              ),
            ),
            TextButton(onPressed: aoLimpar, child: const Text('Limpar')),
          ],
        ),
      );
}

class _Vazio extends StatelessWidget {
  final TransactionType tipo;
  const _Vazio({required this.tipo});

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          const SizedBox(height: 80),
          Icon(
            tipo.ehReceita
                ? PhosphorIconsLight.trendUp
                : PhosphorIconsLight.trendDown,
            color: const Color(0xFF3A3A3A),
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'Nenhuma ${tipo.substantivo.toLowerCase()} neste mês',
            textAlign: TextAlign.center,
            style: const TextStyle(color: cinzaDoTexto, fontSize: 15),
          ),
        ],
      );
}

// ── Item ───────────────────────────────────────────────────────────────────

class _ItemDeLancamento extends StatelessWidget {
  final TransactionModel t;
  final TransactionType tipo;
  final Situacao situacao;
  final bool deOutroMes;
  final String nomeDaConta;
  final VoidCallback aoTocarNoStatus;
  final VoidCallback aoAbrir;
  final void Function(Offset) aoAbrirMenu;
  final VoidCallback aoFiltrarCategoria;
  final VoidCallback aoFiltrarSubcategoria;

  const _ItemDeLancamento({
    required this.t,
    required this.tipo,
    required this.situacao,
    required this.deOutroMes,
    required this.nomeDaConta,
    required this.aoTocarNoStatus,
    required this.aoAbrir,
    required this.aoAbrirMenu,
    required this.aoFiltrarCategoria,
    required this.aoFiltrarSubcategoria,
  });

  @override
  Widget build(BuildContext context) {
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    return InkWell(
      onTap: aoAbrir,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DiscoDeStatus(
              situacao: situacao,
              tipo: tipo,
              aoTocar: aoTocarNoStatus,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (nomeDaConta.isNotEmpty)
                    Text(
                      nomeDaConta,
                      style: const TextStyle(color: cinzaDoTexto, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  Text(
                    t.description,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  // Wrap, não Row: com descrição e categoria longas, dois
                  // chips lado a lado estouravam a linha em tela estreita.
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ChipDeFiltro(
                        rotulo: t.category,
                        cor: azulDaCategoria,
                        aoTocar: aoFiltrarCategoria,
                      ),
                      _ChipDeFiltro(
                        rotulo: t.subcategory ?? 'Outros',
                        cor: verdeDaSubcategoria,
                        aoTocar: aoFiltrarSubcategoria,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _dataCurta(t.dueDate ?? t.date, comMes: deOutroMes),
                  style: const TextStyle(color: cinzaDoTexto, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  moeda.format(t.amount),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _corDaCategoria(t.category),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.more_vert, color: cinzaDoIcone),
                tooltip: 'Opções desta ${tipo.substantivo.toLowerCase()}',
                onPressed: () {
                  final caixa = ctx.findRenderObject() as RenderBox?;
                  final onde = caixa == null
                      ? Offset.zero
                      : caixa.localToGlobal(Offset.zero);
                  aoAbrirMenu(onde);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O botão de status: 56px de disco dentro de uma área de toque maior.
///
/// A troca de ícone é um crossfade com escala — o check não aparece do nada,
/// ele cresce no lugar do calendário. É o único momento animado da lista.
class _DiscoDeStatus extends StatelessWidget {
  final Situacao situacao;
  final TransactionType tipo;
  final VoidCallback aoTocar;

  const _DiscoDeStatus({
    required this.situacao,
    required this.tipo,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final (fundo, cor, icone) = switch (situacao) {
      Situacao.atrasada => (
          const Color(0xFF3A2A2A),
          const Color(0xFFE57373),
          Icons.event_busy,
        ),
      Situacao.pendente => (
          const Color(0xFF26262A),
          cinzaDoIcone,
          Icons.schedule,
        ),
      Situacao.efetivada => (
          const Color(0xFF1F3326),
          const Color(0xFF81C995),
          Icons.check_circle,
        ),
    };

    final dica = situacao == Situacao.efetivada
        ? 'Voltar ${tipo.artigoSubstantivo} para pendente'
        : 'Marcar ${tipo.artigoSubstantivo} como efetivada';

    return Semantics(
      button: true,
      label: dica,
      child: Tooltip(
        message: dica,
        child: InkResponse(
          onTap: aoTocar,
          radius: 32,
          child: Container(
            // 56 de disco, e o Container garante os 48 mínimos de toque.
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fundo, shape: BoxShape.circle),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (filho, t) => FadeTransition(
                opacity: t,
                child: ScaleTransition(scale: t, child: filho),
              ),
              child: Icon(
                icone,
                key: ValueKey(situacao),
                color: cor,
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipDeFiltro extends StatelessWidget {
  final String rotulo;
  final Color cor;
  final VoidCallback aoTocar;

  const _ChipDeFiltro({
    required this.rotulo,
    required this.cor,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  rotulo,
                  style: TextStyle(color: cor, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(PhosphorIconsLight.caretRight, color: cor, size: 12),
            ],
          ),
        ),
      );
}

/// "13 . Dom." no mês exibido; "01/11 . Dom." quando a linha veio de outro.
String _dataCurta(DateTime d, {required bool comMes}) {
  final dia = DateFormat.E('pt_BR').format(d);
  final abrev = '${dia[0].toUpperCase()}${dia.substring(1, 3)}.';
  if (comMes) {
    return '${DateFormat('dd/MM').format(d)} . $abrev';
  }
  return '${d.day.toString().padLeft(2, '0')} . $abrev';
}

/// Cor do ponto: estável por categoria, sem tabela a manter. O mesmo nome
/// cai sempre na mesma cor.
Color _corDaCategoria(String nome) {
  const cores = [
    Color(0xFF81C995),
    Color(0xFF4DA3FF),
    Color(0xFFE5C07B),
    Color(0xFFB39DDB),
    Color(0xFFE57373),
    Color(0xFF4DD0E1),
    Color(0xFFF0A868),
  ];
  var soma = 0;
  for (final u in nome.codeUnits) {
    soma = (soma + u) % 997;
  }
  return cores[soma % cores.length];
}

/// Uma fixa que ainda vai acontecer.
///
/// Mora na mesma grade do item real — mesmo disco de 56, mesmas colunas —
/// mas apagada e sem nenhum controle: não há o que efetivar, abrir ou
/// excluir numa linha que ainda não existe. O contorno tracejado e o selo
/// "Previsto" dizem isso sem precisar de legenda.
class _ItemPrevisto extends StatelessWidget {
  final LancamentoPrevisto p;
  final TransactionType tipo;
  final VoidCallback aoEfetivar;
  final VoidCallback aoAbrir;

  const _ItemPrevisto({
    required this.p,
    required this.tipo,
    required this.aoEfetivar,
    required this.aoAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final dia = DateFormat('dd . E', 'pt_BR').format(p.data);

    return InkWell(
      onTap: aoAbrir,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Semantics(
              button: true,
              label: 'Lançar e efetivar ${p.descricao}',
              child: Tooltip(
                message: 'Lançar e efetivar',
                child: InkResponse(
                  onTap: aoEfetivar,
                  radius: 32,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: const Color(0x33FFFFFF), width: 1.5),
                    ),
                    child: const Icon(Icons.event_repeat,
                        color: Color(0xFF6E6E6E), size: 22),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    p.descricao,
                    style:
                        const TextStyle(color: Color(0xFF8A8A8A), fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border:
                          Border.all(color: const Color(0x33FFFFFF), width: 1),
                    ),
                    child: const Text(
                      'Previsto',
                      style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(dia,
                    style: const TextStyle(
                        color: Color(0xFF6E6E6E), fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  moeda.format(p.valor),
                  style: const TextStyle(
                    color: Color(0xFF8A8A8A),
                    fontSize: 16,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            // Onde o item real tem o more_vert, a previsão tem a seta que
            // diz que ela abre — e as colunas seguem alinhadas.
            const SizedBox(
              width: 48,
              child:
                  Icon(Icons.chevron_right, color: Color(0xFF5A5A5A), size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
