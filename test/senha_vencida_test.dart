// Quem abre o app no dia seguinte chega com a senha da sessão vencida, e
// renová-la é mais uma ida ao servidor. O que está guardado aparece sem esperar
// por ela; o que vai ao banco vai com a senha nova.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/main.dart';
import 'package:spendify/services/cache_de_leitura.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late Directory pasta;
  final banco = BancoDeMentira()
    ..tabelas['accounts'] = [
      {'id': 'c1', 'user_id': usuarioDeTeste, 'name': 'Conta de teste'},
    ];

  /// O servidor só devolve a senha quando o teste deixa.
  var senha = Completer<void>()..complete();
  final senhasDadas = <String>[];

  setUpAll(() async {
    pasta = await Directory.systemTemp.createTemp('senha_teste');
    await iniciarSupabase(
      (r) async {
        if (r.url.path.endsWith('/token')) {
          await senha.future;
          // Já nasce vencida: para o app, é sempre o dia seguinte.
          final nova = sessaoQueVence(-1 - senhasDadas.length);
          senhasDadas.add(nova['access_token']);
          return jsonDe(r, nova);
        }
        return banco.responder(r);
      },
      senhaVencida: true,
      porCima: (c) =>
          CacheDeLeitura(c, pasta: () async => pasta, descanso: Duration.zero),
    );
  });
  tearDownAll(() => pasta.delete(recursive: true));

  test('a tela abre antes de a senha chegar, e a rede usa a nova', () async {
    var montou = 0;
    final tela = LeituraDeTela(() async {
      final contas = await supabaseC.from('accounts').select('id, name');
      expect(contas.single['name'], 'Conta de teste');
      montou++;
    });
    await tela.rodar();
    expect(montou, 1);
    String usada() => banco.pedidos.last.headers['Authorization']!;
    expect(usada(), 'Bearer ${senhasDadas.last}');

    senha = Completer<void>();
    final pedidos = banco.pedidos.length, senhas = senhasDadas.length;
    await tela.rodar().timeout(const Duration(seconds: 1));
    expect(montou, 2);
    expect(banco.pedidos, hasLength(pedidos), reason: 'a conferência espera');

    senha.complete();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(senhasDadas.length, greaterThan(senhas));
    expect(banco.pedidos, hasLength(pedidos + 1));
    expect(usada(), 'Bearer ${senhasDadas.last}');
    tela.encerrar();
    await CacheDeLeitura.atual!.discoEmDia;
  });
}
