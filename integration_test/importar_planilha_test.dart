// Mede a importação de uma planilha fictícia de 5.000 linhas no aparelho.
//
//   flutter run --profile -d <aparelho> \
//     -t integration_test/importar_planilha_test.dart \
//     --android-project-arg=perf=true
//
// Não fala com o Supabase: o banco é o de mentira dos testes, noutro isolate para
// o trabalho dele não entrar na conta da tela. O tempo da rede e o do Postgres
// ficam de fora. Os alvos são achados pelo que a pessoa vê, e por isso o mesmo
// roteiro mede a tela de antes e a de depois.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

// ignore_for_file: depend_on_referenced_packages

import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/finance/csv_import_screen.dart';

import '../test/apoio/banco_de_mentira.dart';
import '../test/apoio/importacao_de_mentira.dart';
import '../test/apoio/supabase_de_mentira.dart';
import 'apoio/plataforma.dart';

const _linhas = int.fromEnvironment('LINHAS', defaultValue: 5000);
const _rodadas = int.fromEnvironment('RODADAS', defaultValue: 3);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.benchmarkLive;

  testWidgets('importar $_linhas linhas', (t) async {
    final banco = await _BancoAoLado.abrir();
    await iniciarSupabase(banco.responder, porCima: CacheDeLeitura.new);
    await comPlano();
    final medidor = _Travadas();

    await t.pumpWidget(GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      home: const CsvImportScreen(),
    ));
    await _ate(find.text('Escolher arquivo'));
    await _pausa(1500);

    for (var i = 1; i <= _rodadas; i++) {
      FilePickerPlatform.instance =
          SeletorDeMentira(linhas: _linhas, semente: i);
      final enviar = find.textContaining(RegExp(r'^(Importar|Enviar) \d'));

      medidor.zerar();
      await t.tap(find.text('Escolher arquivo'));
      await _ate(enviar);
      debugPrint('MEDIDA $i previa ${await medidor.fechar()}');

      medidor.zerar();
      await t.timedDragFrom(t.getCenter(find.byType(Scrollable).first),
          const Offset(0, -300), const Duration(milliseconds: 300));
      await _pausa(700);
      debugPrint('MEDIDA $i rolagem ${await medidor.fechar()}');

      medidor.zerar();
      await t.tap(enviar);
      // A tela de antes voltava ao convite; a de agora mostra o resultado.
      await _ate(find.textContaining(
          RegExp('lançamentos importados|Traga o extrato do banco')));
      debugPrint('MEDIDA $i gravacao ${await medidor.fechar()}');

      await _pausa(1500);
      final outra = find.text('Importar outra planilha');
      if (outra.evaluate().isNotEmpty) await t.tap(outra);
      await _ate(find.text('Escolher arquivo'));
      await _pausa(1500);
    }
    expect(await banco.quantas('transactions'), _linhas * _rodadas);
    debugPrint('MEDIDA fim');
  }, timeout: Timeout.none);
}

Future<void> _pausa(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> _ate(Finder f) async {
  final fim = DateTime.now().add(const Duration(seconds: 90));
  while (f.evaluate().isEmpty) {
    if (DateTime.now().isAfter(fim)) {
      throw StateError('não apareceu: ${f.describeMatch(Plurality.one)}');
    }
    await _pausa(30);
  }
}

/// Quanto demorou e quanto a tela ficou sem responder.
///
/// O tempo de quadro não vê a thread ocupada *entre* dois quadros. Um relógio de
/// 8 ms vê: o que ele atrasa é o tempo em que nada na tela se mexeria.
class _Travadas {
  _Travadas() {
    SchedulerBinding.instance.addTimingsCallback(_quadros.addAll);
  }

  final _quadros = <FrameTiming>[];
  final _relogio = Stopwatch();
  Timer? _batida;
  var _ultima = 0;
  var _maior = 0;

  void zerar() {
    _quadros.clear();
    _ultima = _maior = 0;
    _relogio
      ..reset()
      ..start();
    _batida = Timer.periodic(const Duration(milliseconds: 8), (_) => _bater());
  }

  void _bater() {
    final agora = _relogio.elapsedMilliseconds;
    if (agora - _ultima > _maior) _maior = agora - _ultima;
    _ultima = agora;
  }

  Future<String> fechar() async {
    final total = _relogio.elapsedMilliseconds;
    _bater();
    _batida?.cancel();
    // Os tempos de quadro chegam em lotes de ~100 ms.
    await _pausa(300);
    final custos = [
      for (final q in _quadros)
        (q.buildDuration > q.rasterDuration ? q.buildDuration : q.rasterDuration)
                .inMicroseconds /
            1000
    ]..sort();
    return 'ms=$total parada_ms=$_maior quadros=${custos.length} '
        'acima_16=${custos.where((c) => c > 16.7).length} '
        'pior_quadro_ms=${custos.isEmpty ? 0 : custos.last.round()} '
        'memoria_mb=${(ProcessInfo.currentRss / 1048576).round()}';
  }
}

/// O banco de mentira dos testes, com a thread dele.
class _BancoAoLado {
  _BancoAoLado(this._porta);
  final SendPort _porta;

  static Future<_BancoAoLado> abrir() async {
    final chegou = ReceivePort();
    await Isolate.spawn(_correr, chegou.sendPort);
    return _BancoAoLado(await chegou.first as SendPort);
  }

  Future<Object?> _pedir(Object pedido) async {
    final volta = ReceivePort();
    _porta.send((pedido, volta.sendPort));
    return volta.first;
  }

  Future<int> quantas(String tabela) async => await _pedir(tabela) as int;

  Future<http.Response> responder(http.Request r) async {
    final (status, corpo) =
        await _pedir((r.method, '${r.url}', r.headers, r.bodyBytes)) as (int, String);
    return http.Response(corpo, status,
        request: r,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }

  static void _correr(SendPort pronta) {
    final banco = BancoDeMentira()..comImportacao();
    banco.tabelas['accounts'] = [
      {
        'id': 'a1', 'user_id': usuarioDeTeste, 'name': 'Conta fictícia',
        'kind': 'checking', //
      },
    ];
    banco.comSaldos();
    final porta = ReceivePort();
    pronta.send(porta.sendPort);
    porta.listen((m) async {
      final (pedido, volta) = m as (Object, SendPort);
      if (pedido is String) {
        return volta.send(banco.tabela(pedido).length);
      }
      final (metodo, url, cabecalhos, corpo) =
          pedido as (String, String, Map<String, String>, Uint8List);
      final r = http.Request(metodo, Uri.parse(url))..bodyBytes = corpo;
      r.headers.addAll(cabecalhos);
      final resposta = await banco.responder(r);
      volta.send((resposta.statusCode, resposta.body));
    });
  }
}
