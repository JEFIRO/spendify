// A tela que está à vista quando o cliente age.
//
// Uma ação muda números no app inteiro. Refazer todos no quadro do toque o
// atrasaria: a tela aberta por cima muda primeiro, e as de trás vêm nos quadros
// seguintes (services/mudancas.dart).

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:spendify/services/mudancas.dart';

class NaFrente extends StatefulWidget {
  /// Refaz o que esta tela mostra. Nulo quando ela não mostra o que a ação muda,
  /// como um formulário que só precisa fechar.
  final void Function()? refazer;
  final Widget child;

  const NaFrente({super.key, this.refazer, required this.child});

  @override
  State<NaFrente> createState() => _NaFrenteState();
}

class _NaFrenteState extends State<NaFrente> {
  late final Worker _mudancas;

  @override
  void initState() {
    super.initState();
    _mudancas =
        Mudancas.instancia.aoMudar(widget.refazer ?? _nada, telaAberta: true);
  }

  static void _nada() {}

  @override
  void dispose() {
    _mudancas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
