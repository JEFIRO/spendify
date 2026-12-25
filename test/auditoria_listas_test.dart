// As listas fechadas da auditoria têm de acompanhar o app. Tela, ação ou campo
// novo que ninguém cadastrou some do registro em silêncio; aqui ele aparece.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/auditoria/nomes_do_app.dart';
import 'package:spendify/auditoria/redactor.dart';
import 'package:spendify/controller/privacy_controller.dart'
    show versaoDosTextos;
import 'package:spendify/view/diagnostico/meus_dados_diagnostico_screen.dart';
import 'package:spendify/view/diagnostico/reportar_problema_screen.dart';
import 'package:spendify/view/diagnostico/termo_do_piloto.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';
import 'package:spendify/widgets/app_navigation.dart';

final _fontes = {
  for (final f in Directory('lib').listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart'))
      f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
};

Set<String> _todos(RegExp r) => {
      for (final s in _fontes.values)
        for (final m in r.allMatches(s)) m[1]!,
    };

/// Onde fecha o parêntese aberto em [abre].
int _fim(String s, int abre) {
  var n = 0;
  for (var i = abre; i < s.length; i++) {
    if (s[i] == '(') n++;
    if (s[i] == ')' && --n == 0) return i;
  }
  return s.length;
}

void main() {
  final sql = File('supabase/migrations/0039_auditoria_do_piloto.sql')
      .readAsStringSync();

  test('toda ação auditada está no catálogo, e o catálogo não tem sobra', () {
    final usadas = _todos(RegExp(r"audited(?:<[^>]*>)?\(\s*'(\w+)'"))
      ..addAll({'salvar_receita', 'salvar_despesa', 'sair'})
      // Trocar de aba e filtrar não gravam nada: vão por `registrar`, com o
      // nome fechado no lugar do que foi escolhido.
      ..addAll({
        for (final e in _fontes.entries)
          if (!e.key.endsWith('nomes_do_app.dart'))
            for (final m in RegExp(r"'((?:aba|filtro)_\w+)'").allMatches(e.value))
              m[1]!,
      });
    expect(usadas.difference(acoesDoApp), isEmpty);
    expect(acoesDoApp.difference(usadas), isEmpty);
  });

  test('toda tela aberta pelo app está no catálogo', () {
    final telas = _todos(RegExp(
        r'Get\.(?:to|off|offAll)(?:<[^>]*>)?\(\s*(?:\(\)\s*=>\s*)?(?:const\s+)?([A-Z]\w+)\('))
      ..addAll(_todos(RegExp(r"const [A-Z]+ = '/(\w+)';")))
      ..addAll(DestinoApp.values.map((d) => d.name));
    expect(telas, hasLength(greaterThan(40)));
    expect(telas.difference(telasDoApp), isEmpty);
  });

  test('toda tabela e função que o app chama está no catálogo', () {
    final alvos = {
      ..._todos(RegExp(r"supabaseC\s*\.from\(\s*'(\w+)'")),
      ..._todos(RegExp(r"\.rpc\(\s*'(\w+)'")).map((f) => 'rpc/$f'),
    };
    expect(alvos, hasLength(greaterThan(30)));
    expect(alvos.difference(alvosDoApp), isEmpty);
  });

  test('toda escrita no banco acontece dentro de uma ação', () {
    // Passos internos: quem os chama é que é a ação.
    const internos = {
      '_desligarPadraoAtual', '_garantirFatura', '_ensure', 'acertarFatura', //
      '_navigateAfterAuth', 'markAsImported',
      '_gravar', '_inserir', // o que a fila grava por trás da tela
      '_comOsPadroes', // cria a linha padrão na primeira leitura
      'registrar', // o histórico de ações sensíveis (0029)
    };
    // Sem ação do cliente por trás, ou leitura feita por RPC.
    const semAcao = {
      'lib/auditoria/iniciar.dart', // o envio dos relatos
      'lib/auditoria/remetente.dart', // o envio da própria auditoria
      'lib/data/repositories/diagnostico_repository.dart', // idem, na tela
      'lib/data/repositories/plan_repository.dart', // my_plan, só lê
      'lib/data/repositories/report_repository.dart', // month_report, só lê
    };
    final fora = <String>[];
    _fontes.forEach((arquivo, s) {
      if (semAcao.contains(arquivo)) return;
      final dentro = [
        for (final m in RegExp(r'audited(?:<[^>]*>)?\(').allMatches(s))
          (m.start, _fim(s, m.end - 1)),
      ];
      for (final m in RegExp(
              r"\.rpc\(|\.from\(\s*'\w+'\s*\)\s*\.(?:insert|update|upsert|delete)\(")
          .allMatches(s)) {
        if (dentro.any((d) => m.start > d.$1 && m.start < d.$2)) continue;
        final metodo = RegExp(r'(\w+)\([^;{}]*\)\s*(?:async\s*)?(?:\{|=>)')
            .allMatches(s.substring(0, m.start))
            .map((x) => x[1]!)
            .where((n) => !{'if', 'for', 'while', 'switch', 'catch'}.contains(n))
            .lastOrNull;
        if (internos.any((i) =>
            RegExp(r'\b' '$i\\([^;]*?\\)\\s*async\\s*\\{')
                .allMatches(s)
                .any((d) => d.start < m.start && _corpoAte(s, d.end) > m.start))) {
          continue;
        }
        fora.add('$arquivo: $metodo');
      }
    });
    expect(fora, isEmpty);
  });

  test('o banco aceita os mesmos campos e tipos que o aparelho', () {
    final bloco = sql.substring(
        sql.indexOf('insert into diagnostico.campos'),
        sql.indexOf('alter table diagnostico.campos'));
    // A 0045 acrescentou o campo das importações por modelo.
    final sql45 = File(
            'supabase/migrations/0045_lotes_de_importacao_e_modelos.sql')
        .readAsStringSync();
    final campos = {
      for (final m in RegExp(r"\('(\w+)','\w+'\)").allMatches(bloco)) m[1]!,
      for (final i in RegExp(r'insert into diagnostico\.campos[^;]*;')
          .allMatches(sql45))
        for (final m in RegExp(r"\('(\w+)',\s*'\w+'\)").allMatches(i[0]!))
          m[1]!,
    };
    expect(campos, Redactor.camposPermitidos.keys.toSet());

    final check = RegExp(r'event_type in \(([^)]*)\)').firstMatch(sql)![1]!;
    final tipos = {for (final m in RegExp(r"'(\w+)'").allMatches(check)) m[1]!};
    expect(tipos, Redactor.tipos);
    expect(categoriasColetadas.keys.toSet(), Redactor.tipos,
        reason: 'a tela "Meus dados" mostra tudo o que é coletado');

    final doRelato = RegExp(r'categoria in \(([^)]*)\)').firstMatch(sql)![1]!;
    expect({for (final m in RegExp(r"'(\w+)'").allMatches(doRelato)) m[1]!},
        categoriasDeRelato.keys.toSet());
  });

  test('o documento traz os textos e as versões que o app mostra', () {
    final doc = File('docs/AUDITORIA_TELEMETRIA.md').readAsStringSync();
    for (final (titulo, corpo) in [
      ...textoDoTermo,
      ...PoliticaPrivacidadeScreen.secoes,
    ]) {
      expect(doc, contains('**$titulo**'));
      expect(doc, contains(corpo));
    }
    expect(doc, contains('Versão `$versaoDoTermo`'));
    expect(doc, contains('Versão `$versaoDosTextos`'));
    for (final campo in [...Redactor.tipos, ...Redactor.camposPermitidos.keys]) {
      expect(doc, contains('`$campo`'), reason: 'falta no catálogo');
    }
  });

  test('nenhum SDK de terceiros coleta por conta própria', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
        pubspec,
        isNot(matches(RegExp(
            r'^\s+(firebase_\w+|sentry\w*|appsflyer\w*|amplitude\w*|'
            r'mixpanel\w*|device_info_plus|advertising_id)\s*:',
            multiLine: true))));
  });
}

/// Onde fecha a chave aberta em [abriu] - 1.
int _corpoAte(String s, int abriu) {
  var n = 1;
  for (var i = abriu; i < s.length; i++) {
    if (s[i] == '{') n++;
    if (s[i] == '}' && --n == 0) return i;
  }
  return s.length;
}
