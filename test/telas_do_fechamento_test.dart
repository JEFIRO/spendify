// As telas do fim do mês que não dá para abrir no aparelho com dados de
// teste: o relatório aprovado e o diálogo em que o profissional aprova. Os
// dois só existem depois que um profissional entra com a conta dele.
//
// Os controladores são de mentira; as telas são as de verdade, na largura do
// SM-A115M. Cada uma deixa um PNG em build/evidencias/telas_teste para conferir
// a olho — o teste só afirma o que dá para afirmar.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
// Só dá para dizer onde a fonte está por aqui.
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/report_controller.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/controller/professional/advice_controller.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/data/repositories/plan_repository.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/month_report_model.dart';
import 'package:spendify/model/plano.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/view/finance/my_advice_screen.dart';
import 'package:spendify/view/finance/report_screen.dart';
import 'package:spendify/view/professional/client_detail_screen.dart';
import 'package:spendify/view/wallet/statistics_screen.dart';

// ── controladores sem Supabase ─────────────────────────────────────────────

class _Planos extends PlanRepository {
  const _Planos();
  @override
  Future<Plano> meu({String? userId}) async => const Plano(
      codigo: 'pro',
      nome: 'Com profissional',
      limiteCsvMes: null,
      exporta: true,
      temProfissional: true);
}

class _Relatorio extends ReportController {
  _Relatorio(this.valor);
  final MonthReport valor;
  @override
  Future<void> carregar() async => relatorio.value = valor;
}

class _Painel extends ProfessionalController {
  String? pontos;
  String? plano;
  var aprovacoes = 0;
  @override
  Future<void> carregar() async {}
  @override
  Future<void> aprovar(ClientOverview c, DateTime mes,
      {String? pontosIdentificados, String? planoDeAcoes}) async {
    aprovacoes++;
    pontos = pontosIdentificados;
    plano = planoDeAcoes;
  }
}

class _Ficha extends ClientDetailController {
  _Ficha(this.valor) : super(valor.clientId);
  final ClientOverview valor;
  @override
  Future<void> carregar() async => cliente.value = valor;
}

class _MeuPlano extends MyAdviceController {
  @override
  Future<void> carregar() async {
    recomendacoes.value = [
      for (final s in AdviceStatus.values)
        Recommendation(
          id: s.name,
          professionalId: 'p',
          clientId: 'c',
          title: 'Separar uma reserva de emergência antes de quitar a dívida',
          body: 'Comece com R\$ 200 por mês, no dia em que o salário cai.',
          status: s,
          createdAt: DateTime(2026, 12, 1),
        ),
    ];
    reunioes.value = [
      Meeting(
        id: 'r1',
        professionalId: 'p',
        clientId: 'c',
        scheduledAt: DateTime.now().add(const Duration(days: 3)),
        notes: 'Levar as faturas do cartão.',
        status: 'scheduled',
      ),
    ];
  }
}

class _Home extends HomeController {
  // O de verdade busca perfil, saldo e lançamentos no Supabase.
  @override
  // ignore: must_call_super
  void onInit() async {
    allTransactions.value = [
      for (final (i, c) in const [
        'Moradia',
        'Mercado',
        'Transporte',
        'Lazer',
        'Saúde',
        'Educação',
        'Assinaturas',
      ].indexed)
        {
          'id': '$i',
          'type': 'expense',
          'amount': 1234.56 * (i + 1),
          'category': c,
          'description': 'Teste $c',
          'date': DateTime.now().toIso8601String(),
        },
      {
        'id': 'r',
        'type': 'income',
        'amount': 9000.0,
        'category': 'Salário',
        'description': 'Salário',
        'date': DateTime.now().toIso8601String(),
      },
    ];
  }
}

// ── dados fictícios ────────────────────────────────────────────────────────

const _pontos = 'O cartão pesou mais que o previsto: foram três compras '
    'parceladas no mesmo mês.\n\nA alimentação fora de casa subiu 30%.';
const _acoes = '1. Não parcelar nada em janeiro.\n'
    '2. Levar almoço de casa três vezes por semana.';

final _aprovado = MonthReport.fromJson({
  'liberado': true,
  'mes': '2026-11-01',
  'estado': 'approved',
  'resumo': {'entrou': 5200, 'saiu': 4310.55, 'margem': 889.45, 'saldo': 1343},
  'categorias': [
    {'categoria': 'Moradia', 'total': 1800},
    {'categoria': 'Alimentação', 'total': 1210.55},
  ],
  'faturas': [
    {
      'cartao': 'Cartão de teste',
      'total': 1000,
      'vencimento': '2026-11-10',
      'situacao': 'paid'
    },
  ],
  'dividas': [
    {'nome': 'Empréstimo', 'falta': 3000, 'parcela': 300, 'pagas': 2, 'total': 12},
  ],
  'fixas': [
    {'descricao': 'Internet', 'valor': 100, 'dia': 28, 'tipo': 'expense'},
  ],
  'mes_anterior': {
    'mes': '2026-10-01',
    'entrou': 5200,
    'saiu': 4700,
    'margem': 500
  },
  'recomendacoes': [
    {'titulo': 'Separar uma reserva', 'estado': 'accepted', 'resposta': 'Topo'},
  ],
  'pontos_identificados': _pontos,
  'plano_de_acoes': _acoes,
  'aprovacao': {
    'aprovado_em': '2026-12-02T10:00:00Z',
    'enviado_em': '2026-12-01T10:00:00Z',
    'nota': 'Bom mês.'
  },
});

ClientOverview _cliente({int pendentes = 2}) => ClientOverview(
      clientId: 'c1',
      name: 'Família de Teste',
      email: 'teste@exemplo.com',
      balance: 1343,
      closureStatus: ClosureStatus.submitted,
      submittedAt: DateTime(2026, 12, 20),
      monthIncome: 5200,
      monthExpense: 4310.55,
      monthMargin: 889.45,
      totalDebt: 3000,
      openInvoices: 0,
      pendingCount: pendentes,
      pendingRecommendations: 1,
    );

// ── montagem ───────────────────────────────────────────────────────────────

final _quadro = GlobalKey();

/// 360 pontos de largura é o SM-A115M. A altura muda só para a foto pegar a
/// tela inteira.
Future<void> _abrir(WidgetTester tester, Widget tela,
    {double altura = 768, double fonte = 1}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(720, altura * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: _quadro,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      builder: (context, filho) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(fonte)),
        child: filho!,
      ),
      home: tela,
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _foto(WidgetTester tester, String nome) async {
  final caixa =
      _quadro.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await caixa.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('build/evidencias/telas_teste/$nome.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Letras e ícones de verdade em vez dos quadrados do teste, que são bem mais
/// largos e acusariam estouro onde não há.
///
/// O app usa Plus Jakarta Sans baixada em tempo de execução e cai na Roboto
/// quando não consegue. Aqui não há rede, então a Roboto responde por ela.
Future<void> _carregarFontes() async {
  final roboto = '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
  final bytesDaRoboto =
      ByteData.sublistView(File(roboto).readAsBytesSync());
  final assets = Platform.environment['UNIT_TEST_ASSETS']!;

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (mensagem) async {
    final chave = Uri.decodeFull(utf8.decode(mensagem!.buffer
        .asUint8List(mensagem.offsetInBytes, mensagem.lengthInBytes)));
    if (chave.startsWith('PlusJakartaSans-')) return bytesDaRoboto;
    final arquivo = File('$assets/$chave');
    if (!arquivo.existsSync()) return null;
    return ByteData.sublistView(arquivo.readAsBytesSync());
  });
  gf.assetManifest = _SoAJakarta();

  Future<void> carregar(String familia, Iterable<ByteData> arquivos) {
    final f = FontLoader(familia);
    for (final a in arquivos) {
      f.addFont(Future.value(a));
    }
    return f.load();
  }

  await carregar('Roboto', [bytesDaRoboto]);
  final manifesto = jsonDecode(
      File('$assets/FontManifest.json').readAsStringSync()) as List;
  for (final fonte in manifesto.cast<Map<String, dynamic>>()) {
    await carregar('${fonte['family']}', [
      for (final a in fonte['fonts'] as List)
        ByteData.sublistView(
            File('$assets/${Uri.decodeFull('${(a as Map)['asset']}')}')
                .readAsBytesSync()),
    ]);
  }
}

class _SoAJakarta implements AssetManifest {
  @override
  List<String> listAssets() => [
        for (final peso in const [
          'ExtraLight',
          'Light',
          'Regular',
          'Medium',
          'SemiBold',
          'Bold',
          'ExtraBold',
        ])
          'PlusJakartaSans-$peso.ttf',
      ];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('pt_BR', null);
    Intl.defaultLocale = 'pt_BR';
    await _carregarFontes();
  });

  setUp(() => Get.put(PlanController(repo: const _Planos()), permanent: true));
  tearDown(() => Get.deleteAll(force: true));

  for (final fonte in const [1.0, 1.3]) {
    testWidgets('relatório aprovado mostra os textos do profissional (x$fonte)',
        (tester) async {
      Get.put<ReportController>(_Relatorio(_aprovado), tag: 'eu');
      await _abrir(tester, const ReportScreen(), altura: 2300, fonte: fonte);

      expect(find.text('Principais pontos identificados'), findsOneWidget);
      expect(find.text(_pontos), findsOneWidget);
      expect(find.text('Plano de ações para o próximo período'), findsOneWidget);
      expect(find.text(_acoes), findsOneWidget);
      // Ordem do PRD: pontos, recomendações, plano.
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('Principais pontos identificados'),
          lessThan(y('O que foi recomendado')));
      expect(y('O que foi recomendado'),
          lessThan(y('Plano de ações para o próximo período')));
      await _foto(tester, 'relatorio_aprovado_x$fonte');
    });

    testWidgets('meu plano cabe na tela (x$fonte)', (tester) async {
      Get.put<MyAdviceController>(_MeuPlano());
      await _abrir(tester, const MyAdviceScreen(), altura: 1500, fonte: fonte);
      expect(find.text('Uma coisa esperando você'), findsOneWidget);
      await _foto(tester, 'meu_plano_x$fonte');
    });

    testWidgets('relatórios cabe na tela (x$fonte)', (tester) async {
      Get.put<HomeController>(_Home());
      await _abrir(tester, const StatisticsScreen(),
          altura: 1500, fonte: fonte);
      expect(find.text('Gasto por dia'), findsOneWidget);
      expect(find.textContaining('gastos em '), findsOneWidget);
      await _foto(tester, 'relatorios_x$fonte');
    });
  }

  group('diálogo de aprovação', () {
    late _Painel painel;

    Future<void> abrirDialogo(WidgetTester tester, {int pendentes = 2}) async {
      painel = _Painel();
      Get.put<ProfessionalController>(painel);
      Get.put<ClientDetailController>(_Ficha(_cliente(pendentes: pendentes)),
          tag: 'c1');
      await _abrir(tester, const ClientDetailScreen(clientId: 'c1'));
      await tester.tap(find.text('Aprovar'));
      await tester.pumpAndSettle();
    }

    testWidgets('manda os dois textos, sem espaço sobrando', (tester) async {
      await abrirDialogo(tester);
      await _foto(tester, 'aprovacao');
      await tester.enterText(find.byType(TextField).at(0), '  $_pontos ');
      await tester.enterText(find.byType(TextField).at(1), _acoes);

      // Teclado aberto: o diálogo encolhe e os campos continuam alcançáveis.
      tester.view.viewInsets = const FakeViewPadding(bottom: 560);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).at(1));
      await tester.pumpAndSettle();
      await _foto(tester, 'aprovacao_com_teclado');

      // Fecha com o teclado descendo ao mesmo tempo, que é o que acontece
      // no aparelho.
      await tester.tap(find.text('Aprovar assim mesmo'));
      await tester.pump(const Duration(milliseconds: 30));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(painel.aprovacoes, 1);
      expect(painel.pontos, _pontos);
      expect(painel.plano, _acoes);
    });

    testWidgets('campo em branco vai como ausente, não como vazio',
        (tester) async {
      await abrirDialogo(tester, pendentes: 0);
      await tester.enterText(find.byType(TextField).at(0), '   ');
      await tester.tap(find.widgetWithText(TextButton, 'Aprovar'));
      await tester.pumpAndSettle();

      expect(painel.aprovacoes, 1);
      expect(painel.pontos, isNull);
      expect(painel.plano, isNull);
    });

    testWidgets('cancelar não aprova', (tester) async {
      await abrirDialogo(tester);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(painel.aprovacoes, 0);
    });
  });
}
