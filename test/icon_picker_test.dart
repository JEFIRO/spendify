// O seletor de ícones: filtrar, não achar nada, e voltar ao catálogo.
//
// O que estes testes NÃO cobrem: o travamento que apareceu no aparelho ao
// digitar na busca (ANR de 12s com a CPU em 100%, sem exceção no log). Tentei
// reproduzi-lo aqui, inclusive com a lista rolada até o fim, e ele não
// aparece — num ambiente de teste a correção de deslocamento do viewport
// converge. Então a causa continua sem explicação confirmada, e estes testes
// são só o comportamento visível da busca.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/view/shared/icon_picker_dialog.dart';

Future<void> _abrir(WidgetTester t, String atual) async {
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => TextButton(
        onPressed: () =>
            escolherIcone(c, atual: atual, destaque: const Color(0xFF8AB4F8)),
        child: const Text('abrir'),
      ),
    ),
  ));
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('buscar filtra o catálogo e mantém o diálogo de pé', (t) async {
    // 'car' está na penúltima seção: o diálogo abre bem longe do topo.
    await _abrir(t, 'car');

    await t.enterText(find.byType(TextField), 'carro');
    await t.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsOneWidget);
  });

  testWidgets('busca sem resultado mostra o aviso e volta ao catálogo',
      (t) async {
    await _abrir(t, 'car');

    await t.enterText(find.byType(TextField), 'zzzzz');
    await t.pumpAndSettle();
    expect(find.text('Nenhum ícone com esse nome.'), findsOneWidget);

    await t.enterText(find.byType(TextField), '');
    await t.pumpAndSettle();
    expect(find.byType(CustomScrollView), findsOneWidget);
  });
}
