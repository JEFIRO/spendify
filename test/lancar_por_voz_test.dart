// Lançar por voz, do "+" até o formulário preenchido.
//
// O reconhecimento sempre teve teste, e mesmo assim a voz ficou dois dias sem
// nenhum botão que levasse até ela. Aqui se cobra o caminho, não só o parser.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/cards_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance/category_seed.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/dictation.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/wallet/add_transaction_screen.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/widgets/bottom_navigation.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/supabase_de_mentira.dart';

class _Mes implements MonthlySource {
  @override
  DateTime get primeiroMes => DateTime(2020);
  @override
  DateTime get ultimoMes => DateTime(2035);
  @override
  Future<MesCarregado> carregar(DateTime mes) async =>
      const MesCarregado(transacoes: [], saldoInicial: 0);
}

class _SemCartoes implements CardsRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// O formulário sem a ida ao servidor. A lista chega depois da tela, como no
/// aparelho.
class _Formulario extends EntryFormController {
  _Formulario(super.tipo);

  @override
  Future<void> carregarCategorias() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    receberCategorias(categoriasIniciais(
        tipo.ehReceita ? TipoDeCategoria.receita : TipoDeCategoria.despesa));
  }
}

class _Contas extends AccountsController {
  @override
  Future<void> carregar() async => contas.assignAll(const [
        AccountModel(id: 'c1', userId: 'u', name: 'Conta de teste'),
      ]);
}

/// A letra do teste é um quadrado, bem mais larga que a de verdade, e acusaria
/// estouro onde não há. Sem rede, a Roboto responde pela fonte do app.
Future<void> _carregarRoboto() async {
  final arquivo = File('${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  final bytes = ByteData.sublistView(arquivo.readAsBytesSync());
  for (final peso in ['regular', '300', '500', '600', '700', '800']) {
    await (FontLoader('PlusJakartaSans_$peso')..addFont(Future.value(bytes)))
        .load();
  }
}

Widget _app(Widget tela, {double fonte = 1}) => GetMaterialApp(
      theme: AppTheme.darkTheme(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, filho) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(fonte)),
        child: filho!,
      ),
      home: tela,
    );

Future<void> _ditar(WidgetTester tester, String frase,
    {double largura = 360, double fonte = 1}) async {
  await tester.binding.setSurfaceSize(Size(largura, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  Get.put(SelectedMonthController(fonte: _Mes()));
  Get.put(CardsController(repo: _SemCartoes(), sessao: () => null));
  Get.put<AccountsController>(_Contas());
  for (final t in TransactionType.values) {
    Get.lazyPut<EntryFormController>(() => _Formulario(t),
        tag: t.name, fenix: true);
  }

  final d = Ditado(frase);
  await tester
      .pumpWidget(_app(NewEntryScreen(tipo: d.tipo, ditado: d), fonte: fonte));
  await tester.pumpAndSettle();
}

EntryFormController _form(TransactionType t) =>
    Get.find<EntryFormController>(tag: t.name);

void main() {
  var banco = BancoDeMentira();
  setUpAll(() async {
    await initializeDateFormatting('pt_BR', null);
    await _carregarRoboto();
    await iniciarSupabase((r) => banco.responder(r));
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() async => Get.deleteAll(force: true));

  group('o "+"', () {
    Future<List<String>> abrir(WidgetTester tester) async {
      final tocadas = <String>[];
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(Scaffold(
        body: LequeDeLancar(
          isDark: true,
          open: true,
          onClose: () => tocadas.add('fechar'),
          onExpense: () => tocadas.add('Despesa'),
          onSplitBill: () => tocadas.add('Dividir conta'),
          onIncome: () => tocadas.add('Receita'),
          onTransfer: () => tocadas.add('Transferência'),
          onVoice: () => tocadas.add('Falar'),
        ),
      )));
      await tester.pumpAndSettle();
      return tocadas;
    }

    testWidgets('tem "Falar", e todas as ações respondem ao toque',
        (tester) async {
      final tocadas = await abrir(tester);
      const nomes = [
        'Despesa',
        'Dividir conta',
        'Receita',
        'Transferência',
        'Falar',
      ];
      for (final nome in nomes) {
        await tester.tap(find.text(nome));
      }
      expect(tocadas, nomes);
    });

    testWidgets('o alto do botão de cima também responde', (tester) async {
      final tocadas = await abrir(tester);
      final disco = tester.getRect(find.descendant(
        of: find.ancestor(of: find.text('Falar'), matching: find.byType(Row)),
        matching: find.byWidgetPredicate((w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).shape == BoxShape.circle),
      ));
      await tester.tapAt(disco.topCenter + const Offset(0, 4));
      expect(tocadas, ['Falar']);
    });
  });

  test('o app enxerga o serviço de voz e pode usar o microfone', () {
    final manifesto =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifesto, contains('android.speech.RecognitionService'));
    expect(manifesto, contains('android.permission.RECORD_AUDIO'));
  });

  group('a folha da voz', () {
    const canal = MethodChannel('plugin.csdcorp.com/speech_to_text');
    late int escutas;
    late List<String> chamadas;
    String? frase;
    var respondeu = false;

    List<LinhaDoBanco> aceites() => banco.tabelas['consents'] ??= [];
    LinhaDoBanco aceite({String? revogadoEm}) => {
          'id': 'a1',
          'user_id': usuarioDeTeste,
          'tipo': 'audio',
          'versao': versaoDosTextos,
          'aceito_em': '2026-12-01T10:00:00Z',
          'revogado_em': revogadoEm,
        };

    setUp(() => banco = BancoDeMentira());

    /// O que o Android conta ao app, pelo mesmo canal do aparelho.
    Future<void> avisar(
        WidgetTester tester, String metodo, String valor) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          canal.name,
          canal.codec.encodeMethodCall(MethodCall(metodo, valor)),
          (_) {});
      await tester.pump(const Duration(milliseconds: 100));
    }

    /// Toca em "Falar" e espera o que vier: o pedido de aceite ou a folha.
    Future<void> tocarEmFalar(WidgetTester tester,
        {double largura = 360, double fonte = 1}) async {
      escutas = 0;
      chamadas = [];
      frase = null;
      respondeu = false;
      final mensageiro = tester.binding.defaultBinaryMessenger;
      mensageiro.setMockMethodCallHandler(canal, (c) async {
        chamadas.add(c.method);
        if (c.method == 'listen') escutas++;
        return true;
      });
      addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));
      await tester.binding.setSurfaceSize(Size(largura, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_app(const Scaffold(), fonte: fonte));
      ouvirLancamento().then((v) {
        frase = v;
        respondeu = true;
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// A folha, para quem já aceitou.
    Future<void> abrir(WidgetTester tester) async {
      if (aceites().isEmpty) aceites().add(aceite());
      await tocarEmFalar(tester);
      await avisar(tester, 'notifyStatus', 'listening');
    }

    /// Fecha a folha e deixa vencer os prazos do plugin e do aviso.
    Future<void> pronto(WidgetTester tester) async {
      await tester.tap(find.text('Pronto'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    testWidgets('na primeira vez pede o aceite antes de tocar no microfone',
        (tester) async {
      await tocarEmFalar(tester);
      expect(find.text(textoDoAceiteDeAudio), findsOneWidget);
      expect(chamadas, isEmpty);

      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();
      expect(respondeu, isTrue);
      expect(frase, isNull);
      expect(chamadas, isEmpty);
      expect(aceites(), isEmpty);
    });

    testWidgets('aceitar registra, abre a escuta e não pergunta de novo',
        (tester) async {
      await tocarEmFalar(tester);
      await tester.tap(find.text('Aceitar e falar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(aceites().single, containsPair('tipo', 'audio'));
      expect(aceites().single, containsPair('versao', versaoDosTextos));
      expect(escutas, 1);
      await pronto(tester);

      await tocarEmFalar(tester);
      expect(find.text(textoDoAceiteDeAudio), findsNothing);
      expect(escutas, 1);
      await pronto(tester);
      expect(aceites(), hasLength(1));
    });

    testWidgets('sem rede o aceite não vale, e dá para tentar de novo',
        (tester) async {
      banco.rede = Rede.semRede;
      await tocarEmFalar(tester);
      await tester.tap(find.text('Aceitar e falar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Confira a conexão'), findsOneWidget);
      expect(chamadas, isEmpty);

      banco.rede = Rede.boa;
      await tester.tap(find.text('Aceitar e falar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(aceites(), hasLength(1));
      expect(escutas, 1);
      await pronto(tester);
    });

    testWidgets('aceite revogado não vale', (tester) async {
      aceites().add(aceite(revogadoEm: '2026-12-02T10:00:00Z'));
      await tocarEmFalar(tester);
      expect(find.text(textoDoAceiteDeAudio), findsOneWidget);
      expect(chamadas, isEmpty);
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();
    });

    testWidgets('o pedido cabe em 320 com letra grande', (tester) async {
      await tocarEmFalar(tester, largura: 320, fonte: 1.5);
      expect(tester.takeException(), isNull);
      expect(find.text('Aceitar e falar').hitTestable(), findsOneWidget);
      expect(find.text('Agora não').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();
    });

    testWidgets('para de dizer que ouve quando o Android para de ouvir',
        (tester) async {
      await abrir(tester);
      expect(find.text('Ouvindo…'), findsOneWidget);

      await avisar(tester, 'notifyStatus', 'notListening');
      await avisar(tester, 'notifyStatus', 'doneNoResult');

      expect(find.text('Ouvindo…'), findsNothing);
      expect(find.text('Parei de ouvir'), findsOneWidget);
      await pronto(tester);
    });

    testWidgets('dá para falar de novo sem fechar', (tester) async {
      await abrir(tester);
      await avisar(tester, 'notifyStatus', 'notListening');
      await avisar(tester, 'notifyStatus', 'doneNoResult');

      await tester.tap(find.byIcon(PhosphorIconsLight.microphone));
      await tester.pump(const Duration(milliseconds: 100));
      await avisar(tester, 'notifyStatus', 'listening');
      expect(escutas, 2);
      expect(find.text('Ouvindo…'), findsOneWidget);

      await avisar(
          tester,
          'textRecognition',
          '{"alternates":[{"recognizedWords":"gastei 50 reais no mercado",'
              '"confidence":0.9}],"finalResult":true}');
      await pronto(tester);
      expect(frase, 'gastei 50 reais no mercado');
    });

    Future<void> ouviu(WidgetTester tester, String texto, {bool fim = true}) =>
        avisar(
            tester,
            'textRecognition',
            '{"alternates":[{"recognizedWords":"$texto","confidence":0.9}],'
                '"finalResult":$fim}');

    testWidgets('o texto que chega depois do "Pronto" não se perde',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Pronto'));
      await tester.pump(const Duration(milliseconds: 100));
      await avisar(tester, 'notifyStatus', 'notListening');
      await avisar(tester, 'notifyStatus', 'doneNoResult');
      await tester.pump(const Duration(milliseconds: 900));
      expect(respondeu, isFalse);

      await ouviu(tester, 'gastei 50 reais no mercado');
      await tester.pump(const Duration(milliseconds: 500));
      expect(respondeu, isTrue);
      expect(frase, 'gastei 50 reais no mercado');
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('o "Pronto" espera a frase inteira, não o pedaço já ouvido',
        (tester) async {
      await abrir(tester);
      await ouviu(tester, 'gastei 50', fim: false);
      await tester.tap(find.text('Pronto'));
      await tester.pump(const Duration(milliseconds: 100));
      await ouviu(tester, 'gastei 50 reais no mercado');
      await tester.pump(const Duration(milliseconds: 500));
      expect(frase, 'gastei 50 reais no mercado');
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('sem fala nenhuma, o "Pronto" não prende a tela',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Pronto'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Pronto'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(respondeu, isTrue);
      expect(frase, isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('falar de novo durante a espera não trava o "Pronto"',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Pronto'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byIcon(PhosphorIconsLight.microphone));
      await tester.pump(const Duration(milliseconds: 100));
      await avisar(tester, 'notifyStatus', 'listening');
      await ouviu(tester, 'gastei 50 reais no mercado');
      await pronto(tester);
      expect(frase, 'gastei 50 reais no mercado');
    });

    testWidgets('quem demora a falar não é cortado antes do primeiro texto',
        (tester) async {
      await abrir(tester);
      await tester.pump(const Duration(seconds: 7));
      expect(chamadas, isNot(contains('stop')));
      await ouviu(tester, 'gastei 50 reais no mercado');
      await pronto(tester);
      expect(frase, 'gastei 50 reais no mercado');
    });

    testWidgets('só diz que não ouviu quando não há mais texto a caminho',
        (tester) async {
      await abrir(tester);
      await avisar(tester, 'notifyStatus', 'notListening');
      await avisar(tester, 'notifyStatus', 'doneNoResult');
      expect(find.text('Não ouvi nada'), findsNothing);
      expect(find.text('Só um instante…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Não ouvi nada'), findsOneWidget);
      await pronto(tester);
    });

    testWidgets('a segunda vez que se abre também avisa', (tester) async {
      await abrir(tester);
      await pronto(tester);
      await abrir(tester);
      await avisar(tester, 'notifyStatus', 'notListening');
      expect(find.text('Parei de ouvir'), findsOneWidget);
      await pronto(tester);
    });
  });

  group('o formulário abre com o que foi dito', () {
    testWidgets('despesa', (tester) async {
      await _ditar(tester, 'gastei 50 reais no mercado');
      final f = _form(TransactionType.expense);
      expect(f.centavos.value, 5000);
      expect(f.categoria.value?.nome, 'Mercado');
      expect(f.descricao.text, 'Mercado');
      expect(find.text('“gastei 50 reais no mercado”'), findsOneWidget);
      expect(find.text('Nova Despesa'), findsOneWidget);
    });

    testWidgets('receita cai numa categoria de receita', (tester) async {
      await _ditar(tester, 'recebi dois mil reais de salário');
      final f = _form(TransactionType.income);
      expect(f.centavos.value, 200000);
      expect(f.categoria.value?.nome, 'Salário');
      expect(find.text('Nova Receita'), findsOneWidget);
    });

    testWidgets('sem valor, a tela avisa e não deixa salvar', (tester) async {
      await _ditar(tester, 'gastei no mercado');
      expect(find.text('Não entendi o valor. Preencha antes de salvar.'),
          findsOneWidget);
      expect(_form(TransactionType.expense).podeSalvar, isFalse);
    });

    testWidgets('tipo errado se corrige sem ditar de novo', (tester) async {
      // "férias" faz o app ler receita; aqui é gasto.
      await _ditar(tester, 'gastei 300 reais nas férias');
      expect(find.text('Nova Receita'), findsOneWidget);

      await tester.tap(find.text('Era uma despesa'));
      await tester.pumpAndSettle();

      expect(find.text('Nova Despesa'), findsOneWidget);
      expect(find.text('Nova Receita'), findsNothing);
      expect(_form(TransactionType.expense).centavos.value, 30000);
    });

    testWidgets('uma frase longa cabe em 320 com letra grande', (tester) async {
      await _ditar(
        tester,
        'paguei mil duzentos e cinquenta reais de material escolar na '
        'papelaria do centro com o cartão final 1234',
        largura: 320,
        fonte: 1.5,
      );
      final e = tester.takeException();
      expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null);
    });

    testWidgets('limpar os campos tira a frase da tela', (tester) async {
      await _ditar(tester, 'gastei 50 reais no mercado');
      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpar campos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('gastei 50'), findsNothing);
      expect(_form(TransactionType.expense).centavos.value, 0);
    });
  });

  group('a categoria', () {
    Categoria cat(String nome) => Categoria(
        id: nome, nome: nome, corValor: 0, tipo: TipoDeCategoria.despesa);

    test('que a pessoa criou vale pelo nome', () {
      final lista = [cat('Outros'), cat('Cavalo')];
      expect(Ditado('gastei 80 com o cavalo').categoria(lista)?.nome, 'Cavalo');
    });

    test('que ela não tem não é inventada', () {
      expect(Ditado('gastei 50 no mercado').categoria([cat('Outros')]), isNull);
    });
  });

  test('o final do cartão não vira valor, e acha o cartão', () {
    const cartao = CardModel(
      id: 'k',
      userId: 'u',
      name: 'Cartão de teste',
      last4: '1234',
      closingDay: 1,
      dueDay: 10,
    );
    final d = Ditado('gastei 40 reais no crédito cartão final 1234');
    expect(d.valor, 40);
    expect(d.cartao([cartao])?.id, 'k');
  });
}
