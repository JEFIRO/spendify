// Esticar e voltar, em vez de descolar.
//
// Com BouncingScrollPhysics o conteúdo inteiro escorregava para baixo no topo,
// e abria um vão entre o gráfico e a Visão geral. Aqui a rolagem é travada
// (ClampingScrollPhysics, escolhida por quem usa este widget) e o excesso do
// gesto vira só um esticão vertical: a borda de cima fica onde está, colada no
// gráfico, e o conteúdo se alonga para baixo. Ao soltar, volta em 250ms.

import 'package:flutter/material.dart';

class EsticaNoOverscroll extends StatefulWidget {
  final Widget child;

  /// Onde a borda de cima fica ancorada, medida do topo deste widget. Na home
  /// é a altura do cabeçalho fixo: o conteúdo cresce a partir dali, nunca a
  /// partir do topo da tela, senão ele se descolaria do gráfico.
  final double ancoraDoTopo;

  /// Quanto o conteúdo pode esticar no topo. 0.03 = 3%.
  final double esticoMaximo;

  /// O estico do fim da lista é ainda mais discreto.
  final double esticoMaximoNoFim;

  const EsticaNoOverscroll({
    super.key,
    required this.child,
    this.ancoraDoTopo = 0,
    this.esticoMaximo = 0.03,
    this.esticoMaximoNoFim = 0.015,
  });

  @override
  State<EsticaNoOverscroll> createState() => _EsticaNoOverscrollState();
}

class _EsticaNoOverscrollState extends State<EsticaNoOverscroll>
    with SingleTickerProviderStateMixin {
  late final AnimationController _volta;

  /// Excesso acumulado no gesto, em pixels. Negativo é no topo.
  double _excesso = 0;

  /// Escala de onde a animação de volta partiu.
  double _escalaAoSoltar = 1;

  final ValueNotifier<double> _estico = ValueNotifier(1);

  /// Quanto resistir: 120px de arrasto já chegam perto do limite. A curva é
  /// exponencial, então o começo responde e o fim trava.
  static const double _resistencia = 120;

  @override
  void initState() {
    super.initState();
    _volta = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(_publicar);
  }

  @override
  void dispose() {
    _volta.removeListener(_publicar);
    _volta.dispose();
    _estico.dispose();
    super.dispose();
  }

  /// A escala viaja por um ValueNotifier, não por setState: só o Transform é
  /// reconstruído a cada frame do gesto. Com setState, a tela inteira — lista,
  /// cards e gráfico — era reconstruída 60 vezes por segundo.
  void _publicar() => _estico.value = _escala;

  /// 1.0 em repouso; cresce até 1 + máximo, com resistência progressiva.
  double get _escala {
    if (_volta.isAnimating) {
      final t = Curves.easeOutCubic.transform(_volta.value);
      return 1 + (_escalaAoSoltar - 1) * (1 - t);
    }
    if (_excesso == 0) return 1;
    final limite =
        _excesso < 0 ? widget.esticoMaximo : widget.esticoMaximoNoFim;
    final bruto = _excesso.abs() / _resistencia;
    // 1 - e^-x: responde logo e satura perto do limite, sem degrau.
    final progresso = 1 - (1 / (1 + bruto * bruto + bruto));
    return 1 + limite * progresso;
  }

  bool get _noTopo => _excesso < 0 || (_volta.isAnimating && _ancoradoNoTopo);
  bool _ancoradoNoTopo = true;

  void _soltar() {
    if (_excesso == 0) return;
    _escalaAoSoltar = _escala;
    _ancoradoNoTopo = _excesso < 0;
    _excesso = 0;
    _volta.forward(from: 0);
    _publicar();
  }

  bool _aoRolar(ScrollNotification n) {
    if (n.depth != 0) return false;

    if (n is OverscrollNotification) {
      // Só o arrasto estica. O excesso que vem do embalo (fling) seria um
      // solavanco, e o pedido era um efeito sutil.
      if (n.dragDetails == null) return false;
      _volta.stop();
      _excesso += n.overscroll;
      _ancoradoNoTopo = _excesso < 0;
      _publicar();
      return false;
    }

    if (n is ScrollEndNotification || n is ScrollStartNotification) {
      _soltar();
      return false;
    }

    // Voltou a rolar de verdade: desfaz o estico na hora.
    if (n is ScrollUpdateNotification && _excesso != 0) {
      _soltar();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _aoRolar,
      // Sem o brilho do Android por cima: aqui quem responde ao excesso é o
      // próprio conteúdo.
      child: ScrollConfiguration(
        behavior: const _SemIndicador(),
        // A árvore é sempre a mesma, com ou sem estico. Trocar entre o filho
        // nu e o filho dentro do Transform dava outro pai ao Scrollable, que
        // então era recriado: a rolagem voltava ao topo a cada esticão, e o
        // cabeçalho ficava recolhido sobre uma lista que já estava no começo.
        child: LayoutBuilder(
          builder: (context, limites) {
            // No topo, a âncora é a borda de baixo do cabeçalho. No fim da
            // lista, é a borda de baixo da tela.
            return ValueListenableBuilder<double>(
              valueListenable: _estico,
              // O filho atravessa o builder intacto: só a matriz muda.
              child: widget.child,
              builder: (context, escala, filho) => Transform(
                transform: Matrix4.diagonal3Values(1, escala, 1),
                origin: Offset(
                  0,
                  _noTopo ? widget.ancoraDoTopo : limites.maxHeight,
                ),
                child: filho,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SemIndicador extends ScrollBehavior {
  const _SemIndicador();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}
