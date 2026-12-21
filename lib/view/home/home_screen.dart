import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/view/monthly/monthly_summary_header.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';
import 'package:spendify/view/monthly/monthly_transaction_list.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/controller/walkthrough_controller.dart';
import 'package:spendify/model/monthly/month_totals.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/services/insights_service.dart';
import 'package:shimmer/shimmer.dart';
import 'package:spendify/view/wallet/sms_import_screen.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/widgets/app_shell_keys.dart';
import 'package:spendify/widgets/estica_no_overscroll.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeController ctrl;
  late final SelectedMonthController mes;

  /// Uma chave por transação, para o toque num ponto do gráfico rolar até a
  /// linha correspondente da lista.
  final Map<String, GlobalKey> _chaves = {};

  /// O cabeçalho saiu de dentro da rolagem: ele encolhe por este valor, que
  /// as notificações de rolagem alimentam.
  ///
  /// Um ScrollController serviria, mas ele quebra (`_positions.length == 1`)
  /// no instante em que a gaveta reconstrói o corpo e duas posições existem
  /// ao mesmo tempo. A notificação não tem esse problema.
  final ValueNotifier<double> _deslocamento = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    ctrl = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : Get.put(HomeController());
    if (!Get.isRegistered<TransactionController>()) {
      Get.put(TransactionController());
    }
    // Registrado aqui, antes do primeiro build: o cabeçalho faz Get.find no
    // próprio build dele.
    mes = Get.isRegistered<SelectedMonthController>()
        ? Get.find<SelectedMonthController>()
        : Get.put(SelectedMonthController(), permanent: true);
  }

  @override
  void dispose() {
    _deslocamento.dispose();
    super.dispose();
  }

  /// O cabeçalho encolhe exatamente o quanto a lista rolou. O `min` com o
  /// `maxScrollExtent` guarda esse acordo quando o conteúdo é curto demais
  /// para rolar o cabeçalho inteiro: sem ele, o cabeçalho encolheria além do
  /// que a lista consegue subir e abriria um vão entre a barra e a Visão
  /// geral.
  void _anotar(ScrollMetrics m) {
    final pixels = m.pixels < 0 ? 0.0 : m.pixels;
    _deslocamento.value =
        pixels < m.maxScrollExtent ? pixels : m.maxScrollExtent;
  }

  bool _anotarRolagem(ScrollNotification n) {
    if (n.depth == 0) _anotar(n.metrics);
    return false;
  }

  /// A rolagem volta ao topo sem gesto quando o mês recarrega e os slivers são
  /// reconstruídos. Isso não emite ScrollUpdateNotification, só esta — e sem
  /// ela o cabeçalho ficava colapsado sobre uma lista que já estava no topo.
  bool _anotarMetricas(ScrollMetricsNotification n) {
    if (n.depth == 0) _anotar(n.metrics);
    return false;
  }

  GlobalKey _chaveDe(String id) => _chaves.putIfAbsent(id, () => GlobalKey());

  Future<void> _irAte(String id) async {
    await WidgetsBinding.instance.endOfFrame;
    final ctx = _chaves[id]?.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      alignment: 0.25,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ));

    final fundo = isDark ? AppColor.darkBg : AppColor.lightBg;

    final recuoDoTopo = MediaQuery.of(context).padding.top;
    final alturaDoCabecalho =
        recuoDoTopo + MonthlyTokens.alturaBarra + MonthlySummaryBody.altura;

    return Scaffold(
      backgroundColor: fundo,
      body: Stack(
        children: [
          // O conteúdo rola por baixo do cabeçalho; o vão do começo tem a
          // altura dele, para a Visão geral começar logo abaixo do gráfico.
          Positioned.fill(
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _anotarMetricas,
              child: NotificationListener<ScrollNotification>(
                onNotification: _anotarRolagem,
                child: EsticaNoOverscroll(
                  ancoraDoTopo: alturaDoCabecalho,
                  child: CustomScrollView(
                    // Travada: nada de translação no topo. O excesso do gesto
                    // vira o esticão de EsticaNoOverscroll.
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: SizedBox(height: alturaDoCabecalho),
                      ),

                      // Do mês selecionado
                      SliverToBoxAdapter(
                        child:
                            _MonthSummary(isDark: isDark, ctrl: ctrl, mes: mes),
                      ),

                      // Do agora — não seguem o mês do cabeçalho
                      SliverToBoxAdapter(
                        child: _SeparadorDoAgora(isDark: isDark),
                      ),
                      SliverToBoxAdapter(
                          child: _BudgetAlertsBanner(isDark: isDark)),
                      SliverToBoxAdapter(
                          child: _UrgentGoalsBanner(isDark: isDark)),

                      // De volta ao mês selecionado: os lançamentos
                      Obx(() {
                        if (mes.carregando.value && mes.transacoes.isEmpty) {
                          return const SliverToBoxAdapter(
                              child: ListaCarregando());
                        }
                        if (mes.transacoes.isEmpty) {
                          return SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 48),
                              child: ListaVazia(mes: mes.mesSelecionado.value),
                            ),
                          );
                        }
                        return SliverList.list(
                          children:
                              gruposDeTransacoes(ctrl: mes, chaveDe: _chaveDe),
                        );
                      }),

                      // Folga para o botão flutuante nunca cobrir o último card.
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 80 + MediaQuery.of(context).padding.bottom,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ── Cabeçalho fixo ───────────────────────────────────────────────
          // A barra com ‹ Dezembro › é a app bar desta tela: fica. O corpo
          // (valores e gráfico) encolhe e some conforme a rolagem desce.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _CabecalhoFixo(
              deslocamento: _deslocamento,
              ctrl: mes,
              fundo: fundo,
              onTocarPonto: _irAte,
              valoresVisiveis: ctrl.isAmountVisible,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cabeçalho desta tela, fora da rolagem.
///
/// Ele saiu de dentro do CustomScrollView por um motivo: o efeito de esticar
/// só pode pegar o conteúdo, e um SliverAppBar seria esticado junto. Aqui a
/// barra do mês fica fixa e o corpo (valores e gráfico) encolhe pelo
/// deslocamento da lista, exatamente como a app bar fazia.
///
/// Não uso FlexibleSpaceBar: ela faz paralaxe com o fundo, e aqui o que se
/// quer é o corpo perder altura ancorado no topo, sem escorregar.
class _CabecalhoFixo extends StatelessWidget {
  final ValueListenable<double> deslocamento;
  final SelectedMonthController ctrl;
  final Color fundo;
  final ValueChanged<String>? onTocarPonto;
  final RxBool? valoresVisiveis;

  const _CabecalhoFixo({
    required this.deslocamento,
    required this.ctrl,
    required this.fundo,
    this.onTocarPonto,
    this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final recuoDoTopo = MediaQuery.of(context).padding.top;
    const corpo = MonthlySummaryBody.altura;

    // Barra e corpo nascem FORA do builder: são sempre a mesma instância, e
    // o Flutter pula a subárvore inteira quando o widget não mudou. Sem isso,
    // o gráfico era reconstruído a cada pixel de rolagem.
    final barra = MonthlyTopBar(
      ctrl: ctrl,
      onAbrirMenu: abrirGaveta,
      decorarMenu: (botao) => Showcase(
        key: Get.find<WalkthroughController>().menuKey,
        title: 'O menu mudou de lugar',
        description:
            'Relatórios, Metas e Perfil agora ficam aqui. Arrastar da borda esquerda também abre.',
        tooltipBackgroundColor: AppColor.primary,
        textColor: Colors.white,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        descTextStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.85),
          fontSize: 13,
          height: 1.5,
        ),
        targetShapeBorder: const CircleBorder(),
        child: botao,
      ),
    );

    // RepaintBoundary: o gráfico tem a própria camada e não repinta junto com
    // a rolagem.
    final corpoDoMes = RepaintBoundary(
      child: MonthlySummaryBody(
        ctrl: ctrl,
        onTocarPonto: onTocarPonto,
        valoresVisiveis: valoresVisiveis,
      ),
    );

    return ValueListenableBuilder<double>(
      valueListenable: deslocamento,
      builder: (context, pixels, _) {
        // 1 = totalmente aberta, 0 = recolhida na barra do mês.
        final abertura = 1 - pixels.clamp(0.0, corpo) / corpo;

        return Container(
          color: fundo,
          child: Column(
            children: [
              SizedBox(height: recuoDoTopo),
              barra,
              SizedBox(
                height: corpo * abertura,
                // ClipRect + OverflowBox: o corpo mantém a altura natural e
                // fica ancorado no topo enquanto a janela diminui, em vez de
                // ser espremido e deformar o gráfico.
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: corpo,
                    child: Opacity(
                      // Some mais depressa do que encolhe, para não ficar uma
                      // faixa de gráfico cortada pendurada na barra.
                      opacity: (abertura * 1.6).clamp(0.0, 1.0),
                      child: corpoDoMes,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Divide o que é do mês escolhido do que é do agora. Sem esta linha, insights
/// e alertas pareceriam filtrados pelo mês do cabeçalho — e não são: alerta de
/// orçamento e prazo de meta falam do presente, não de dezembro passado.
class _SeparadorDoAgora extends StatelessWidget {
  final bool isDark;
  const _SeparadorDoAgora({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cor = isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final linha = isDark ? AppColor.darkBorder : AppColor.lightBorder;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 4),
      child: Row(
        children: [
          Text('AGORA', style: AppTypography.label(cor)),
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: linha)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Visão geral — os números do mês selecionado, em cards
// ─────────────────────────────────────────────────────────────────────────────

/// Cores dos selos. Cada papel tem a sua, e ela não muda de tema: o disco é
/// sempre claro com o ícone escuro dentro, em qualquer fundo.
const Color _corContas = Color(0xFF8AB4F8);
const Color _corBalanco = Color(0xFFFDD663);
const Color _corReceitas = Color(0xFF81C995);
const Color _corDespesas = Color(0xFFE57373);
const Color _corEconomia = Color(0xFF5F7F8F);

const Color _cardEscuro = Color(0xFF161616);
const Color _rotuloEscuro = Color(0xFF9AA0A6);

const double _raioCard = 24;
const double _padCard = 16;
const double _vaoCard = 10;
const double _selo = 44;

class _MonthSummary extends StatelessWidget {
  final bool isDark;
  final HomeController ctrl;
  final SelectedMonthController mes;
  const _MonthSummary({
    required this.isDark,
    required this.ctrl,
    required this.mes,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? _rotuloEscuro : const Color(0xFF71717A);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    final card = isDark ? _cardEscuro : const Color(0xFFF7F7F8);

    return Obx(() {
      if (mes.carregando.value && mes.transacoes.isEmpty) {
        return _MonthSummaryShimmer(isDark: isDark);
      }

      // Tudo vem do mês do cabeçalho, nunca de DateTime.now(): trocar o mês lá
      // em cima recalcula estes cinco cards. O cálculo mora numa função pura,
      // testada em test/month_totals_test.dart.
      final t = computeTotals(
        mes.transacoes,
        mes.mesSelecionado.value,
        saldoDasContas: mes.saldoFinal.value,
        saldoPrevistoDasContas: mes.previsto.value,
      );

      final visivel = ctrl.isAmountVisible.value;
      final geracao = mes.geracao.value;
      String dinheiro(double v) => visivel ? Fmt.money(v) : 'R\$ •••';

      final monthSpent = t.despesas;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Cabeçalho da seção ───────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
            child: Row(
              children: [
                Text(
                  'Visão geral',
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                // O olho que esconde valores perdeu o botão quando o card de
                // saldo antigo saiu. Ele volta aqui: é a única ação que esta
                // seção tem para oferecer.
                PopupMenuButton<String>(
                  tooltip: 'Mais opções',
                  icon: Icon(Icons.more_horiz, color: textPrimary, size: 22),
                  color: isDark ? _cardEscuro : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  onSelected: (_) => ctrl.toggleVisibility(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'visibilidade',
                      child: Row(
                        children: [
                          Icon(
                            visivel
                                ? PhosphorIconsLight.eyeSlash
                                : PhosphorIconsLight.eye,
                            size: 18,
                            color: textPrimary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            visivel ? 'Ocultar valores' : 'Mostrar valores',
                            style: TextStyle(color: textPrimary, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── O grid ───────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _OverviewCard(
                          icone: PhosphorIconsBold.bank,
                          cor: _corContas,
                          rotulo: 'Contas',
                          valor: dinheiro(t.saldoContas),
                          previsto: dinheiro(t.saldoContasPrevisto),
                          geracao: geracao,
                          fundo: card,
                          textoPrimario: textPrimary,
                          textoApagado: textMuted,
                        ),
                      ),
                      const SizedBox(width: _vaoCard),
                      Expanded(
                        child: _OverviewCard(
                          icone: PhosphorIconsBold.arrowsDownUp,
                          cor: _corBalanco,
                          rotulo: 'Balanço',
                          valor: dinheiro(t.balanco),
                          previsto: dinheiro(t.balancoPrevisto),
                          geracao: geracao,
                          fundo: card,
                          textoPrimario: textPrimary,
                          textoApagado: textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: _vaoCard),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _OverviewCard(
                          icone: PhosphorIconsBold.plus,
                          cor: _corReceitas,
                          rotulo: 'Receitas',
                          valor: dinheiro(t.receitas),
                          previsto: dinheiro(t.receitasPrevistas),
                          geracao: geracao,
                          fundo: card,
                          textoPrimario: textPrimary,
                          textoApagado: textMuted,
                        ),
                      ),
                      const SizedBox(width: _vaoCard),
                      Expanded(
                        child: _OverviewCard(
                          icone: PhosphorIconsBold.minus,
                          cor: _corDespesas,
                          rotulo: 'Despesas',
                          valor: dinheiro(t.despesas),
                          previsto: dinheiro(t.despesasPrevistas),
                          geracao: geracao,
                          fundo: card,
                          textoPrimario: textPrimary,
                          textoApagado: textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: _vaoCard),
                _OverviewCard(
                  icone: PhosphorIconsBold.piggyBank,
                  cor: _corEconomia,
                  rotulo: 'Economia mensal',
                  valor: dinheiro(t.balanco),
                  previsto: dinheiro(t.balancoPrevisto),
                  geracao: geracao,
                  fundo: card,
                  textoPrimario: textPrimary,
                  textoApagado: textMuted,
                  larga: true,
                ),
              ],
            ),
          ),

          // ── Orçamento do mês ─────────────────────────────────────────────
          if (ctrl.monthlyBudget.value > 0) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _BudgetBar(
                spent: monthSpent,
                budget: ctrl.monthlyBudget.value,
                sym: ctrl.currencySymbol.value,
                isDark: isDark,
                oculto: !visivel,
              ),
            ),
          ],
          const SizedBox(height: 20),
          Showcase(
            key: Get.find<WalkthroughController>().quickActionsKey,
            title: 'Registre rápido',
            description:
                'Toque para lançar uma despesa ou receita em segundos, com categoria e observação.',
            tooltipBackgroundColor: AppColor.primary,
            textColor: Colors.white,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            descTextStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.5,
            ),
            targetShapeBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      label: 'Despesa',
                      color: AppColor.expense,
                      onTap: () => Get.to(() => const NewEntryScreen(
                          tipo: TransactionType.expense)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickAction(
                      label: 'Receita',
                      color: AppColor.income,
                      onTap: () => Get.to(() => const NewEntryScreen(
                          tipo: TransactionType.income)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

/// Um card da Visão geral. Os cinco usam este mesmo widget: o largo só muda
/// onde o previsto fica.
class _OverviewCard extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String rotulo;
  final String valor;
  final String previsto;

  /// Sobe a cada carga do mês. Serve de chave ao AnimatedSwitcher: sem ela, a
  /// troca de mês para um valor igual passaria sem animação nenhuma.
  final int geracao;

  final Color fundo;
  final Color textoPrimario;
  final Color textoApagado;
  final bool larga;

  const _OverviewCard({
    required this.icone,
    required this.cor,
    required this.rotulo,
    required this.valor,
    required this.previsto,
    required this.geracao,
    required this.fundo,
    required this.textoPrimario,
    required this.textoApagado,
    this.larga = false,
  });

  @override
  Widget build(BuildContext context) {
    final selo = Container(
      width: _selo,
      height: _selo,
      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      // O ícone é escuro sobre o disco claro: contraste alto sem pedir uma
      // segunda cor de texto.
      child: Icon(icone, size: 21, color: const Color(0xFF0A0A0A)),
    );

    final titulo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _ValorAnimado(
          texto: valor,
          geracao: geracao,
          style: TextStyle(
            color: textoPrimario,
            fontSize: 19,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          rotulo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: textoApagado, fontSize: 14),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(_padCard),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(_raioCard),
      ),
      child: larga
          ? Row(
              children: [
                selo,
                const SizedBox(width: 12),
                Expanded(child: titulo),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ValorAnimado(
                      texto: previsto,
                      geracao: geracao,
                      alinhamento: Alignment.centerRight,
                      style: TextStyle(
                        color: textoApagado,
                        fontSize: 18,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Previsto',
                      style: TextStyle(color: textoApagado, fontSize: 13),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    selo,
                    const SizedBox(width: 10),
                    Expanded(child: titulo),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Previsto',
                  style: TextStyle(color: textoApagado, fontSize: 13),
                ),
                const SizedBox(height: 1),
                _ValorAnimado(
                  texto: previsto,
                  geracao: geracao,
                  style: TextStyle(
                    color: textoApagado,
                    fontSize: 16,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Valor que troca com um fade curto quando o mês muda. `FittedBox` no lugar
/// de um tamanho fixo: "-R$ 128.499,20" cabe no mesmo card que "R$ 0,00",
/// inclusive numa tela estreita.
class _ValorAnimado extends StatelessWidget {
  final String texto;
  final int geracao;
  final TextStyle style;
  final Alignment alinhamento;

  const _ValorAnimado({
    required this.texto,
    required this.geracao,
    required this.style,
    this.alinhamento = Alignment.centerLeft,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      layoutBuilder: (atual, anteriores) => Stack(
        alignment: alinhamento,
        children: [...anteriores, if (atual != null) atual],
      ),
      child: FittedBox(
        key: ValueKey('$geracao|$texto'),
        fit: BoxFit.scaleDown,
        alignment: alinhamento,
        child: Text(texto, maxLines: 1, style: style),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Month summary shimmer skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _MonthSummaryShimmer extends StatelessWidget {
  final bool isDark;
  const _MonthSummaryShimmer({required this.isDark});

  /// Um card em branco, na mesma altura e no mesmo raio dos de verdade: a
  /// seção não muda de tamanho quando os números chegam.
  Widget _vazio({double altura = 116}) => Container(
        height: altura,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_raioCard),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF161616) : const Color(0xFFF4F4F5);
    final highlight =
        isDark ? const Color(0xFF232323) : const Color(0xFFE4E4E7);
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Container(
              height: 20,
              width: 140,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Row(children: [
                  Expanded(child: _vazio()),
                  const SizedBox(width: _vaoCard),
                  Expanded(child: _vazio()),
                ]),
                const SizedBox(height: _vaoCard),
                Row(children: [
                  Expanded(child: _vazio()),
                  const SizedBox(width: _vaoCard),
                  Expanded(child: _vazio()),
                ]),
                const SizedBox(height: _vaoCard),
                _vazio(altura: 76),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Os botões de lançar continuam desenhados: eles não dependem do mês.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                    child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10)))),
                const SizedBox(width: 10),
                Expanded(
                    child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10)))),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  final double spent;
  final double budget;
  final String sym;
  final bool isDark;
  final bool oculto;

  const _BudgetBar({
    required this.spent,
    required this.budget,
    required this.sym,
    required this.isDark,
    this.oculto = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (spent / budget).clamp(0.0, 1.0);
    final isOver = spent > budget;
    final barColor = isOver
        ? AppColor.expense
        : pct >= 0.8
            ? AppColor.warning
            : AppColor.income;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textMuted =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final trackColor = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Orçamento do mês',
                  style: TextStyle(
                      color: textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              const Spacer(),
              Text(
                oculto
                    ? (isOver ? 'acima do limite' : 'dentro do limite')
                    : isOver
                        ? '$sym${Fmt.integer(spent - budget)} acima'
                        : 'restam $sym${Fmt.integer(budget - spent)}',
                style: TextStyle(
                    color: barColor, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor:
                  isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                  oculto
                      ? '$sym ••• gastos'
                      : '$sym${Fmt.integer(spent)} gastos',
                  style: TextStyle(color: textMuted, fontSize: 11)),
              const Spacer(),
              Text(oculto ? 'de $sym •••' : 'de $sym${Fmt.integer(budget)}',
                  style: TextStyle(
                      color: textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.15)),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Insights shimmer skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsShimmer extends StatelessWidget {
  final bool isDark;
  const _InsightsShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF4F4F5);
    final highlight =
        isDark ? const Color(0xFF2A2A3E) : const Color(0xFFE4E4E7);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Container(
                height: 14,
                width: 70,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6))),
          ),
          SizedBox(
            height: 148,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: 3,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, __) => Container(
                width: 240,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: divColor),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Budget limits banner — shows at-risk category limits (≥75% spent)
// ─────────────────────────────────────────────────────────────────────────────

class _BudgetAlertsBanner extends StatelessWidget {
  final bool isDark;
  const _BudgetAlertsBanner({required this.isDark});

  static const _catColors = {
    'Alimentação': Color(0xFFEAB308),
    'Mercado': Color(0xFF22C55E),
    'Transporte': Color(0xFF8B5CF6),
    'Contas': Color(0xFFF97316),
    'Saúde': Color(0xFFEF4444),
    'Carro': Color(0xFF6366F1),
    'Compras': Color(0xFFEC4899),
    'Lazer': Color(0xFF14B8A6),
    'Investimentos': Color(0xFF3B82F6),
    'Educação': Color(0xFF8B5CF6),
    'Viagem': Color(0xFF06B6D4),
    'Presentes': Color(0xFFFF7849),
    'Assinaturas': Color(0xFFA855F7),
    'Outros': Color(0xFF71717A),
    'All': AppColor.primary,
  };

  static PhosphorIconData _catIcon(String category) {
    switch (category) {
      case 'Alimentação':
        return PhosphorIconsLight.forkKnife;
      case 'Mercado':
        return PhosphorIconsLight.shoppingCart;
      case 'Transporte':
        return PhosphorIconsLight.bus;
      case 'Carro':
        return PhosphorIconsLight.car;
      case 'Compras':
        return PhosphorIconsLight.bag;
      case 'Contas':
        return PhosphorIconsLight.lightning;
      case 'Saúde':
        return PhosphorIconsLight.pill;
      case 'Lazer':
        return PhosphorIconsLight.filmSlate;
      case 'Viagem':
        return PhosphorIconsLight.airplane;
      case 'Investimentos':
        return PhosphorIconsLight.trendUp;
      case 'Educação':
        return PhosphorIconsLight.graduationCap;
      case 'Assinaturas':
        return PhosphorIconsLight.receipt;
      case 'Presentes':
        return PhosphorIconsLight.gift;
      case 'Outros':
        return PhosphorIconsLight.tag;
      default:
        return PhosphorIconsLight.chartBar;
    }
  }

  @override
  Widget build(BuildContext context) {
    GoalsController goalsCtrl;
    try {
      goalsCtrl = Get.find<GoalsController>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final trackColor = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    final sym = Get.find<HomeController>().currencySymbol.value;

    return Obx(() {
      final atRisk = goalsCtrl.goals.where((g) {
        final spent = goalsCtrl.currentSpending(g);
        return g.limitAmount > 0 && spent / g.limitAmount >= 0.75;
      }).toList()
        ..sort((a, b) {
          final pa = goalsCtrl.currentSpending(a) / a.limitAmount;
          final pb = goalsCtrl.currentSpending(b) / b.limitAmount;
          return pb.compareTo(pa); // highest % first
        });

      if (atRisk.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text('Alertas de orçamento',
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ),
          ...atRisk.map((g) {
            final spent = goalsCtrl.currentSpending(g);
            final pct = (spent / g.limitAmount).clamp(0.0, 1.0);
            final isOver = spent >= g.limitAmount;
            final barColor = isOver
                ? AppColor.expense
                : pct >= 0.9
                    ? AppColor.warning
                    : AppColor.income;
            final catColor = _catColors[g.category] ?? AppColor.primary;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: barColor.withValues(alpha: 0.35), width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: PhosphorIcon(
                              _catIcon(g.category),
                              size: 15,
                              color: catColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            g.category == 'All' ? 'Total gasto' : g.category,
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: barColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            isOver
                                ? 'Acima do limite'
                                : '${(pct * 100).toInt()}% used',
                            style: TextStyle(
                                color: barColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 5,
                        backgroundColor: trackColor,
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '$sym${Fmt.integer(spent)} spent',
                          style: TextStyle(color: textMuted, fontSize: 11),
                        ),
                        const Spacer(),
                        Text(
                          'de $sym${Fmt.integer(g.limitAmount)} ${g.period == 'monthly' ? 'por mês' : 'por semana'}',
                          style: TextStyle(
                              color: textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Urgent savings goals banner
// ─────────────────────────────────────────────────────────────────────────────

class _UrgentGoalsBanner extends StatelessWidget {
  final bool isDark;
  const _UrgentGoalsBanner({required this.isDark});

  @override
  Widget build(BuildContext context) {
    SavingsController savingsCtrl;
    try {
      savingsCtrl = Get.find<SavingsController>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);

    return Obx(() {
      final goals = savingsCtrl.goals.toList(); // trigger reactivity
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final urgent = goals.where((g) {
        if (g.targetDate == null) return false;
        if (g.savedAmount >= g.targetAmount) return false;
        final deadline = DateTime(
            g.targetDate!.year, g.targetDate!.month, g.targetDate!.day);
        final daysLeft = deadline.difference(today).inDays;
        return daysLeft >= 0 && daysLeft <= 7;
      }).toList()
        ..sort((a, b) {
          final da = DateTime(
              a.targetDate!.year, a.targetDate!.month, a.targetDate!.day);
          final db = DateTime(
              b.targetDate!.year, b.targetDate!.month, b.targetDate!.day);
          return da.compareTo(db);
        });

      if (urgent.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text('Prazos próximos',
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ),
          ...urgent.map((g) => _UrgentGoalTile(goal: g, isDark: isDark)),
          const SizedBox(height: 8),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

class _UrgentGoalTile extends StatelessWidget {
  final SavingsGoal goal;
  final bool isDark;
  const _UrgentGoalTile({required this.goal, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final trackColor = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final sym = Get.find<HomeController>().currencySymbol.value;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final deadline = DateTime(
        goal.targetDate!.year, goal.targetDate!.month, goal.targetDate!.day);
    final daysLeft = deadline.difference(today).inDays;

    final urgencyColor = daysLeft == 0
        ? AppColor.expense
        : daysLeft == 1
            ? AppColor.warning
            : AppColor.primary;

    final urgencyLabel = daysLeft == 0
        ? 'Vence hoje'
        : daysLeft == 1
            ? 'Vence amanhã'
            : '$daysLeft days left';

    final pct = (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0);
    final remaining = goal.targetAmount - goal.savedAmount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: urgencyColor.withValues(alpha: 0.35), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(goal.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(goal.name,
                      style: TextStyle(
                          color: textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: urgencyColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(urgencyLabel,
                      style: TextStyle(
                          color: urgencyColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 5,
                backgroundColor: trackColor,
                valueColor: AlwaysStoppedAnimation<Color>(urgencyColor),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text('${(pct * 100).toInt()}% funded',
                    style: TextStyle(color: textMuted, fontSize: 11)),
                const Spacer(),
                Text('$sym${Fmt.integer(remaining)} to go',
                    style: TextStyle(
                        color: urgencyColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
