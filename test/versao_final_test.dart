// O que só dá errado na versão final, onde os outros testes não chegam.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/config/feature_flags.dart';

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

  test('sem a leitura de SMS, o app não pede a permissão', () {
    final manifesto =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final politica = File('lib/view/profile/politica_privacidade.dart')
        .readAsStringSync();
    // As três coisas andam juntas: a chave, a permissão e o que a família lê.
    expect(manifesto.contains('android.permission.READ_SMS'),
        FeatureFlags.smsImport);
    expect(politica.contains('não lê os seus SMS'), !FeatureFlags.smsImport);
  });

  test('a sessão não vai para o backup do Android', () {
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:allowBackup="false"'));
  });
}
