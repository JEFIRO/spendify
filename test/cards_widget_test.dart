// As telas de Cartões montadas de verdade, com um repositório em memória.
//
// O relógio é parado em 22/12/2026 e o mês em janeiro/2027: a fatura que vence
// em 12/01 está aberta, e a de dezembro venceu.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/cards_repository.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/main.dart' show scaffoldMessengerKey;
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/view/cards/card_detail_screen.dart';
import 'package:spendify/view/cards/card_form_screen.dart';
import 'package:spendify/view/cards/invoice_breakdown_sheet.dart';
import 'package:spendify/view/cards/pay_invoice_sheet.dart';
import 'package:spendify/view/finance/cards_screen.dart';
import 'package:spendify/view/home/components/cards_card.dart';

final _hoje = DateTime(2026, 12, 22);

class _Mes implements MonthlySource {
  @override
  DateTime get primeiroMes => DateTime(2020);
  @override
  DateTime get ultimoMes => DateTime(2035);
  @override
  Future<MesCarregado> carregar(DateTime mes) async =>
      const MesCarregado(transacoes: [], saldoInicial: 0);
}

class _Categorias implements CategoriesRepository {
  @override
  Future<List<Categoria>> doTipo(TipoDeCategoria tipo,
          {bool semearSeVazio = true}) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Repo implements CardsRepository {
  _Repo({List<CardModel>? cartoes}) : _cartoes = cartoes ?? [_nubank, _longo];

  final List<CardModel> _cartoes;
  var falhar = false;
  final salvos = <CardModel>[];
  final pagamentos = <(double, String, DateTime)>[];

  static const _nubank = CardModel(
    id: 'nu',
    userId: 'u',
    name: 'Nubank',
    creditLimit: 5000,
    closingDay: 5,
    dueDay: 12,
    paymentAccountId: 'c2',
    colorHex: '#6d28d9',
    last4: '1234',
    isDefault: true,
  );
  static const _longo = CardModel(
    id: 'bb',
    userId: 'u',
    name: 'Ourocard Visa Infinite do Banco do Brasil',
    creditLimit: 1000,
    closingDay: 5,
    dueDay: 12,
    colorHex: '#f9a825',
  );

  static CardInvoiceModel _fatura(String cartao, int mes, int ano,
          {double? minimo}) =>
      CardInvoiceModel(
        id: 'f-$cartao-$mes',
        userId: 'u',
        cardId: cartao,
        referenceMonth: DateTime(ano, mes),
        closingDate: DateTime(ano, mes, 5),
        dueDate: DateTime(ano, mes, 12),
        minimumPayment: minimo,
      );

  static TransactionModel _compra(
          String id, double valor, DateTime dia, String fatura, String cartao,
          {String descricao = 'Mercado', int? parcela, String? tipo}) =>
      TransactionModel(
        id: id,
        userId: 'u',
        amount: valor,
        description: descricao,
        type: tipo ?? 'expense',
        category: 'Mercado',
        date: dia,
        cardId: cartao,
        cardInvoiceId: fatura,
        installmentNumber: parcela,
        installmentsTotal: parcela == null ? null : 10,
        createdAt: DateTime(dia.year, dia.month, dia.day, 14, 30),
      );

  late final _movimentos = <TransactionModel>[
    _compra('a', 300, DateTime(2026, 12, 18), 'f-nu-1', 'nu'),
    _compra('b', 120, DateTime(2026, 12, 20), 'f-nu-1', 'nu',
        descricao: 'Notebook (3/10)', parcela: 3),
    _compra('c', 120, DateTime(2027, 1, 20), 'f-nu-2', 'nu',
        descricao: 'Notebook (4/10)', parcela: 4),
    _compra('d', 20, DateTime(2026, 12, 21), 'f-nu-1', 'nu',
        descricao: 'Estorno da padaria', tipo: 'income'),
    _compra('e', 990, DateTime(2026, 12, 1), 'f-bb-12', 'bb'),
  ];

  @override
  Future<List<CardModel>> cartoes() async {
    if (falhar) throw Exception('sem rede');
    return [..._cartoes];
  }

  @override
  Future<List<CardInvoiceModel>> faturas() async => [
        _fatura('nu', 1, 2027, minimo: 60),
        _fatura('nu', 2, 2027),
        _fatura('bb', 12, 2026),
      ];
  @override
  Future<List<TransactionModel>> movimentos() async => [..._movimentos];
  @override
  Future<List<AccountModel>> contas() async => const [
        AccountModel(id: 'c1', userId: 'u', name: 'Itaú', balance: 50),
        AccountModel(id: 'c2', userId: 'u', name: 'Conta Nubank', balance: 900),
      ];

  @override
  Future<void> pagar({
    required String pagamentoId,
    required FaturaDoCartao fatura,
    required String contaId,
    required double valor,
    required DateTime data,
  }) async {
    pagamentos.add((valor, contaId, data));
    _movimentos.add(TransactionModel(
      id: pagamentoId,
      userId: 'u',
      amount: valor,
      description: 'Pagamento de fatura',
      type: 'transfer',
      category: 'Transferência',
      date: data,
      accountId: contaId,
      cardInvoiceId: fatura.ciclo.faturaId,
      transferGroupId: pagamentoId,
      flow: 'out',
      source: 'invoice_payment',
    ));
  }

  @override
  Future<void> desfazerPagamento(String pagamentoId) async =>
      _movimentos.removeWhere((t) => t.id == pagamentoId);

  @override
  Future<CardModel> criar(CardModel c) async {
    salvos.add(c);
    return c;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _abrir(
  WidgetTester tester,
  Widget tela, {
  _Repo? repo,
  double fonte = 1,
  bool escuro = false,
  DateTime? mes,
}) async {
  // A tela do SM-A115M em pontos lógicos.
  await tester.binding.setSurfaceSize(const Size(360, 780));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final r = repo ?? _Repo();
  final doMes = Get.put(SelectedMonthController(fonte: _Mes()));
  Get.put(ResumoCardsController(repo: _Categorias()));
  doMes.irPara(mes ?? DateTime(2027, 1));
  Get.put(CardsController(
      repo: r,
      sessao: () => 'u',
      relogio: () => _hoje.add(const Duration(hours: 9))));

  await tester.pumpWidget(GetMaterialApp(
    scaffoldMessengerKey: scaffoldMessengerKey,
    theme: escuro ? AppTheme.darkTheme() : AppTheme.lightTheme(),
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, filho) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(fonte)),
      child: filho!,
    ),
    home: tela,
  ));
  await tester.pumpAndSettle();
  return r;
}

/// Uma tela com um botão que abre a folha: folha precisa de um Navigator.
Widget _comBotao(void Function(BuildContext) abrir) => Scaffold(
      body: Builder(
        builder: (c) => Center(
          child:
              TextButton(onPressed: () => abrir(c), child: const Text('abrir')),
        ),
      ),
    );

/// Diz qual widget estourou, e não só por quantos pixels.
void _semEstouro(WidgetTester tester) {
  final e = tester.takeException();
  expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null);
}

/// Rola a tela inteira: o estouro que só aparece embaixo também é defeito.
Future<void> _rolarTudo(WidgetTester tester) async {
  final listas = find.byType(Scrollable);
  for (var i = 0; i < 8; i++) {
    await tester.drag(listas.last, const Offset(0, -500), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting('pt_BR', null));
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() async {
    // Sem `Get.reset`: ele desmontaria a navegação no meio do teste seguinte.
    await Get.deleteAll(force: true);
  });

  FaturaDoCartao fatura(String id) {
    final c = CardsController.instancia;
    return c.faturaDe(c.porId(id)!);
  }

  group('lista', () {
    testWidgets('mostra a fatura do mês, o status e a contagem',
        (tester) async {
      await _abrir(tester, const CardsScreen());

      expect(find.text('Nubank'), findsOneWidget);
      expect(find.text('Vence em 12/jan. · em 21 dias'), findsWidgets);
      expect(find.text('Aberta'), findsWidgets);
      // 300 + 120 − 20 de estorno.
      expect(find.text(Fmt.money(400)), findsWidgets);
      _semEstouro(tester);
    });

    testWidgets('sem cartão, convida a cadastrar', (tester) async {
      await _abrir(tester, const CardsScreen(), repo: _Repo(cartoes: []));
      expect(find.text('Adicionar cartão'), findsOneWidget);
      await tester.tap(find.text('Adicionar cartão'));
      await tester.pumpAndSettle();
      expect(find.text('Novo cartão'), findsOneWidget);
    });

    testWidgets('sem rede, diz e deixa tentar de novo', (tester) async {
      final repo = _Repo()..falhar = true;
      await _abrir(tester, const CardsScreen(), repo: repo);
      expect(find.textContaining('Não foi possível carregar os cartões'),
          findsOneWidget);

      repo.falhar = false;
      await tester.tap(find.textContaining('Tentar'));
      await tester.pumpAndSettle();
      expect(find.text('Nubank'), findsOneWidget);
    });

    testWidgets('trocar o mês aqui troca o mês do app', (tester) async {
      await _abrir(tester, const CardsScreen());
      CardsController.instancia.mes.voltarUmMes();
      await tester.pumpAndSettle();

      expect(find.text('Dezembro'), findsOneWidget);
      expect(find.text('Vencida'), findsOneWidget);
      expect(find.text('Venceu em 12/dez. · há 10 dias'), findsWidgets);
    });

    testWidgets('a busca acha pelo final do cartão', (tester) async {
      await _abrir(tester, const CardsScreen());
      await tester.tap(find.byTooltip('Buscar cartão'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pumpAndSettle();
      expect(find.text('Nubank'), findsOneWidget);
      expect(find.textContaining('Ourocard'), findsNothing);
    });
  });

  group('sem estouro no SM-A115M', () {
    final telas = <String, Widget Function()>{
      'lista': () => const CardsScreen(),
      'detalhes': () => const CartaoDetalhesScreen(cartaoId: 'nu'),
      'formulário': () =>
          CardFormScreen(editando: CardsController.instancia.porId('bb')),
      'card da tela inicial': () => const Scaffold(
          body: SingleChildScrollView(
              child: CardDeCartoes(valoresVisiveis: true))),
    };
    for (final escuro in [false, true]) {
      for (final fonte in [1.0, 1.3, 2.0]) {
        for (final t in telas.entries) {
          testWidgets(
              '${t.key}, fonte ${fonte}x, ${escuro ? 'escuro' : 'claro'}',
              (tester) async {
            await _abrir(
                tester,
                _comBotao((c) => Navigator.of(c)
                    .push(MaterialPageRoute<void>(builder: (_) => t.value()))),
                fonte: fonte,
                escuro: escuro,
                mes: DateTime(2026, 12));
            await tester.tap(find.text('abrir'));
            await tester.pumpAndSettle();
            _semEstouro(tester);
            await _rolarTudo(tester);
            _semEstouro(tester);
          });
        }
      }
    }

    for (final fonte in [1.0, 2.0]) {
      testWidgets('folhas de pagamento e detalhamento, fonte ${fonte}x',
          (tester) async {
        await _abrir(
            tester, _comBotao((c) => abrirPagamentoDaFatura(c, fatura('bb'))),
            fonte: fonte, mes: DateTime(2026, 12));
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Pagar fatura'), findsOneWidget);
        expect(find.textContaining('Venceu há 10 dias'), findsOneWidget);
        await _rolarTudo(tester);
        _semEstouro(tester);
      });

      testWidgets('detalhamento da fatura, fonte ${fonte}x', (tester) async {
        await _abrir(
            tester, _comBotao((c) => abrirDetalhamentoDaFatura(c, 'nu')),
            fonte: fonte);
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Consolidado'), findsOneWidget);
        await _rolarTudo(tester);
        expect(find.text('Previsto'), findsOneWidget);
        _semEstouro(tester);
      });
    }
  });

  group('detalhes', () {
    testWidgets('lista por dia, com parcela e estorno marcados',
        (tester) async {
      await _abrir(tester, const CartaoDetalhesScreen(cartaoId: 'nu'));
      await tester.scrollUntilVisible(find.text('Notebook'), 200,
          scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(find.text('3/10'), findsOneWidget);
      expect(find.text('Estorno'), findsOneWidget);
      expect(find.text('Segunda, 21 de dezembro'), findsOneWidget);
      expect(find.text('+ ${Fmt.money(20)}'), findsOneWidget);
    });
  });

  group('pagar', () {
    Future<_Repo> folha(WidgetTester tester) async {
      final r = await _abrir(
          tester, _comBotao((c) => abrirPagamentoDaFatura(c, fatura('nu'))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return r;
    }

    testWidgets('o total sai da conta padrão do cartão, e dá para desfazer',
        (tester) async {
      final r = await folha(tester);
      expect(find.text('Conta Nubank'), findsOneWidget);
      expect(find.text('Saldo ${Fmt.money(900)}, fica em ${Fmt.money(500)}'),
          findsOneWidget);

      await tester.tap(find.text('Confirmar pagamento'));
      await tester.pumpAndSettle();
      expect(r.pagamentos, [(400.0, 'c2', _hoje)]);
      expect(fatura('nu').status, StatusDaFatura.paga);

      expect(find.text('Desfazer'), findsOneWidget);
      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(fatura('nu').status, StatusDaFatura.aberta);
      expect(fatura('nu').aPagar, 400);
    });

    testWidgets('o mínimo deixa a fatura parcial', (tester) async {
      final r = await folha(tester);
      await tester.tap(find.text('Mínimo'));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('passam para a próxima fatura'), findsOneWidget);
      await tester.tap(find.text('Confirmar pagamento'));
      await tester.pumpAndSettle();
      expect(r.pagamentos.single.$1, 60);
      expect(fatura('nu').status, StatusDaFatura.parcial);
      expect(fatura('nu').aPagar, 340);
    });

    testWidgets('valor acima do que falta não passa', (tester) async {
      final r = await folha(tester);
      await tester.tap(find.text('Outro valor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '50000');
      await tester.pumpAndSettle();
      expect(find.text('Faltam só ${Fmt.money(400)} nesta fatura.'),
          findsOneWidget);
      await tester.tap(find.text('Confirmar pagamento'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(r.pagamentos, isEmpty);
    });
  });

  group('formulário', () {
    testWidgets('vazio não grava, e diz o que falta', (tester) async {
      final r = await _abrir(tester, const CardFormScreen());
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Dê um nome ao cartão.'), findsOneWidget);
      expect(find.text('Informe um limite maior que zero.'), findsOneWidget);
      expect(r.salvos, isEmpty);
    });

    testWidgets('o final para no quarto número digitado', (tester) async {
      await _abrir(tester, const CardFormScreen());
      final campo = find.byWidgetPredicate((w) =>
          w is TextField &&
          w.decoration?.hintText == 'Final do cartão (4 números)');
      await tester.enterText(campo, '1234');
      await tester.enterText(campo, '12345');
      expect(find.text('1234'), findsOneWidget);
    });

    testWidgets('tocar no meio do limite não põe o número antes dos zeros',
        (tester) async {
      await _abrir(tester, const CardFormScreen());
      final campo = find.descendant(
          of: find.ancestor(
              of: find.text('Limite total'), matching: find.byType(Row)),
          matching: find.byType(TextField));
      await tester.tapAt(tester.getRect(campo).centerRight -
          const Offset(60, 0));
      await tester.pumpAndSettle();
      final c = tester.widget<TextField>(campo).controller!;
      expect(c.selection.baseOffset, c.text.length);
    });

    testWidgets('preenchido, grava só os quatro últimos números',
        (tester) async {
      final r = await _abrir(
          tester,
          _comBotao((c) => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => const CardFormScreen()))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      Finder campo(String dica) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == dica);
      await tester.enterText(campo('Nome'), 'Inter');
      await tester.enterText(
          campo('Final do cartão (4 números)'), '5500123499887766');
      await tester.enterText(
          find.descendant(
              of: find.ancestor(
                  of: find.text('Limite total'), matching: find.byType(Row)),
              matching: find.byType(TextField)),
          '250000');
      for (final (linha, dia) in [
        ('Dia de fechamento', '5'),
        ('Dia de vencimento', '12'),
      ]) {
        await tester.tap(find.text(linha));
        await tester.pumpAndSettle();
        await tester.tap(find.text(dia));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      final c = r.salvos.single;
      expect((c.name, c.creditLimit, c.closingDay, c.dueDay, c.last4),
          ('Inter', 2500.0, 5, 12, '7766'));
      expect(find.text('abrir'), findsOneWidget);
    });
  });
}
