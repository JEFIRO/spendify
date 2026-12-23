import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/permanentes.dart';
import 'package:spendify/view/monthly/monthly_summary_header.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';
import 'package:spendify/view/monthly/monthly_transaction_list.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/controller/walkthrough_controller.dart';
import 'package:spendify/model/monthly/month_totals.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/wallet/entry_list_screen.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/services/insights_service.dart';
import 'package:shimmer/shimmer.dart';
import 'package:spendify/view/wallet/sms_import_screen.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/widgets/app_shell_keys.dart';
import 'package:spendify/widgets/estica_no_overscroll.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/view/home/components/accounts_card.dart';
import 'package:spendify/view/home/components/cards_card.dart';
import 'package:spendify/view/home/components/back_to_top_button.dart';
import 'package:spendify/view/home/components/category_expenses_card.dart';
import 'package:spendify/view/home/components/latest_expenses_card.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/savings_card.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeController ctrl;
  late final SelectedMonthController mes;
  late final ResumoCardsController cards;

  /// Âncora do primeiro sliver. O botão "voltar ao topo" rola até ela — a home
  /// não tem ScrollController, pelo motivo explicado em `_deslocamento`.
  final GlobalKey _topo = GlobalKey();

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
    final jaExistia = Get.isRegistered<SelectedMonthController>();
    mes = jaExistia
        ? Get.find<SelectedMonthController>()
        : Get.put(SelectedMonthController(), permanent: true);
    // O controlador sobrevive à home. Quem chega por um login novo, ou volta
    // ao Início pela gaveta, precisa de números novos. Fora do build porque a
    // carga já mexe em estado observado.
    if (jaExistia) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _conferir());
    }
    // Preferências dos cards do Resumo (quais estão visíveis, quais estão
    // recolhidos) e as categorias de onde a rosca tira cor e ícone.
    cards = ResumoCardsController.instancia;
  }

  /// Voltou de outra tela. O que se grava no app já refaz sozinho quem o leu;
  /// aqui só falta saber se algo mudou por fora, em outro aparelho.
  void _conferir() {
    if (!mounted) return;
    for (final c in [...permanentes, ctrl]) {
      c.conferir();
    }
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

    final recuos = MediaQuery.paddingOf(context);
    final recuoDoTopo = recuos.top;
    final alturaDoCabecalho =
        recuoDoTopo + MonthlyTokens.alturaBarra + MonthlySummaryBody.altura;

    return Scaffold(
      backgroundColor: fundo,
      body: Stack(
        children: [
          // Posicionado: solto, daria à pilha o tamanho dele, que é zero.
          Positioned(top: 0, left: 0, child: _AoVoltar(fazer: _conferir)),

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
                        key: _topo,
                        child: SizedBox(height: alturaDoCabecalho),
                      ),

                      // Do mês selecionado
                      SliverToBoxAdapter(
                        child:
                            _MonthSummary(isDark: isDark, ctrl: ctrl, mes: mes),
                      ),
                      SliverToBoxAdapter(
                          child: _BudgetAlertsBanner(isDark: isDark)),
                      SliverToBoxAdapter(
                          child: _UrgentGoalsBanner(isDark: isDark)),

                      // ── Os quatro cards do mês selecionado ─────────────
                      // Na ordem combinada, e todos lendo o MESMO mês do
                      // cabeçalho: nenhum recebe mês por parâmetro, de modo
                      // que não há como um deles mostrar outro.
                      //
                      // Cada um é um sliver próprio, e não um Column dentro de
                      // um: assim o Flutter reconstrói só o card cujo Obx
                      // mudou, em vez dos quatro juntos.
                      SliverToBoxAdapter(
                        child: Obx(
                          () => CardDeContas(
                            valoresVisiveis: ctrl.isAmountVisible.value,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Obx(
                          () => CardDeCartoes(
                            valoresVisiveis: ctrl.isAmountVisible.value,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Obx(
                          () => CardDeEconomiaMensal(
                            valoresVisiveis: ctrl.isAmountVisible.value,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Obx(
                          () => CardDeUltimasDespesas(
                            valoresVisiveis: ctrl.isAmountVisible.value,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Obx(
                          () => CardDeDespesasPorCategoria(
                            valoresVisiveis: ctrl.isAmountVisible.value,
                          ),
                        ),
                      ),

                      // De volta ao mês selecionado: os lançamentos
                      ObxNaVez(() {
                        if (mes.esperando) {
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

                      // Folga para o FAB "+" e para o botão de voltar ao topo
                      // nunca cobrirem o último card.
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 80 +
                              BotaoVoltarAoTopo.tamanho +
                              12 +
                              recuos.bottom,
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

          // ── Voltar ao topo ───────────────────────────────────────────────
          // Acima do FAB "+", nunca sobre ele: 16 da borda + 56 do FAB + 12 de
          // respiro, mais o recuo do sistema.
          BotaoVoltarAoTopo(
            deslocamento: _deslocamento,
            chaveDoTopo: _topo,
            recuoDeBaixo: 16 + 56 + 12 + recuos.bottom,
          ),
        ],
      ),
    );
  }
}

/// Chama [fazer] quando a tela que estava por cima sai.
///
/// Um widget à parte porque perguntar pela rota inscreve quem pergunta em tudo
/// o que muda nela. Feita pela própria tela, a pergunta a reconstruía inteira
/// debaixo de cada tela, folha ou diálogo que abrisse.
class _AoVoltar extends StatefulWidget {
  final VoidCallback fazer;

  const _AoVoltar({required this.fazer});

  @override
  State<_AoVoltar> createState() => _AoVoltarState();
}

class _AoVoltarState extends State<_AoVoltar> with RouteAware {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rota = ModalRoute.of(context);
    if (rota is PageRoute) observadorDeRotas.subscribe(this, rota);
  }

  @override
  void didPopNext() => widget.fazer();

  @override
  void dispose() {
    observadorDeRotas.unsubscribe(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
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
    final recuoDoTopo = MediaQuery.paddingOf(context).top;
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
                    // Sem teto: o corpo assume a altura que pedir e o
                    // ClipRect acima corta o que nao couber. Com teto, um
                    // conteudo 4 px mais alto que a constante virava a faixa
                    // listrada de overflow em cima do grafico — era assim no
                    // Galaxy A11. Cortar em silencio e feio; pintar a faixa
                    // amarela na home do cliente e pior.
                    maxHeight: double.infinity,
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      // Some mais depressa do que encolhe, para não ficar uma
                      // faixa de gráfico cortada pendurada na barra. O fundo
                      // por cima dá a mesma cor que a transparência daria, sem
                      // compor o gráfico à parte a cada pixel de rolagem.
                      decoration: BoxDecoration(
                        color: fundo.withValues(
                            alpha: 1 - (abertura * 1.6).clamp(0.0, 1.0)),
                      ),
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

    return ObxNaVez(() {
      // Sem as contas, o card "Contas" mostraria outra soma até elas chegarem.
      if (mes.esperando || AccountsMonthController.instancia.esperando) {
        return _MonthSummaryShimmer(isDark: isDark);
      }

      // Tudo vem do mês do cabeçalho, nunca de DateTime.now(): trocar o mês lá
      // em cima recalcula estes cinco cards. O cálculo mora numa função pura,
      // testada em test/month_totals_test.dart.
      //
      // O card "Contas" sai de `computeAccountMonth`, a mesma função das telas
      // de conta — é o que faz o número daqui bater com o de lá. Só as contas
      // com "Exibir na tela de Resumo" entram.
      final contas = AccountsMonthController.instancia;
      contas.geracao.value; // o Obx precisa reagir à carga das contas
      final resumoDasContas = contas.totaisDoResumo;

      // Sem nenhuma conta cadastrada não há o que somar: aí vale o saldo
      // consolidado do ledger, que é o que a home mostrava antes de existir
      // conta nenhuma.
      final semContas = resumoDasContas.registros == 0;

      final t = computeTotals(
        mes.transacoes,
        mes.mesSelecionado.value,
        saldoDasContas:
            semContas ? mes.saldoFinal.value : resumoDasContas.saldoAtual,
        saldoPrevistoDasContas:
            semContas ? mes.previsto.value : resumoDasContas.saldoPrevisto,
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
                  onSelected: (valor) {
                    if (valor == 'cards') {
                      ResumoCardsController.instancia.mostrarTodos();
                    } else {
                      ctrl.toggleVisibility();
                    }
                  },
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
                    // Só aparece quando há o que trazer de volta. Sem esta
                    // opção, "Ocultar card" seria um caminho sem volta.
                    if (ResumoCardsController.instancia.temCardOculto)
                      PopupMenuItem(
                        value: 'cards',
                        child: Row(
                          children: [
                            Icon(
                              PhosphorIconsLight.squaresFour,
                              size: 18,
                              color: textPrimary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Mostrar cards ocultos',
                              style:
                                  TextStyle(color: textPrimary, fontSize: 14),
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
                          aoTocar: () => Get.to(() => const ContasScreen()),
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
                          aoTocar: () => Get.to(() => const EntryListScreen(
                              tipo: TransactionType.income)),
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
                          aoTocar: () => Get.to(() => const EntryListScreen(
                              tipo: TransactionType.expense)),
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

  /// Receitas e Despesas levam à sua lista; os outros cards não levam a
  /// lugar nenhum, e por isso nem ficam tocáveis.
  final VoidCallback? aoTocar;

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
    this.aoTocar,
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
        QuantiaAnimada(
          texto: valor,
          geracao: geracao,
          alinhamento: Alignment.centerLeft,
          estilo: TextStyle(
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

    final corpo = Container(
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
                    QuantiaAnimada(
                      texto: previsto,
                      geracao: geracao,
                      alinhamento: Alignment.centerRight,
                      estilo: TextStyle(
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
                QuantiaAnimada(
                  texto: previsto,
                  geracao: geracao,
                  alinhamento: Alignment.centerLeft,
                  estilo: TextStyle(
                    color: textoApagado,
                    fontSize: 16,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
    );

    if (aoTocar == null) return corpo;
    return Semantics(
      button: true,
      label: 'Abrir $rotulo',
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(_raioCard),
        child: corpo,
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
                                : '${(pct * 100).toInt()}% usado',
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
                          '$sym${Fmt.integer(spent)} gastos',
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
            : 'Faltam $daysLeft dias';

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
                Text('${(pct * 100).toInt()}% guardado',
                    style: TextStyle(color: textMuted, fontSize: 11)),
                const Spacer(),
                Text('Faltam $sym${Fmt.integer(remaining)}',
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
