// A importação de planilha na tela: do arquivo ao "Desfazer", nos dois temas e com
// a letra do sistema no dobro do tamanho.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/services/leitor_de_planilha.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/finance/csv_import_screen.dart';
import 'package:spendify/view/finance/csv_pecas.dart';
import 'package:spendify/view/finance/importacoes_screen.dart';
import 'package:spendify/view/finance/modelo_csv_screen.dart';
import 'package:spendify/view/finance/modelos_csv_screen.dart';
import 'package:spendify/view/finance/pending_screen.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/importacao_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/planilhas.dart';
import 'apoio/supabase_de_mentira.dart';

late BancoDeMentira banco;

/// Com CAPTURAS=pasta, cada tela vira um PNG lá. Só para olhar.
final _capturas = Platform.environment['CAPTURAS'];

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

const _debitoCredito = 'Dia;Texto;Saiu;Entrou\n'
    '01/12/2026;Mercado;50,00;\n'
    '02/12/2026;Freela;;300,00\n';

void main() {
  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) => banco.responder(r));
    LeitorDePlanilha.naMesmaThread = true;
  });
  tearDownAll(() => LeitorDePlanilha.naMesmaThread = false);

  setUp(() async {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    Mudancas.instancia.limpar();
    banco = BancoDeMentira()..comImportacao();
    banco.tabelas['accounts'] = [
      {'id': 'a1', 'user_id': usuarioDeTeste, 'name': 'Conta da casa', 'kind': 'checking'},
      {'id': 'a2', 'user_id': usuarioDeTeste, 'name': 'Nubank', 'kind': 'checking'},
    ];
    banco.tabelas['categories'] = [
      for (final (i, n) in ['Outros', 'Mercado', 'Farmácia'].indexed)
        {
          'id': 'cat$i', 'user_id': usuarioDeTeste, 'name': n,
          'type': 'expense', 'color': 0, 'icon': 'tag', 'sort_order': i, //
        },
    ];
    banco.comSaldos();
    await comPlano();
  });

  Future<void> abrir(WidgetTester tester, Widget tela,
      {bool escuro = false, double letra = 1}) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    tester.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: escuro ? AppTheme.darkTheme() : AppTheme.lightTheme(),
      home: tela,
    ));
    await tester.pumpAndSettle();
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 100));
  }

  Future<void> captura(WidgetTester tester, String nome) async {
    if (_capturas == null) return;
    await expectLater(find.byType(GetMaterialApp),
        matchesGoldenFile(Uri.file('$_capturas/$nome.png')));
  }

  Future<CsvImportController> comArquivo(
      WidgetTester tester, String texto) async {
    final c = Get.find<CsvImportController>();
    await c.abrir('extrato-ficticio.csv', _bytes(texto));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final (nome, escuro, letra) in [
    ('claro', false, 1.0),
    ('escuro', true, 1.0),
    ('claro com letra grande', false, 2.0),
    ('escuro com letra grande', true, 2.0),
  ]) {
    testWidgets('da planilha ao desfazer, no tema $nome', (tester) async {
      final marca = nome.replaceAll(' ', '-');
      await abrir(tester, const CsvImportScreen(),
          escuro: escuro, letra: letra);
      expect(find.text('Traga o extrato do banco'), findsOneWidget);
      await captura(tester, '1-inicio-$marca');

      final c = await comArquivo(tester, nubankConta);
      expect(find.text('Modelo: Nubank, conta corrente'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captura(tester, '2-previa-$marca');

      // Rola até o fim: um estouro em qualquer linha derruba o teste.
      final lista = find.byType(CustomScrollView);
      for (var i = 0; i < 12; i++) {
        await tester.drag(lista, const Offset(0, -500));
        await tester.pump();
        if (i == 1) await captura(tester, '3-linhas-$marca');
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final quantas = c.resumo.value.marcadas;
      expect(quantas, greaterThan(0));
      await tester.tap(find.text('Importar $quantas'));
      await tester.pumpAndSettle();
      expect(find.text('$quantas lançamentos importados'), findsOneWidget);
      expect(banco.tabela('transactions'), hasLength(quantas));
      await captura(tester, '4-resultado-$marca');

      await tocar(tester, find.text('Conferir agora'));
      expect(find.text('$quantas esperando você'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captura(tester, '5-revisao-$marca');
      Get.back<void>();
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Desfazer importação'));
      // Pergunta antes, porque apaga.
      expect(find.text('Desfazer esta importação?'), findsOneWidget);
      await tester.tap(find.text('Desfazer importação').last);
      await tester.pumpAndSettle();
      expect(find.text('Importação desfeita'), findsOneWidget);
      expect(banco.tabela('transactions'), isEmpty);
      expect(tester.takeException(), isNull);
      await fechar(tester);
    });

    testWidgets('ajustes, modelos e assistente cabem, no tema $nome',
        (tester) async {
      final marca = nome.replaceAll(' ', '-');
      await abrir(tester, const CsvImportScreen(),
          escuro: escuro, letra: letra);
      await comArquivo(tester, 'Coisa;Outra\nabc;def\nghi;jkl\n');
      // Não entendeu: a seção abre sozinha e diz o que falta.
      expect(find.text('O que é cada coluna'), findsOneWidget);
      await captura(tester, '6-ajustes-$marca');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final m = ModeloCsv.novo(
          nome: 'Extrato com um nome bem comprido para caber na linha',
          assinatura: lerTexto(nubankConta).assinatura,
          formato: lerTexto(nubankConta).formato,
          contaId: 'a1');
      await modelosCsv().salvar(m);
      Get.to<void>(() => const ModelosCsvScreen());
      await tester.pumpAndSettle();
      expect(find.text(m.nome), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captura(tester, '7-modelos-$marca');

      Get.to<void>(() => ModeloCsvScreen(bytes: _bytes(nubankConta)));
      await tester.pumpAndSettle();
      await captura(tester, '8-assistente-1-$marca');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('O que é cada coluna?'), findsOneWidget);
      await captura(tester, '8-assistente-2-$marca');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Funcionou em'), findsOneWidget);
      await captura(tester, '8-assistente-3-$marca');
      await tocar(tester, find.text('Opções'));
      await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await fechar(tester);
    });
  }

  testWidgets('salva o formato num toque, e na próxima já reconhece',
      (tester) async {
    await abrir(tester, const CsvImportScreen());
    final c = await comArquivo(tester, _debitoCredito);
    await c.ajustar(const FormatoCsv(colunas: {
          0: CampoCsv.data,
          1: CampoCsv.descricao,
          2: CampoCsv.debito,
          3: CampoCsv.credito,
        }));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar 2'));
    await tester.pumpAndSettle();
    expect(find.text('Salvar este formato para as próximas vezes?'),
        findsOneWidget);
    await tocar(tester, find.text('Salvar'));
    expect(find.text('Modelo salvo'), findsOneWidget);
    expect(find.text('Salvar este formato para as próximas vezes?'),
        findsNothing);

    await tocar(tester, find.text('Importar outra planilha'));
    await comArquivo(tester, '${_debitoCredito}03/12/2026;Luz;80,00;\n');
    expect(find.textContaining('Modelo: Extrato'), findsOneWidget);
    expect(c.resumo.value.jaExistem, 2);
    expect(find.text('Importar 1'), findsOneWidget);
    await fechar(tester);
  });

  testWidgets('a repetida vem desmarcada e volta com um toque',
      (tester) async {
    await abrir(tester, const CsvImportScreen());
    const extrato = 'Data;Descrição;Valor\n01/12/2026;Mercado;-50,00\n';
    await comArquivo(tester, extrato);
    await tester.tap(find.text('Importar 1'));
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Importar outra planilha'));
    await comArquivo(tester, extrato);
    expect(find.text('Nada novo para importar'), findsOneWidget);
    await tocar(tester, find.byType(Checkbox).first);
    expect(find.text('Importar 1'), findsOneWidget);
    await fechar(tester);
  });

  group('a revisão', () {
    Future<void> comPendentes(WidgetTester tester) async {
      for (final (i, d) in ['Feira', 'Remédio', 'Pão'].indexed) {
        banco.tabela('transactions').add({
          'id': 't$i', 'user_id': usuarioDeTeste, 'description': d,
          'amount': 10.0 + i, 'type': 'expense', 'category': 'Outros',
          'date': '2026-12-0${i + 1}', 'account_id': 'a1',
          'payment_method': 'debit', 'source': 'csv',
          'confirmation_status': 'pending',
          'import_id': i == 2 ? 'antigo' : 'lote', //
        });
      }
      await abrir(tester, const PendingScreen(lote: 'lote'));
    }

    testWidgets('mostra só a importação, e as outras quando pedem',
        (tester) async {
      await comPendentes(tester);
      expect(find.text('2 esperando você'), findsOneWidget);
      expect(find.text('Pão'), findsNothing);
      await tester.tap(find.byTooltip('Mostrar todas'));
      await tester.pumpAndSettle();
      expect(find.text('3 esperando você'), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('categoria em massa só nas marcadas', (tester) async {
      await comPendentes(tester);
      await tester.tap(find.text('Selecionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remédio'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar marcadas (1)'), findsOneWidget);
      await tester.tap(find.text('Categoria'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Farmácia'));
      await tester.pumpAndSettle();
      expect([
        for (final t in banco.tabela('transactions')) t['category'],
      ], ['Outros', 'Farmácia', 'Outros']);
      // Continua no lote depois de gravada.
      expect(find.text('2 esperando você'), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('confirma e descarta só as marcadas', (tester) async {
      await comPendentes(tester);
      await tester.longPress(find.text('Feira'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar marcadas (1)'));
      await tester.pumpAndSettle();
      expect(banco.tabela('transactions').first['confirmation_status'],
          'confirmed');
      expect(find.text('1 esperando você'), findsOneWidget);

      await tester.tap(find.text('Selecionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar').last);
      await tester.pumpAndSettle();
      expect([for (final t in banco.tabela('transactions')) t['id']],
          ['t0', 't2']);
      await fechar(tester);
    });
  });

  testWidgets('o histórico mostra e desfaz', (tester) async {
    banco.tabela('csv_imports').add({
      'id': 'lote', 'user_id': usuarioDeTeste, 'file_name': 'ficticio.csv',
      'model_name': 'Leitura automática', 'row_count': 1, 'skipped_count': 2,
      'imported_at': '2026-12-10T12:00:00Z', 'undone_at': null, //
    });
    banco.tabela('transactions').add({
      'id': 't0', 'user_id': usuarioDeTeste, 'description': 'Feira',
      'amount': 10.0, 'type': 'expense', 'category': 'Outros',
      'date': '2026-12-01', 'confirmation_status': 'pending',
      'import_id': 'lote', //
    });
    await abrir(tester, const ImportacoesScreen());
    expect(find.text('1 lançamento · 2 já existiam · importada'),
        findsOneWidget);
    await captura(tester, '9-historico');
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desfazer importação'));
    await tester.pumpAndSettle();
    expect(find.text('1 lançamento · 2 já existiam · desfeita'),
        findsOneWidget);
    expect(banco.tabela('transactions'), isEmpty);
    await fechar(tester);
  });

  testWidgets('excluir modelo tem volta, e a lista vazia diz o que fazer',
      (tester) async {
    await abrir(tester, const ModelosCsvScreen());
    expect(find.textContaining('Quando importar uma planilha'), findsOneWidget);
    final l = lerTexto(nubankConta);
    await modelosCsv().salvar(ModeloCsv.novo(
        nome: 'Meu', assinatura: l.assinatura, formato: l.formato));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Opções de Meu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(find.text('Meu'), findsNothing);
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(find.text('Meu'), findsOneWidget);
    await fechar(tester);
  });

  testWidgets('todo toque da prévia tem 48 de altura', (tester) async {
    await abrir(tester, const CsvImportScreen());
    await comArquivo(tester, nubankConta);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(find.byType(CartaoCsv), findsWidgets);
    await fechar(tester);
  });
}
