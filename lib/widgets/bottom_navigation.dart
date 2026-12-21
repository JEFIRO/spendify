import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/groups_controller/groups_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/walkthrough_controller.dart';
import 'package:spendify/view/goals/goals_screen.dart';
import 'package:spendify/view/home/home_screen.dart';
import 'package:spendify/view/profile/profile_screen.dart';
import 'package:spendify/view/splits/splits_screen.dart';
import 'package:spendify/view/wallet/statistics_screen.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/view/finance/accounts_screen.dart';
import 'package:spendify/widgets/app_drawer.dart';
import 'package:spendify/widgets/app_shell_keys.dart';

class BottomNav extends StatefulWidget {
  const BottomNav({super.key});

  @override
  State<BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends State<BottomNav> {
  int _current = 0;
  bool _showcaseTriggered = false;
  bool _dialOpen = false;
  bool _dialVisible = false;

  final List<Widget> _screens = const [
    HomeScreen(),
    StatisticsScreen(),
    GoalsScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<GoalsController>()) Get.put(GoalsController());
    if (!Get.isRegistered<SavingsController>()) Get.put(SavingsController());
    if (!Get.isRegistered<GroupsController>())
      Get.put(GroupsController(), permanent: true);
    if (!Get.isRegistered<WalkthroughController>()) {
      Get.put(WalkthroughController());
    }
  }

  void _toggleDial() {
    HapticFeedback.mediumImpact();
    if (_dialOpen) {
      _closeDial();
      return;
    }
    setState(() {
      _dialVisible = true;
      _dialOpen = true;
    });
  }

  void _closeDial() {
    if (!_dialVisible) return;
    setState(() => _dialOpen = false);
    Future.delayed(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      if (_dialOpen) return; // reopened
      setState(() => _dialVisible = false);
    });
  }

  void _addExpense() {
    _closeDial();
    Get.to(() => const NewEntryScreen(tipo: TransactionType.expense));
  }

  void _addIncome() {
    _closeDial();
    Get.to(() => const NewEntryScreen(tipo: TransactionType.income));
  }

  void _addTransfer() {
    _closeDial();
    // A tela de contas é onde a transferência mora: ela já lista as contas
    // com saldo e abre a folha de transferir.
    Get.to(() => const AccountsScreen(abrirTransferencia: true),
        transition: Transition.cupertino);
  }

  void _addSplitBill() {
    _closeDial();
    // Splits is not a bottom-tab destination; open it as a flow.
    Get.to(() => const SplitsScreen(), transition: Transition.cupertino);
  }

  void _maybeStartShowcase(BuildContext ctx) {
    if (_showcaseTriggered) return;
    _showcaseTriggered = true;
    // Capture showcase state before the async gap to avoid stale context
    final showcaseState = ShowCaseWidget.of(ctx);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final ctrl = Get.find<WalkthroughController>();
      if (await ctrl.shouldShow()) {
        if (mounted) showcaseState.startShowCase(ctrl.orderedKeys);
        ctrl.markShown();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ShowCaseWidget(
      blurValue: 2,
      onFinish: () {},
      builder: (showcaseCtx) {
        _maybeStartShowcase(showcaseCtx);
        return Scaffold(
          key: appScaffoldKey,
          extendBody: true,
          // A gaveta recebeu os destinos da barra inferior. Ela mora aqui, e
          // não na home, porque é daqui que se troca de tela.
          drawer: AppDrawer(
            atual: _current,
            aoEscolher: (i) {
              _closeDial();
              if (i == _current) return;
              setState(() => _current = i);
            },
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          floatingActionButton: _BotaoDeLancar(
            aberto: _dialOpen,
            onTap: _toggleDial,
          ),
          body: Stack(
            children: [
              GestureDetector(
                onTap: _closeDial,
                behavior: HitTestBehavior.translucent,
                child: IndexedStack(index: _current, children: _screens),
              ),
              if (_dialVisible)
                Positioned.fill(
                  child: _AddSpeedDial(
                    isDark: isDark,
                    open: _dialOpen,
                    onClose: _closeDial,
                    onExpense: _addExpense,
                    onIncome: _addIncome,
                    onSplitBill: _addSplitBill,
                    onTransfer: _addTransfer,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
// ── Botão de lançar ───────────────────────────────────────────────────────────

/// O "+" que era o miolo da barra inferior, agora flutuando no canto. Mesma
/// cor, mesmo gesto: abre o leque de lançamentos.
class _BotaoDeLancar extends StatelessWidget {
  final bool aberto;
  final VoidCallback onTap;

  const _BotaoDeLancar({required this.aberto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Showcase(
      key: Get.find<WalkthroughController>().addBtnKey,
      title: 'Lançar um movimento',
      description:
          'Toque no + a qualquer momento para registrar uma despesa ou receita.',
      targetShapeBorder: const CircleBorder(),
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
      child: FloatingActionButton(
        onPressed: onTap,
        backgroundColor: AppColor.primary,
        foregroundColor: Colors.white,
        elevation: 6,
        shape: const CircleBorder(),
        child: AnimatedRotation(
          duration: const Duration(milliseconds: 220),
          turns: aberto ? 0.125 : 0.0, // 45°
          child: const Icon(Icons.add, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

// ── Add speed dial overlay ────────────────────────────────────────────────────

class _AddSpeedDial extends StatelessWidget {
  final bool isDark;
  final bool open;
  final VoidCallback onClose;
  final VoidCallback onExpense;
  final VoidCallback onSplitBill;
  final VoidCallback onIncome;
  final VoidCallback onTransfer;

  const _AddSpeedDial({
    required this.isDark,
    required this.open,
    required this.onClose,
    required this.onExpense,
    required this.onSplitBill,
    required this.onIncome,
    required this.onTransfer,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final scrim = Colors.black.withValues(alpha: isDark ? 0.60 : 0.40);

    // O leque sai de onde o botão está: canto inferior direito.
    final baseBottom = bottomPad + 16 + 56;

    return Stack(
      children: [
        // Tap-to-dismiss scrim with backdrop blur
        GestureDetector(
          onTap: onClose,
          behavior: HitTestBehavior.opaque,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: open ? 1.0 : 0.0,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(color: scrim),
            ),
          ),
        ),

        // Ações, empilhadas acima do botão
        Positioned(
          left: 0,
          right: 20,
          bottom: baseBottom,
          child: SizedBox(
            height: 300,
            child: Stack(
              alignment: Alignment.bottomRight,
              clipBehavior: Clip.none,
              children: [
                ..._montarSlots(open),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Distribui as ações num arco, de acordo com quantas existem. O arco é
  /// recalculado porque "Dividir conta" pode estar desligada pela flag: com
  /// posição fixa, desligá-la deixaria um buraco no meio.
  List<Widget> _montarSlots(bool open) {
    final acoes = <_DialAction>[
      _DialAction(
        icon: PhosphorIconsLight.receipt,
        label: 'Despesa',
        color: AppColor.expense,
        onTap: onExpense,
      ),
      if (FeatureFlags.groupSplits)
        _DialAction(
          icon: PhosphorIconsLight.usersThree,
          label: 'Dividir conta',
          color: AppColor.primary,
          onTap: onSplitBill,
        ),
      _DialAction(
        icon: PhosphorIconsLight.money,
        label: 'Receita',
        color: AppColor.income,
        onTap: onIncome,
      ),
      _DialAction(
        icon: PhosphorIconsLight.arrowsLeftRight,
        label: 'Transferência',
        color: AppColor.primary,
        onTap: onTransfer,
      ),
    ];

    // Em coluna acima do botão, não mais em arco: no canto da tela o arco
    // encavalava os rótulos uns nos outros.
    const passo = 68.0;
    final n = acoes.length;
    return List<Widget>.generate(n, (i) {
      return _RadialSlot(
        open: open,
        delayMs: 40 * i,
        dx: 0,
        dy: -passo * (i + 1),
        child: acoes[i],
      );
    });
  }
}

class _RadialSlot extends StatefulWidget {
  final bool open;
  final int delayMs;
  final double dx;
  final double dy;
  final Widget child;

  const _RadialSlot({
    required this.open,
    required this.delayMs,
    required this.dx,
    required this.dy,
    required this.child,
  });

  @override
  State<_RadialSlot> createState() => _RadialSlotState();
}

class _RadialSlotState extends State<_RadialSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _anim = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    );
    if (widget.open) {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void didUpdateWidget(_RadialSlot old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    if (widget.open) {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    } else {
      _ctrl.reverse();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final t = _anim.value;
        return Transform.translate(
          offset: Offset(widget.dx * t, widget.dy * t),
          child: Transform.scale(
            scale: 0.65 + 0.35 * t,
            child: Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

class _DialAction extends StatelessWidget {
  final PhosphorIconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _DialAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.45),
                  blurRadius: 16,
                  spreadRadius: 1,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: PhosphorIcon(icon, color: Colors.white, size: 23),
            ),
          ),
        ],
      ),
    );
  }
}
