// A lista de Receitas — e a de Despesas, que é a mesma trocando o tipo.
//
// É o corpo de duas abas de Transações (transacoes_screen.dart), que tem a
// barra, a busca, o seletor de mês e o "+". O mês vem do
// SelectedMonthController. Nenhum valor é fixo; tudo que aparece sai do que foi
// carregado.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/wallet/entry_list_controller.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/forecast.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/lista_animada.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/entry_menu.dart';
import 'package:spendify/view/wallet/settle_action.dart';

class EntryListScreen extends StatefulWidget {
  final TransactionType tipo;
  const EntryListScreen({super.key, required this.tipo});

  @override
  State<EntryListScreen> createState() => _EntryListScreenState();
}

class _EntryListScreenState extends State<EntryListScreen> {
  late final EntryListController c;
  late final AccountsController _contas;

  @override
  void initState() {
    super.initState();
    c = Get.put(EntryListController(tipo: widget.tipo), tag: widget.tipo.name);
    _contas = Get.isRegistered<AccountsController>()
        ? Get.find<AccountsController>()
        : Get.put(AccountsController());
  }

  @override
  void dispose() {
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
  // Nenhuma espera a rede nem relê a lista: a mudança chega ao controlador e
  // aparece aqui no mesmo quadro (services/mudancas.dart).

  void _tocarNoStatus(TransactionModel t) {
    if (c.situacaoDa(t, DateTime.now()) == Situacao.efetivada) {
      voltarParaPendente(context, t: t, tipo: widget.tipo);
    } else {
      efetivar(context, t: t, tipo: widget.tipo);
    }
  }

  void _abrirDetalhes(TransactionModel t) => Get.to<void>(
      () => EntryDetailScreen(id: t.id!, aberta: t, tipo: widget.tipo));

  /// O cliente tocou numa previsão.
  ///
  /// Previsão não se efetiva: primeiro ela vira lançamento de verdade, e
  /// aí sim segue o mesmo caminho de qualquer outro — diálogo de outro mês
  /// incluso, porque uma fixa de Março efetivada em Dezembro é exatamente
  /// o caso que esse diálogo existe para resolver. Desistiu no diálogo: a
  /// linha fica, pendente. É o que ele veria se tivesse esperado o dia chegar.
  void _efetivarPrevista(LancamentoPrevisto p) {
    final nova = _lancar(p);
    if (nova != null) efetivar(context, t: nova, tipo: widget.tipo);
  }

  /// Tocar no corpo da previsão lança sem efetivar e abre os detalhes.
  void _lancarEAbrir(LancamentoPrevisto p) {
    final nova = _lancar(p);
    if (nova != null) _abrirDetalhes(nova);
  }

  /// A previsão vira linha na hora. Nulo se ela já não está na lista: é o
  /// segundo toque de um toque duplo, que lançaria a mesma conta outra vez.
  TransactionModel? _lancar(LancamentoPrevisto p) {
    if (!c.previstas.any((x) => _chave(x) == _chave(p))) return null;
    final nova = c.lancamentoDe(p);
    mudarNaHora(
      context,
      'lançar',
      [LinhaMudada(depois: nova.toLinha())],
      falhou: 'Não deu para lançar ${widget.tipo.artigoSubstantivo}.',
      cor: widget.tipo.destaque,
    );
    return nova;
  }

  /// O que identifica um item entre uma montagem e outra: o lançamento pelo id
  /// com que nasceu na tela, a previsão por recorrência e mês.
  Object _chave(Object item) => switch (item) {
        final TransactionModel t => Mudancas.instancia.chaveDe(t.id!),
        final LancamentoPrevisto p =>
          '${p.recorrenciaId}-${p.data.year}-${p.data.month}',
        _ => item,
      };

  Widget _item(ColorScheme cs, Object item, {required bool ultimo}) => Column(
        children: [
          switch (item) {
            final LancamentoPrevisto p => _ItemPrevisto(
                p: p,
                tipo: widget.tipo,
                aoEfetivar: () => _efetivarPrevista(p),
                aoAbrir: () => _lancarEAbrir(p),
              ),
            final TransactionModel t => _ItemDeLancamento(
                t: t,
                tipo: widget.tipo,
                situacao: c.situacaoDa(t, DateTime.now()),
                deOutroMes: c.ehDeOutroMes(t),
                nomeDaConta: _nomeDaConta(t),
                aoTocarNoStatus: () => _tocarNoStatus(t),
                aoAbrir: () => _abrirDetalhes(t),
                aoAbrirMenu: (onde) => abrirMenuDoLancamento(
                  context,
                  onde: onde,
                  t: t,
                  tipo: widget.tipo,
                ),
                aoFiltrarCategoria: () => c.filtrarPorCategoria(t.category),
                aoFiltrarSubcategoria: () =>
                    c.filtrarPorSubcategoria(t.subcategory ?? 'Outros'),
              ),
            _ => const SizedBox.shrink(),
          },
          if (!ultimo) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
        ],
      );

  // ── Tela ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Obx(() {
      // As previstas vão depois das reais: primeiro o que aconteceu, depois
      // o que ainda vai acontecer.
      final itens = <Object>[...c.visiveis, ...c.previstasVisiveis];
      return Column(
        children: [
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
            child: c.esperando
                ? const Esqueleto.tela(linhas: 8, altura: 64)
                : itens.isEmpty
                    ? _Vazio(tipo: widget.tipo)
                    : RefreshIndicator(
                        onRefresh: c.recarregarTudo,
                        color: widget.tipo.corNo(cs),
                        child: ListaAnimada<Object>(
                          itens: itens,
                          chave: _chave,
                          // Espaço para o "+" não cobrir o último item.
                          padding: const EdgeInsets.only(bottom: 96),
                          construir: (_, item) =>
                              _item(cs, item, ultimo: item == itens.last),
                        ),
                      ),
          ),
        ],
      );
    });
  }

  void _abrirConfiguracao() {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: cs.surfaceContainerLow,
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
                activeThumbColor: widget.tipo.corNo(cs),
                title: Text('Sempre listar vencidas',
                    style: TextStyle(color: cs.onSurface)),
                subtitle: Text(
                  'Mostra o que venceu em meses anteriores e ainda não foi '
                  'efetivado.',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              )),
        ),
      );
  }
}

extension on TransactionType {
  /// A cor do tipo como letra e ícone, em cada tema.
  Color corNo(ColorScheme cs) => ehReceita ? cs.receita : cs.despesa;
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
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(PhosphorIconsLight.info,
                    color: cs.onSurfaceVariant, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Existem ${tipo.plural.toLowerCase()} vencidas de meses '
                  'anteriores, exibidas pela opção "Sempre listar vencidas". '
                  'Você pode desativá-la nas configurações.',
                  style: TextStyle(
                    color: cs.onSurface,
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
                style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                child: const Text('Não exibir novamente'),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: aoConfigurar,
                style: TextButton.styleFrom(foregroundColor: tipo.corNo(cs)),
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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Filtrando por "$rotulo"',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
              ),
            ),
            TextButton(onPressed: aoLimpar, child: const Text('Limpar')),
          ],
        ),
      );
  }
}

class _Vazio extends StatelessWidget {
  final TransactionType tipo;
  const _Vazio({required this.tipo});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
        children: [
          const SizedBox(height: 80),
          Icon(
            tipo.ehReceita
                ? PhosphorIconsLight.trendUp
                : PhosphorIconsLight.trendDown,
            color: cs.onSurfaceVariant,
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'Nenhuma ${tipo.substantivo.toLowerCase()} neste mês',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
          ),
        ],
      );
  }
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
    final cs = Theme.of(context).colorScheme;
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
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  Text(
                    t.description,
                    style: TextStyle(
                      color: cs.onSurface,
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
                        cor: cs.primary,
                        aoTocar: aoFiltrarCategoria,
                      ),
                      _ChipDeFiltro(
                        rotulo: t.subcategory ?? 'Outros',
                        cor: cs.receita,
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
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
                const SizedBox(height: 2),
                // Com a letra grande, o valor encolhe em vez de estourar.
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.38),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Fmt.money(t.amount),
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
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
                icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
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
/// ele cresce no lugar do calendário, e o disco muda de cor junto.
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
    final cs = Theme.of(context).colorScheme;
    final (fundo, cor, icone) = switch (situacao) {
      Situacao.atrasada => (
          cs.errorContainer,
          cs.despesa,
          Icons.event_busy,
        ),
      Situacao.pendente => (
          cs.surfaceContainerHighest,
          cs.onSurfaceVariant,
          Icons.schedule,
        ),
      Situacao.efetivada => (
          cs.receita.withValues(alpha: 0.16),
          cs.receita,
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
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
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                    rotulo,
                    style: TextStyle(color: cor, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
  final dia = Fmt.data('E').format(d);
  final abrev = '${dia[0].toUpperCase()}${dia.substring(1, 3)}.';
  if (comMes) {
    return '${Fmt.dayMonth(d)} . $abrev';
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
    final cs = Theme.of(context).colorScheme;
    final dia = Fmt.data('dd . E').format(p.data);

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
                          color: cs.outline, width: 1.5),
                    ),
                    child: Icon(Icons.event_repeat,
                        color: cs.onSurfaceVariant, size: 22),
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
                        TextStyle(color: cs.onSurfaceVariant, fontSize: 16),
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
                          Border.all(color: cs.outline, width: 1),
                    ),
                    child: Text(
                      'Previsto',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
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
                    style: TextStyle(
                        color: cs.onSurfaceVariant, fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  Fmt.money(p.valor),
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 16,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            // Onde o item real tem o more_vert, a previsão tem a seta que
            // diz que ela abre — e as colunas seguem alinhadas.
            SizedBox(
              width: 48,
              child:
                  Icon(Icons.chevron_right, color: cs.onSurfaceVariant, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
