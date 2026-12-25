// O que o sistema entregaria ao app nos fluxos que abrem uma tela de fora:
// seletor de arquivos, caixa de SMS, microfone e folha de compartilhar.
//
// O roteiro responde no lugar do sistema com dados inventados. Assim ele roda
// sem ninguém tocando o aparelho, não lê SMS nem áudio de verdade, e tudo que é
// do app (interpretar, classificar, gravar) continua sendo o código real.

// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:math';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Extrato de banco com [linhas] lançamentos no mês corrente. Outra [semente] dá
/// outros valores, e o app não toma um arquivo pela repetição do outro.
String extratoEmCsv(int linhas, {int semente = 7}) {
  final r = Random(semente);
  final hoje = DateTime.now();
  String dois(int n) => '$n'.padLeft(2, '0');
  return [
    'Data;Descrição;Valor',
    for (var i = 0; i < linhas; i++)
      '${dois(1 + r.nextInt(hoje.day))}/${dois(hoje.month)}/${hoje.year};'
          'Compra $i no comércio;-${5 + r.nextInt(300)},${dois(r.nextInt(100))}',
  ].join('\n');
}

base class _Arquivo extends PlatformFile {
  _Arquivo(this.name, this._bytes);
  @override
  final String name;
  final Uint8List _bytes;
  @override
  Uri get uri => Uri.parse('memoria:$name');
  @override
  XFile get xFile => XFile.fromData(_bytes, name: name);
  @override
  int lengthSync() => _bytes.length;
  @override
  Future<int> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

base class SeletorDeMentira extends FilePickerPlatform {
  SeletorDeMentira({this.linhas = 200, this.semente = 7});
  final int linhas;
  final int semente;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    dynamic compressionQuality,
    dynamic lockParentWindow,
    dynamic windowsOptions,
    dynamic androidOptions,
    dynamic darwinOptions,
    dynamic linuxOptions,
    dynamic webOptions,
  }) async =>
      _Arquivo(
          'extrato.csv',
          Uint8List.fromList(
              utf8.encode(extratoEmCsv(linhas, semente: semente))));
}

const _fala = MethodChannel('plugin.csdcorp.com/speech_to_text');

/// Troca as respostas do sistema pelas inventadas.
void fingirPlataforma(TestDefaultBinaryMessenger mensageiro) {
  FilePickerPlatform.instance = SeletorDeMentira();

  mensageiro.setMockMethodCallHandler(
    const MethodChannel('flutter.baseflow.com/permissions/methods'),
    (c) async => c.method == 'requestPermissions'
        ? {for (final p in c.arguments as List) p: 1}
        : 1,
  );

  final agora = DateTime.now();
  mensageiro.setMockMethodCallHandler(
    const MethodChannel(
        'plugins.juliusgithaiga.com/querySMS', JSONMethodCodec()),
    (_) async => [
      for (var i = 0; i < 300; i++)
        {
          '_id': i,
          'thread_id': i % 5,
          'address': i.isEven ? 'NUBANK' : '27182',
          'read': 1,
          'date': agora.subtract(Duration(hours: i * 2)).millisecondsSinceEpoch,
          'body': i % 3 == 0
              ? 'Seu código de acesso é ${1000 + i}. Não compartilhe.'
              : 'Compra de R\$ ${12 + i % 90},${10 + i % 80} APROVADA em '
                  'LOJA ${i % 40} para o cartao com final 4321.',
        },
    ],
  );

  mensageiro.setMockMethodCallHandler(
    const MethodChannel('net.nfet.printing'),
    (_) async => 1,
  );
  mensageiro.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/share'),
    (_) async => 'dev.fluttercommunity.plus/share/unavailable',
  );

  Future<void> doSistema(String metodo, Object? arg) =>
      mensageiro.handlePlatformMessage(
        _fala.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(metodo, arg)),
        (_) {},
      );
  mensageiro.setMockMethodCallHandler(_fala, (c) async {
    if (c.method == 'listen') {
      // A frase chega aos pedaços, como o reconhecedor do Android faz.
      Future<void>.delayed(const Duration(milliseconds: 300), () async {
        await doSistema('notifyStatus', 'listening');
        for (final frase in ['mercado', 'mercado 82', 'mercado 82 reais']) {
          await doSistema(
            'textRecognition',
            jsonEncode({
              'alternates': [
                {'recognizedWords': frase, 'confidence': 0.92}
              ],
              'finalResult': frase.endsWith('reais'),
            }),
          );
        }
      });
    }
    return c.method == 'locales' ? ['pt_BR:Português'] : true;
  });
}
