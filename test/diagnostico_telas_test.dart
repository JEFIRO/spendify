// As telas do piloto: o termo, a chave, "Meus dados" e "Reportar problema".

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/aparelho.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/auditoria/remetente.dart';
import 'package:spendify/data/repositories/diagnostico_repository.dart';
import 'package:spendify/main.dart' show scaffoldMessengerKey;
import 'package:spendify/view/diagnostico/diagnostico_na_privacidade.dart';
import 'package:spendify/view/diagnostico/meus_dados_diagnostico_screen.dart';
import 'package:spendify/view/diagnostico/reportar_problema_screen.dart';
import 'package:spendify/view/diagnostico/termo_do_piloto.dart';

class _Servidor implements ServidorDaAuditoria {
  int recebidos = 0;
  @override
  Future<void> enviarEventos(
          Map<String, Object?> c, List<Map<String, Object?>> e) async =>
      recebidos += e.length;
  @override
  Future<String?> versaoAceita() async => null;
  @override
  Future<void> aceitar(String versao, DateTime em) async {}
  @override
  Future<void> revogar(DateTime em) async {}
}

class _Repositorio extends DiagnosticoRepository {
  _Repositorio();
  bool apagou = false;
  @override
  Future<ResumoDoDiagnostico> resumo() async => apagou
      ? const ResumoDoDiagnostico(total: 0, relatos: 0, porTipo: {})
      : const ResumoDoDiagnostico(total: 12, relatos: 1, porTipo: {'tela': 12});
  @override
  Future<void> apagar() async => apagou = true;
}

void main() {
  late Directory raiz;
  late _Servidor servidor;
  final relatos = <Map<String, Object?>>[];

  Future<void> montar(WidgetTester tester, Widget tela) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => tela)),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  /// Toca e deixa o disco, que é de verdade, trabalhar.
  Future<void> tocar(WidgetTester tester, Finder onde,
      {bool Function()? ate}) async {
    await tester.tap(onde);
    for (var i = 0; i < (ate == null ? 10 : 100); i++) {
      if (ate?.call() ?? false) break;
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  setUpAll(_fontes);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    raiz = Directory.systemTemp.createTempSync('telas');
    servidor = _Servidor();
    relatos.clear();
    await AuditLogger.iniciar(
      raiz: raiz,
      servidor: servidor,
      enviarRelato: (r) async => relatos.add(r),
      emQualAparelho: const Aparelho(
          versao: '1.0.0', build: '7', modelo: 'SM-A115M', sistema: 'Android 12'),
      uid: 'conta-1',
    );
  });
  tearDown(() => raiz.deleteSync(recursive: true));

  /// Um teste de tela em que o disco é de verdade: antes de sair, espera o que
  /// ainda estava sendo gravado.
  void testar(String nome, Future<void> Function(WidgetTester) corpo) =>
      testWidgets(nome, (tester) async {
        await corpo(tester);
        var fim = false;
        AuditLogger.morrer().then((_) => fim = true).ignore();
        for (var i = 0; i < 100 && !fim; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(fim, true);
      }, timeout: const Timeout(Duration(seconds: 30)));

  Participacao estado() => AuditLogger.consentimento!.estado;

  testar('o termo diz o que coleta, o que não, prazo e como desligar',
      (tester) async {
    await montar(tester, const TermoDoPilotoScreen());
    for (final t in [
      'Para quê', 'O que é coletado', 'O que nunca é coletado', //
      'Por quanto tempo', 'Como desligar',
    ]) {
      expect(find.text(t), findsOneWidget);
    }
    await tocar(tester, find.text('Aceitar e participar'));
    expect(estado(), Participacao.aceita);
    expect(AuditLogger.consentimento!.em, isNotNull);
    expect(find.text('abrir'), findsOneWidget);
  });

  testar('"Agora não" segue para o app sem coletar', (tester) async {
    await montar(tester, const TermoDoPilotoScreen());
    await tocar(tester, find.text('Agora não'));
    expect(estado(), Participacao.recusada);
    expect(find.text('abrir'), findsOneWidget);
    expect(servidor.recebidos, 0);
  });

  testar('a chave da Privacidade liga pelo termo e desliga na hora',
      (tester) async {
    await montar(
        tester, const Scaffold(body: DiagnosticoNaPrivacidade()));
    Switch chave() => tester.widget(find.byType(Switch));
    expect(chave().value, false);
    await tocar(tester, find.byType(Switch));
    expect(find.text('Termo de participação no piloto'), findsOneWidget);
    await tocar(tester, find.text('Aceitar e participar'));
    expect(chave().value, true);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(estado(), Participacao.recusada);
    await tocar(tester, find.text('Meus dados de diagnóstico'));
  });

  testar('"Meus dados" resume e apaga depois de confirmar',
      (tester) async {
    final repo = _Repositorio();
    await montar(tester, MeusDadosDiagnosticoScreen(repositorio: repo));
    expect(find.text('12 registros enviados'), findsOneWidget);
    expect(find.text('Exportar'), findsOneWidget);
    await tocar(tester, find.text('Apagar meus dados de diagnóstico'));
    expect(repo.apagou, false);
    await tocar(tester, find.text('Apagar'));
    expect(repo.apagou, true);
    expect(find.text('Nada foi enviado'), findsOneWidget);
  });

  testar('o relato só sai depois da revisão, igual ao que foi mostrado',
      (tester) async {
    AuditLogger.registrar('tela', tela: 'contas', dados: {'nome': 'Nubank'});
    await montar(tester, const ReportarProblemaScreen());
    await tester.enterText(find.byType(TextField),
        'Paguei R\$ 1.234,56 e travou. Meu e-mail: maria@exemplo.com, fone 11 98765-4321');
    await tocar(tester, find.text('Travou ou fechou'));
    await tocar(tester, find.text('Revisar'));

    expect(relatos, isEmpty);
    const limpo = 'Paguei [valor] e travou. Meu e-mail: [e-mail] fone [número]';
    expect(find.text(limpo), findsOneWidget);
    expect(find.text('Aparelho: SM-A115M'), findsOneWidget);
    expect(find.text('Tela: contas'), findsOneWidget);

    await tocar(tester, find.text('Enviar'),
        ate: () => find.text('abrir').evaluate().isNotEmpty);
    expect(relatos, hasLength(1));
    expect(relatos.single['descricao'], limpo);
    expect(relatos.single['categoria'], 'travou');
    expect(relatos.single['versao'], '1.0.0');
    expect(relatos.single['trilha'], isNotEmpty);
    expect(relatos.single, isNot(contains('imagem')));
    expect(jsonEncode(relatos.single), isNot(contains('Nubank')));
  });

  testar('a imagem anexada perde os metadados e aparece na revisão',
      (tester) async {
    final original = await tester.runAsync(() async {
      final gravador = ui.PictureRecorder();
      Canvas(gravador).drawColor(Colors.teal, BlendMode.src);
      final img = await gravador.endRecording().toImage(40, 40);
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      // Um bloco de texto do PNG, como o que guarda o lugar da foto.
      return _comTexto(png.buffer.asUint8List(), 'GPS -23.55,-46.63');
    });
    expect(latin1.decode(original!), contains('GPS'));

    await montar(tester,
        ReportarProblemaScreen(escolherImagem: () async => original));
    await tester.enterText(find.byType(TextField), 'A tela ficou em branco');
    await tocar(tester, find.text('Anexar imagem (opcional)'));
    expect(find.text('Remover imagem'), findsOneWidget);
    await tocar(tester, find.text('Revisar'));
    expect(find.byType(Image), findsOneWidget);
    await tocar(tester, find.text('Enviar'),
        ate: () => find.text('abrir').evaluate().isNotEmpty);
    final enviada = base64Decode(relatos.single['imagem']! as String);
    expect(latin1.decode(enviada), isNot(contains('GPS')));
  });
}

/// Aqui o disco e a rede correm de verdade, e a busca da fonte iria à internet.
/// A Roboto do Flutter responde no lugar dela.
void _fontes() {
  final bytes = ByteData.sublistView(File(
          '${Platform.environment['FLUTTER_ROOT']}'
          '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
      .readAsBytesSync());
  final assets = Platform.environment['UNIT_TEST_ASSETS']!;
  TestWidgetsFlutterBinding.ensureInitialized()
      .defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (m) async {
    final chave = Uri.decodeFull(
        utf8.decode(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
    if (chave.startsWith('PlusJakartaSans-')) return bytes;
    final f = File('$assets/$chave');
    return f.existsSync() ? ByteData.sublistView(f.readAsBytesSync()) : null;
  });
  gf.assetManifest = _SoAJakarta();
}

class _SoAJakarta implements AssetManifest {
  @override
  List<String> listAssets() => [
        for (final peso in const ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
          'PlusJakartaSans-$peso.ttf',
      ];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}

/// Insere um bloco tEXt logo depois do cabeçalho do PNG.
Uint8List _comTexto(Uint8List png, String texto) {
  final corpo = [...ascii.encode('tEXt'), ...latin1.encode('Comment\x00$texto')];
  var crc = 0xffffffff;
  for (final b in corpo) {
    crc ^= b;
    for (var i = 0; i < 8; i++) {
      crc = crc & 1 == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  crc ^= 0xffffffff;
  List<int> n(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  return Uint8List.fromList(
      [...png.take(33), ...n(corpo.length - 4), ...corpo, ...n(crc), ...png.skip(33)]);
}
