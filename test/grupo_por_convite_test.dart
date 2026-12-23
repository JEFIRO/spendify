// Entrar num grupo pelo código, sem ler a tabela de grupos.
//
// Quem ainda não participa não pode ler `groups` (0043). O app pergunta à
// função, que só responde a quem já tem o código.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/controller/groups_controller/groups_controller.dart';
import 'package:spendify/main.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;

  // O banco preenche a data de criação.
  http.Request comData(http.Request r) =>
      r.method == 'POST' && r.url.path.endsWith('/groups')
          ? (http.Request(r.method, r.url)
            ..headers.addAll(r.headers)
            ..body = jsonEncode({
              ...jsonDecode(r.body) as Map<String, dynamic>,
              'created_at': '2026-12-23T12:00:00Z',
            }))
          : r;

  Future<http.Response> responder(http.Request r) async {
    if (!r.url.path.endsWith('/rpc/grupo_do_convite')) {
      return banco.responder(comData(r));
    }
    banco.pedidos.add(r);
    final codigo = (jsonDecode(r.body) as Map)['p_codigo'] as String;
    return jsonDe(r, [
      if (codigo.trim().toUpperCase() == 'ABC-234')
        {'id': 'grupo-1', 'name': 'Viagem'},
    ]);
  }

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase(responder);
  });
  setUp(() => banco = BancoDeMentira());

  Future<T> fazer<T>(WidgetTester t, Future<T> Function() acao) async {
    await t.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(),
    ));
    late final T r;
    var fim = false;
    acao().then((v) {
      r = v;
      fim = true;
    }).ignore();
    for (var i = 0; i < 50 && !fim; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(fim, isTrue);
    await t.pump(const Duration(seconds: 1));
    return r;
  }

  Iterable<String> leiturasDeGrupos() =>
      banco.resumo.where((p) => p == 'GET groups');

  testWidgets('o código certo põe a pessoa no grupo', (t) async {
    expect(await fazer(t, () => GroupsController().joinGroup(' abc-234 ')),
        isTrue);
    final membro = banco.tabelas['group_members']!.single;
    expect(membro['group_id'], 'grupo-1');
    expect(membro['user_id'], usuarioDeTeste);
    expect(leiturasDeGrupos(), isEmpty);
    expect(find.text('Você entrou em Viagem'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('código que não existe avisa e não grava nada', (t) async {
    expect(
        await fazer(t, () => GroupsController().joinGroup('XXX-999')), isFalse);
    expect(banco.tabelas['group_members'] ?? const [], isEmpty);
    expect(find.text('Código inválido'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('criar um grupo gera o código sem consultar os outros',
      (t) async {
    final g =
        await fazer(t, () => GroupsController().createGroup('Viagem', '🧳'));
    expect(g!.inviteCode, matches(RegExp(r'^[A-Z2-9]{3}-[A-Z2-9]{3}$')));
    expect(leiturasDeGrupos(), isEmpty);
    expect(banco.tabelas['group_members']!.single['group_id'], g.id);
  });
}
