// O `Obx` de quem divide a tela com outros.
//
// Os cards do Início dependem todos do mês. Com `Obx`, os sete se refazem no
// mesmo quadro; com este, um em cada, de cima para baixo. Até a sua vez, o card
// segue inteiro como estava: ele lê tudo de uma vez, na hora em que se refaz.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:spendify/services/um_por_quadro.dart';

class ObxNaVez extends StatefulWidget {
  final Widget Function() builder;

  const ObxNaVez(this.builder, {super.key});

  @override
  State<ObxNaVez> createState() => _ObxNaVezState();
}

class _ObxNaVezState extends State<ObxNaVez> {
  final _lidos = RxNotifier<Object?>();
  late final StreamSubscription<Object?> _ouvinte;

  @override
  void initState() {
    super.initState();
    _ouvinte = _lidos.listen((_) => UmPorQuadro.entrar(_refazer));
  }

  void _refazer() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    UmPorQuadro.sair(_refazer);
    _ouvinte.cancel();
    _lidos.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RxInterface.notifyChildren(_lidos, widget.builder);
}
