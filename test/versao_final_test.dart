// O que só dá errado na versão final, onde os outros testes não chegam.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BUG-27: o encolhimento do código não quebra os avisos', () {
    final trava = File('pubspec.lock').readAsStringSync();
    final versao = RegExp(
            r'flutter_local_notifications:\n(?:    .*\n)*?    version: "(\d+)\.')
        .firstMatch(trava.replaceAll('\r\n', '\n'))!
        .group(1)!;
    // Do 19 em diante as regras vêm no próprio plugin.
    if (int.parse(versao) >= 19) return;

    final regras = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(regras, contains('-keepattributes Signature'));
    expect(regras, contains('class * extends com.google.gson.reflect.TypeToken'));
  });

  test('a sessão não vai para o backup do Android', () {
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:allowBackup="false"'));
  });
}
