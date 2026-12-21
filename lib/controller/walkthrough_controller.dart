import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WalkthroughController extends GetxController {
  // Keys for each showcase target (in order of presentation)
  final GlobalKey balanceKey = GlobalKey();
  final GlobalKey quickActionsKey = GlobalKey();
  final GlobalKey addBtnKey = GlobalKey();

  /// O hambúrguer da home. Entrou no tour quando a barra inferior virou
  /// gaveta: sem isto, ninguém descobre para onde foram Relatórios e Metas.
  final GlobalKey menuKey = GlobalKey();

  /// Ficaram sem alvo montado quando a barra inferior saiu. Continuam aqui
  /// para não quebrar quem as referencia, mas fora da ordem do tour.
  final GlobalKey statsNavKey = GlobalKey();
  final GlobalKey goalsNavKey = GlobalKey();

  static const _prefKey = 'walkthrough_shown_v1';

  /// Só alvos que estão de fato montados na tela inicial. Um alvo ausente
  /// trava o showcase no meio, e `balanceKey` perdeu o card de saldo antigo.
  List<GlobalKey> get orderedKeys => [
        menuKey,
        quickActionsKey,
        addBtnKey,
      ];

  Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_prefKey) ?? false);
  }

  Future<void> markShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, true);
  }
}
