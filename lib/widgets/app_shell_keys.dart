import 'package:flutter/material.dart';

/// Chave do Scaffold que segura o app inteiro (o de `BottomNav`).
///
/// A gaveta mora nele, mas quem a abre é o hambúrguer lá dentro da home, num
/// Scaffold próprio — `Scaffold.of(context)` acharia o errado. Uma chave de
/// nível de app resolve sem fazer a home importar a casca, o que daria ciclo.
final GlobalKey<ScaffoldState> appScaffoldKey = GlobalKey<ScaffoldState>();

void abrirGaveta() => appScaffoldKey.currentState?.openDrawer();
