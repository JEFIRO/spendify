// Transações: Despesas, Receitas, Transfs e Extrato numa tela só.
//
// O mês é o do app inteiro (SelectedMonthController), e a aba aberta é o destino
// marcado na gaveta. Cada aba nasce na primeira visita e continua viva: voltar a
// ela não perde rolagem, busca nem filtro, e não pergunta nada ao banco.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/telas.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/extrato_export_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/wallet/entry_list_controller.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/monthly/month_picker_sheet.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/shared/valor_contado.dart';
import 'package:spendify/view/wallet/entry_list_screen.dart';
import 'package:spendify/view/wallet/extrato_filtros.dart';
import 'package:spendify/view/wallet/extrato_view.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/view/wallet/transferencias.dart';
import 'package:spendify/widgets/app_navigation.dart';

const _abas = [
  DestinoApp.despesas,
  DestinoApp.receitas,
  DestinoApp.transferencias,
  DestinoApp.extrato,
];

/// Os nomes das trocas de aba na auditoria (lib/auditoria/nomes_do_app.dart).
const acoesDeAba = {
  DestinoApp.despesas: 'aba_despesas',
  DestinoApp.receitas: 'aba_receitas',
  DestinoApp.transferencias: 'aba_transferencias',
  DestinoApp.extrato: 'aba_extrato',
};

/// Só Despesas e Receitas têm tipo.
TransactionType? _tipoDa(DestinoApp aba) => switch (aba) {
      DestinoApp.despesas => TransactionType.expense,
      DestinoApp.receitas => TransactionType.income,
      _ => null,
    };

class TransacoesScreen extends StatefulWidget {
  final DestinoApp aba;

  const TransacoesScreen({super.key, required this.aba});

  @override
  State<TransacoesScreen> createState() => _TransacoesScreenState();
}

class _TransacoesScreenState extends State<TransacoesScreen>
    with SingleTickerProviderStateMixin {
  final _casca = GlobalKey<ScaffoldState>();
  final _gaveta = construtorDaGaveta?.call();

  late DestinoApp _aba = widget.aba;
  late final _visitadas = {widget.aba};

  /// As buscas abertas, uma por aba.
  final _buscas = <DestinoApp, TextEditingController>{};
  Timer? _digitando;

  late final _entrada = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    value: 1,
  );

  final SelectedMonthController _mes =
      Get.isRegistered<SelectedMonthController>()
          ? Get.find<SelectedMonthController>()
          : Get.put(SelectedMonthController());

  ExtratoController get _extrato => ExtratoController.instancia;

  EntryListController _lista(TransactionType tipo) =>
      Get.isRegistered<EntryListController>(tag: tipo.name)
          ? Get.find<EntryListController>(tag: tipo.name)
          : Get.put(EntryListController(tipo: tipo), tag: tipo.name);

  @override
  void initState() {
    super.initState();
    aoPedirAba = _irPara;
  }

  @override
  void dispose() {
    if (aoPedirAba == _irPara) aoPedirAba = null;
    _digitando?.cancel();
    _entrada.dispose();
    for (final b in _buscas.values) {
      b.dispose();
    }
    Get.delete<ExtratoController>();
    super.dispose();
  }

  void _irPara(DestinoApp aba) {
    if (aba == _aba) return;
    final relogio = Stopwatch()..start();
    setState(() {
      _aba = aba;
      _visitadas.add(aba);
    });
    if (destinoAtual.value?.ehAba ?? false) destinoAtual.value = aba;
    if (!MediaQuery.disableAnimationsOf(context)) _entrada.forward(from: 0);
    if (ModalRoute.of(context) case final rota?) {
      ObservadorDeTelas.abaDa[rota] = aba.name;
    }
    AuditLogger.telaAtual = aba.name;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tipo = _tipoDa(aba);
      tipo == null ? _extrato.aFrente() : _lista(tipo).aFrente();
      _quandoTiverConteudo(aba, () {
        AuditLogger.registrar('acao',
            acao: acoesDeAba[aba], ok: true, ms: relogio.elapsedMilliseconds);
      });
    });
  }

  void _quandoTiverConteudo(DestinoApp aba, VoidCallback entao) {
    final tipo = _tipoDa(aba);
    if (tipo != null) {
      final c = _lista(tipo);
      if (!c.esperando) return entao();
      once(c.carregando, (_) => entao(), condition: () => !c.esperando);
    } else {
      if (!_extrato.esperando) return entao();
      once(_extrato.mesNaTela, (_) => entao());
    }
  }

  // ── Busca ────────────────────────────────────────────────────────────────

  void _buscar(DestinoApp aba, String texto) {
    switch (aba) {
      case DestinoApp.despesas:
      case DestinoApp.receitas:
        _lista(_tipoDa(aba)!).busca.value = texto;
      case DestinoApp.transferencias:
        _extrato.buscaDeTransferencias.value = texto;
      default:
        _extrato.filtro.value = _extrato.filtro.value.buscando(texto);
    }
  }

  void _aoDigitar(String texto) {
    final aba = _aba;
    _digitando?.cancel();
    _digitando = Timer(const Duration(milliseconds: 250), () {
      _buscar(aba, texto);
      if (aba == DestinoApp.extrato && texto.trim().isNotEmpty) {
        AuditLogger.registrar('acao', acao: 'filtro_busca', ok: true);
      }
    });
  }

  void _alternarBusca() {
    _digitando?.cancel();
    final aberta = _buscas.remove(_aba);
    if (aberta == null) {
      final campo = _buscas[_aba] = TextEditingController();
      if (_aba == DestinoApp.extrato) {
        _extrato.aoLimparBusca = () {
          _digitando?.cancel();
          campo.clear();
        };
      }
    } else {
      if (_aba == DestinoApp.extrato) _extrato.aoLimparBusca = null;
      _buscar(_aba, '');
      // O campo ainda está na árvore neste quadro.
      WidgetsBinding.instance.addPostFrameCallback((_) => aberta.dispose());
    }
    setState(() {});
  }

  // ── Tela ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      key: _casca,
      drawer: _gaveta,
      appBar: _barra(cs),
      body: Column(
        children: [
          Obx(() => BarraDeMes(
                esquema: cs,
                nomeDoMes: MonthlyFmt.nomeDoMes(_mes.mesPedido.value),
                podeVoltar: _mes.podeVoltar,
                podeAvancar: _mes.podeAvancar,
                onVoltar: _mes.voltarUmMes,
                onAvancar: _mes.avancarUmMes,
                onAbrirSeletor: () => abrirSeletorDeMes(context, _mes),
              )),
          if (_aba == DestinoApp.extrato) const SeletorDeConta(),
          Expanded(
            child: FadeTransition(
              opacity: _entrada,
              child: IndexedStack(
                index: _abas.indexOf(_aba),
                sizing: StackFit.expand,
                children: [
                  for (final aba in _abas)
                    if (_visitadas.contains(aba))
                      KeyedSubtree(
                        key: ValueKey(aba),
                        child: RepaintBoundary(child: _corpo(aba)),
                      )
                    else
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _botaoDeCriar(cs),
      bottomNavigationBar: _BarraDeAbas(
        aba: _aba,
        mes: _mes,
        aoEscolher: _irPara,
      ),
    );
  }

  Widget _corpo(DestinoApp aba) => switch (aba) {
        DestinoApp.despesas =>
          const EntryListScreen(tipo: TransactionType.expense),
        DestinoApp.receitas =>
          const EntryListScreen(tipo: TransactionType.income),
        DestinoApp.transferencias => const TransferenciasView(),
        _ => const ExtratoView(),
      };

  PreferredSizeWidget _barra(ColorScheme cs) {
    final busca = _buscas[_aba];
    return AppBar(
      titleSpacing: 0,
      leading: _gaveta == null
          ? IconButton(
              tooltip: 'Voltar',
              icon: const Icon(PhosphorIconsLight.arrowLeft),
              onPressed: () => Navigator.of(context).maybePop(),
            )
          : IconButton(
              tooltip: 'Abrir o menu',
              icon: const Icon(PhosphorIconsLight.list),
              onPressed: () => _casca.currentState?.openDrawer(),
            ),
      title: busca != null
          ? TextField(
              key: ValueKey('busca-${_aba.name}'),
              controller: busca,
              autofocus: true,
              textInputAction: TextInputAction.search,
              style: AppTypography.bodyLarge(cs.onSurface),
              decoration: InputDecoration(
                hintText: 'Buscar por descrição',
                hintStyle: AppTypography.bodyLarge(cs.onSurfaceVariant),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onChanged: _aoDigitar,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Transações',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading3(cs.onSurface),
                ),
                Obx(() => _resumo(cs)),
              ],
            ),
      actions: [
        IconButton(
          tooltip: busca == null ? 'Buscar' : 'Fechar busca',
          icon: Icon(busca == null
              ? PhosphorIconsLight.magnifyingGlass
              : PhosphorIconsLight.x),
          onPressed: _alternarBusca,
        ),
        _menu(cs),
      ],
    );
  }

  /// O número da aba no mês. É sempre a soma do que ela lista; no extrato, o
  /// saldo previsto.
  Widget _resumo(ColorScheme cs) {
    final tipo = _tipoDa(_aba);
    final (rotulo, valor) = switch (_aba) {
      DestinoApp.transferencias => ('Transferido', _extrato.totalTransferido),
      DestinoApp.extrato => (
          'Saldo previsto',
          _extrato.extrato.value?.previsto,
        ),
      _ => (
          _lista(tipo!).temPrevisao ? '${tipo.plural}, com previsão' : tipo.plural,
          _lista(tipo).total,
        ),
    };
    if (valor == null) {
      return Text(rotulo, style: AppTypography.caption(cs.onSurfaceVariant));
    }
    return ValorContado(
      key: ValueKey('resumo-${_aba.name}'),
      valor: valor,
      construir: (v) => Text(
        '$rotulo: ${Fmt.money(v)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.bodySemiBoldTabular(cs.onSurfaceVariant)
            .copyWith(fontSize: AppDimens.fontSM, height: 1.4),
      ),
    );
  }

  Widget _menu(ColorScheme cs) {
    PopupMenuItem<VoidCallback> item(
            IconData icone, String rotulo, VoidCallback acao) =>
        PopupMenuItem(
          value: acao,
          child: Row(
            children: [
              Icon(icone, size: AppDimens.iconMD, color: cs.onSurfaceVariant),
              const SizedBox(width: AppDimens.spaceMD),
              Flexible(
                child: Text(rotulo, style: AppTypography.body(cs.onSurface)),
              ),
            ],
          ),
        );

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Mais opções',
      icon: const Icon(PhosphorIconsLight.dotsThreeVertical),
      color: cs.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.radiusMD),
        side: BorderSide(color: cs.outlineVariant),
      ),
      onSelected: (acao) => acao(),
      itemBuilder: (_) {
        switch (_aba) {
          case DestinoApp.transferencias:
            return [
              item(PhosphorIconsLight.plus, 'Nova transferência', _criar),
            ];
          case DestinoApp.extrato:
            return [
              item(PhosphorIconsLight.funnel, 'Filtros',
                  () => abrirFiltrosDoExtrato(context, _extrato)),
              item(
                PhosphorIconsLight.arrowsDownUp,
                _extrato.antigosPrimeiro.value
                    ? 'Mais recentes primeiro'
                    : 'Mais antigos primeiro',
                () {
                  _extrato.antigosPrimeiro.toggle();
                  AuditLogger.registrar('acao',
                      acao: 'filtro_ordem', ok: true);
                },
              ),
              item(PhosphorIconsLight.filePdf, 'Exportar PDF',
                  () => exportarExtrato(_extrato, FormatoDoExtrato.pdf)),
              item(PhosphorIconsLight.fileCsv, 'Exportar CSV',
                  () => exportarExtrato(_extrato, FormatoDoExtrato.csv)),
            ];
          default:
            final c = _lista(_tipoDa(_aba)!);
            return [
              item(
                c.sempreVencidas.value
                    ? PhosphorIconsLight.checkSquare
                    : PhosphorIconsLight.square,
                'Sempre listar vencidas',
                () => c.definirSempreVencidas(!c.sempreVencidas.value),
              ),
              item(PhosphorIconsLight.funnelX, 'Limpar filtros', () {
                if (_buscas.containsKey(_aba)) _alternarBusca();
                c.limparFiltros();
              }),
            ];
        }
      },
    );
  }

  // ── Criar ────────────────────────────────────────────────────────────────

  Widget _botaoDeCriar(ColorScheme cs) {
    final (fundo, sobre) = switch (_aba) {
      DestinoApp.despesas => (cs.error, cs.onError),
      DestinoApp.receitas => (cs.tertiary, cs.onTertiary),
      _ => (cs.primary, cs.onPrimary),
    };
    return FloatingActionButton(
      heroTag: null,
      tooltip: switch (_aba) {
        DestinoApp.despesas => 'Nova despesa',
        DestinoApp.receitas => 'Nova receita',
        DestinoApp.transferencias => 'Nova transferência',
        _ => 'Novo lançamento',
      },
      backgroundColor: fundo,
      foregroundColor: sobre,
      onPressed: _criar,
      child: const Icon(PhosphorIconsLight.plus, size: AppDimens.iconLG),
    );
  }

  void _criar() {
    switch (_aba) {
      case DestinoApp.transferencias:
        abrirNovaTransferencia(context);
      case DestinoApp.extrato:
        escolherLancamentoNovo(context);
      default:
        final tipo = _tipoDa(_aba)!;
        Get.to<void>(() => NewEntryScreen(tipo: tipo));
    }
  }
}

/// O menu curto do "+" do Extrato, e do atalho do estado vazio dele.
Future<void> escolherLancamentoNovo(BuildContext context) async {
  final cs = Theme.of(context).colorScheme;
  final escolha = await showModalBottomSheet<DestinoApp>(
    context: context,
    backgroundColor: cs.surfaceContainerLow,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (aba, cor, rotulo) in [
              (DestinoApp.despesas, cs.despesa, 'Nova despesa'),
              (DestinoApp.receitas, cs.receita, 'Nova receita'),
              (DestinoApp.transferencias, cs.primary, 'Nova transferência'),
            ])
              ListTile(
                leading: Icon(aba.icone, color: cor),
                title: Text(rotulo, style: AppTypography.bodyLarge(cs.onSurface)),
                onTap: () => Navigator.of(ctx).pop(aba),
              ),
            const SizedBox(height: AppDimens.spaceSM),
          ],
        ),
      ),
    ),
  );
  if (escolha == null || !context.mounted) return;
  if (_tipoDa(escolha) case final tipo?) {
    Get.to<void>(() => NewEntryScreen(tipo: tipo));
  } else {
    abrirNovaTransferencia(context);
  }
}

class _BarraDeAbas extends StatelessWidget {
  final DestinoApp aba;
  final SelectedMonthController mes;
  final ValueChanged<DestinoApp> aoEscolher;

  const _BarraDeAbas({
    required this.aba,
    required this.mes,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cor = switch (aba) {
      DestinoApp.despesas => cs.despesa,
      DestinoApp.receitas => cs.receita,
      _ => cs.primary,
    };
    Color corDe(Set<WidgetState> s) =>
        s.contains(WidgetState.selected) ? cor : cs.onSurfaceVariant;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(color: corDe(s), size: AppDimens.iconLG)),
          labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => AppTypography.captionSemiBold(corDe(s))),
        ),
        child: NavigationBar(
          height: 68,
          elevation: 0,
          backgroundColor: cs.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: cor.withValues(alpha: 0.14),
          selectedIndex: _abas.indexOf(aba),
          onDestinationSelected: (i) => aoEscolher(_abas[i]),
          destinations: [
            for (final a in _abas)
              NavigationDestination(
                icon: a == DestinoApp.despesas
                    ? Obx(() => _comPendentes(cs, Icon(a.icone)))
                    : Icon(a.icone),
                label:
                    a == DestinoApp.transferencias ? 'Transfs' : a.rotulo,
                // O padrão repete o rótulo num balão que cobre a lista.
                tooltip: '',
              ),
          ],
        ),
      ),
    );
  }

  /// Quantas despesas do mês ainda esperam.
  Widget _comPendentes(ColorScheme cs, Widget icone) {
    final n = mes.transacoes
        .where((t) => t.pendente && !t.ehTransferencia && t.valor < 0)
        .length;
    return Badge(
      isLabelVisible: n > 0,
      backgroundColor: cs.surfaceContainerHighest,
      textColor: cs.onSurface,
      label: Text(n > 99 ? '99+' : '$n',
          semanticsLabel: n == 1 ? '1 pendente' : '$n pendentes'),
      child: icone,
    );
  }
}
