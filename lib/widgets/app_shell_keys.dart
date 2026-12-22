import 'package:flutter/material.dart';

/// Chave do Scaffold que segura o app inteiro (o de `BottomNav`).
///
/// A gaveta mora nele, mas quem a abre é o hambúrguer lá dentro da home, num
/// Scaffold próprio — `Scaffold.of(context)` acharia o errado. Uma chave de
/// nível de app resolve sem fazer a home importar a casca, o que daria ciclo.
final GlobalKey<ScaffoldState> appScaffoldKey = GlobalKey<ScaffoldState>();

/// Avisa a home quando o cliente volta para ela. Só páginas inteiras contam:
/// fechar um diálogo ou um bottom sheet não é "voltar".
final RouteObserver<PageRoute<dynamic>> observadorDeRotas =
    RouteObserver<PageRoute<dynamic>>();

void abrirGaveta() => appScaffoldKey.currentState?.openDrawer();
