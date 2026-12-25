// O voltar do Perfil fechava o app.
//
// A barra inferior virou gaveta e os destinos continuaram trocando o índice
// de uma pilha indexada: o Perfil nascia como raiz, sem nada por baixo, e o
// voltar do Android saía do app. Aqui o que se prova é a regra nova — o
// Início é a única raiz, todo destino é empilhado por cima dele, e a pilha
// nunca passa de duas rotas.
//
// As telas são de mentira de propósito: a regra de pilha não depende de
// Supabase nem dos controladores, e o teste não deve depender deles também.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/widgets/app_navigation.dart';

Widget _telaFalsa(DestinoApp destino) => Scaffold(
      body: Center(child: Text('tela ${destino.rotulo}')),
    );

/// A mesma lista de destinos da gaveta de verdade, com as telas trocadas.
class _GavetaFalsa extends StatelessWidget {
  const _GavetaFalsa();

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        children: [
          for (final grupo in gruposDaGaveta)
            for (final destino in grupo.destinos)
              ListTile(
                title: Text(destino.rotulo),
                onTap: () =>
                    aoTocarNoDestino(context, destino, construir: _telaFalsa),
              ),
        ],
      ),
    );
  }
}

class _Inicio extends StatelessWidget {
  const _Inicio();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      drawer: _GavetaFalsa(),
      body: Center(child: Text('tela Início')),
    );
  }
}

NavigatorState _nav(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

/// Arrasta da borda esquerda. No Início isso basta, porque lá existe também
/// o hambúrguer do cabeçalho.
Future<void> _abrirGaveta(WidgetTester tester) async {
  await tester.dragFrom(const Offset(2, 300), const Offset(320, 0));
  await tester.pumpAndSettle();
}

/// De dentro de um destino, a gaveta se abre pelo botão.
///
/// No aparelho com navegação por gestos o arrasto da borda é do sistema e
/// nunca chega ao app — aqui no teste ele chegaria, e por isso o teste
/// mentiria se usasse o arrasto.
Future<void> _abrirGavetaNoDestino(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Abrir o menu'));
  await tester.pumpAndSettle();
}

Future<void> _voltarDoSistema(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    destinoAtual.value = null;
    construtorDaGaveta = () => const _GavetaFalsa();
    aoPedirOInicio = null;
  });

  tearDown(() {
    construtorDaGaveta = null;
    aoPedirOInicio = null;
    destinoAtual.value = null;
  });

  Future<void> montar(WidgetTester tester) async {
    // Alta o bastante para a gaveta inteira caber sem rolar.
    tester.view.physicalSize = const Size(2400, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: _Inicio()));
    await tester.pumpAndSettle();
  }

  for (final destino in [
    DestinoApp.perfil,
    DestinoApp.contas,
    DestinoApp.relatorios,
    DestinoApp.receitas,
  ]) {
    testWidgets('${destino.rotulo}: voltar leva ao Início, e só então sai',
        (tester) async {
      await montar(tester);
      expect(find.text('tela Início'), findsOneWidget);
      expect(_nav(tester).canPop(), isFalse);

      await _abrirGaveta(tester);
      await tester.tap(find.widgetWithText(ListTile, destino.rotulo));
      await tester.pumpAndSettle();

      expect(find.text('tela ${destino.rotulo}'), findsOneWidget);
      expect(destinoAtual.value, destino);
      expect(_nav(tester).canPop(), isTrue, reason: 'o Início ficou por baixo');

      await _voltarDoSistema(tester);
      expect(find.text('tela Início'), findsOneWidget);
      expect(find.text('tela ${destino.rotulo}'), findsNothing);
      expect(destinoAtual.value, isNull);

      // No Início o voltar do sistema sai do app: não há mais para onde ir.
      expect(_nav(tester).canPop(), isFalse);
    });
  }

  testWidgets('tocar no destino atual só fecha a gaveta', (tester) async {
    await montar(tester);

    await _abrirGaveta(tester);
    expect(find.widgetWithText(ListTile, 'Perfil'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Início'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, 'Perfil'), findsNothing,
        reason: 'a gaveta fechou');
    expect(find.text('tela Início'), findsOneWidget);
    expect(destinoAtual.value, isNull);
    expect(_nav(tester).canPop(), isFalse, reason: 'nada foi empilhado');
  });

  testWidgets('de um destino para outro, o Início continua por baixo',
      (tester) async {
    await montar(tester);

    await _abrirGaveta(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('tela Perfil'), findsOneWidget);

    await _abrirGavetaNoDestino(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Contas'));
    await tester.pumpAndSettle();

    expect(find.text('tela Contas'), findsOneWidget);
    expect(find.text('tela Perfil'), findsNothing,
        reason: 'destinos de mesmo nível trocam no lugar');
    expect(destinoAtual.value, DestinoApp.contas);

    await _voltarDoSistema(tester);
    expect(find.text('tela Início'), findsOneWidget);
    expect(_nav(tester).canPop(), isFalse,
        reason: 'a pilha nunca passou de duas rotas');
  });

  testWidgets('escolher o Início de dentro de um destino volta para a raiz',
      (tester) async {
    await montar(tester);

    await _abrirGaveta(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Dívidas'));
    await tester.pumpAndSettle();
    expect(find.text('tela Dívidas'), findsOneWidget);

    await _abrirGavetaNoDestino(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Início'));
    await tester.pumpAndSettle();

    expect(find.text('tela Início'), findsOneWidget);
    expect(destinoAtual.value, isNull);
    expect(_nav(tester).canPop(), isFalse);
  });

  testWidgets('com a gaveta aberta, o voltar só fecha a gaveta',
      (tester) async {
    await montar(tester);

    await _abrirGaveta(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Perfil'));
    await tester.pumpAndSettle();

    await _abrirGavetaNoDestino(tester);
    expect(find.widgetWithText(ListTile, 'Contas'), findsOneWidget);

    await _voltarDoSistema(tester);
    expect(find.widgetWithText(ListTile, 'Contas'), findsNothing,
        reason: 'a gaveta fechou');
    expect(find.text('tela Perfil'), findsOneWidget,
        reason: 'e a tela continuou onde estava');
  });

  testWidgets('o botão da gaveta só existe dentro de um destino',
      (tester) async {
    await montar(tester);
    expect(find.byTooltip('Abrir o menu'), findsNothing,
        reason: 'no Início quem chama a gaveta é o hambúrguer do cabeçalho');

    await _abrirGaveta(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Cartões e faturas'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Abrir o menu'), findsOneWidget);

    await _abrirGavetaNoDestino(tester);
    expect(find.widgetWithText(ListTile, 'Dívidas'), findsOneWidget,
        reason: 'o botão abriu a gaveta de dentro do destino');
  });

  testWidgets('sem gaveta montada, o destino não ganha o botão',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DestinoHospedado(
        destino: DestinoApp.perfil,
        child: _telaFalsa(DestinoApp.perfil),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Abrir o menu'), findsNothing);
  });

  testWidgets('destino sozinho na pilha pede o Início em vez de sair',
      (tester) async {
    var pediu = 0;
    aoPedirOInicio = () => pediu++;

    await tester.pumpWidget(MaterialApp(
      home: DestinoHospedado(
        destino: DestinoApp.perfil,
        child: _telaFalsa(DestinoApp.perfil),
      ),
    ));
    await tester.pumpAndSettle();

    await _voltarDoSistema(tester);
    expect(pediu, 1);
  });

  test('a gaveta carrega todos os atalhos que o Perfil tinha', () {
    final rotulos = [
      for (final grupo in gruposDaGaveta)
        for (final destino in grupo.destinos) destino.rotulo,
    ];

    expect(rotulos, [
      'Início', 'Relatórios', 'Metas', 'Perfil', //
      'Despesas', 'Receitas', 'Transferências', 'Extrato', //
      'A confirmar', 'Contas fixas', //
      'Contas', 'Cartões e faturas', 'Dívidas', //
      'Importar planilha',
      'Modelos de planilha', 'Fechamento do mês', 'Relatório do mês',
      'Meu plano',
    ]);
    expect(rotulos.toSet().length, rotulos.length, reason: 'sem repetidos');
    expect(
      gruposDaGaveta.map((g) => g.rotulo),
      ['Principal', 'Lançamentos', 'Minhas finanças', 'Ferramentas'],
    );
  });
}
