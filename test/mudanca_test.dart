// As contas que respondem no lugar do banco enquanto ele não responde, e a fila
// que grava por trás. Se erram, o número da tela muda sozinho quando a resposta
// chega.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Linha _l(
  String id, {
  String dia = '2026-12-10',
  num valor = 100,
  String tipo = 'expense',
  String situacao = 'confirmed',
  String? conta = 'c1',
  String? flow,
}) =>
    {
      'id': id,
      'date': dia,
      'amount': valor,
      'type': tipo,
      'confirmation_status': situacao,
      'account_id': conta,
      'flow': flow,
    };

List<Linha> _sobre(List<Linha> base, List<LinhaMudada> linhas,
        {bool Function(Linha)? cabe}) =>
    comMudancas(
      base,
      [Mudanca(linhas)],
      id: (l) => l['id'] as String?,
      de: (l) => l,
      cabe: cabe ?? (_) => true,
    );

void main() {
  group('comMudancas', () {
    final base = [_l('a'), _l('b'), _l('c')];

    test('troca a linha no lugar em que ela está', () {
      final nova = _l('b', valor: 7);
      final r = _sobre(base, [LinhaMudada(antes: base[1], depois: nova)]);
      expect([for (final l in r) l['id']], ['a', 'b', 'c']);
      expect(r[1]['amount'], 7);
      expect(identical(r[0], base[0]), isTrue, reason: 'as outras não mudam');
    });

    test('nada desta lista mudou: devolve a própria lista', () {
      final r = _sobre(base, [LinhaMudada(depois: _l('z', dia: '2026-11-01'))],
          cabe: (l) => entreDatas(l, de: DateTime(2026, 12)));
      expect(identical(r, base), isTrue);
    });

    test('a que mudou de mês sai de uma lista e entra na outra', () {
      final em = _l('b', dia: '2026-11-30');
      final mudou = [LinhaMudada(antes: base[1], depois: em)];
      final dezembro = _sobre(base, mudou,
          cabe: (l) => entreDatas(l, de: DateTime(2026, 12)));
      final novembro = _sobre(const [], mudou,
          cabe: (l) => entreDatas(l, ate: DateTime(2026, 12)));
      expect([for (final l in dezembro) l['id']], ['a', 'c']);
      expect([for (final l in novembro) l['id']], ['b']);
    });

    test('repetir sobre uma base que já traz a mudança dá no mesmo', () {
      final mudou = [
        LinhaMudada(antes: base[1], depois: _l('b', valor: 7)),
        LinhaMudada(depois: _l('d')),
        LinhaMudada(antes: base[2]),
      ];
      final uma = _sobre(base, mudou);
      expect(_sobre(uma, mudou), uma);
    });
  });

  group('saldo', () {
    double delta(LinhaMudada l, {String? conta}) => deltaEmConta([
          Mudanca([l])
        ], conta: conta);

    test('efetivar uma despesa tira da conta; desfazer devolve', () {
      final l =
          LinhaMudada(antes: _l('a', situacao: 'pending'), depois: _l('a'));
      expect(delta(l), -100);
      expect(delta(l.inversa), 100);
    });

    test('compra no cartão não mexe em conta', () {
      expect(delta(LinhaMudada(depois: _l('a', conta: null))), 0);
    });

    test('transferência move de uma para a outra e não muda a soma', () {
      final m = Mudanca([
        LinhaMudada(depois: _l('s', tipo: 'transfer', flow: 'out')),
        LinhaMudada(depois: _l('e', tipo: 'transfer', flow: 'in', conta: 'c2')),
      ]);
      expect(deltaEmConta([m]), 0);
      expect(deltaEmConta([m], conta: 'c1'), -100);
      expect(deltaEmConta([m], conta: 'c2'), 100);
    });

    test('trocar de conta conta nas duas', () {
      final l = LinhaMudada(antes: _l('a'), depois: _l('a', conta: 'c2'));
      expect(delta(l), 0);
      expect(delta(l, conta: 'c1'), 100);
      expect(delta(l, conta: 'c2'), -100);
    });
  });

  test('a compra que muda de dia larga a fatura; a parcela, não', () {
    final compra = {..._l('a'), 'card_id': 'k', 'card_invoice_id': 'f1'};
    final outroDia = {'date': '2026-12-28'};
    expect(corrigida(compra, outroDia)['card_invoice_id'], isNull);
    expect(
      corrigida(
          {...compra, 'installments_total': 3}, outroDia)['card_invoice_id'],
      'f1',
    );
    expect(corrigida(compra, {'amount': 5})['card_invoice_id'], 'f1');
  });

  group('efetivar, como o banco faz', () {
    final hoje = DateTime(2026, 12, 21);
    final origem = {
      ..._l('a', dia: '2026-11-08', situacao: 'pending'),
      'due_date': null,
      'recurrence_id': 'r1',
      'description': 'Academia',
    };
    Linha depois(ModoDeEfetivacao modo) =>
        linhasAoEfetivar(origem, modo, hoje: hoje, idProvisorio: 'novo')
            .single
            .depois!;

    test('no vencimento, a data é a do vencimento', () {
      final l = depois(ModoDeEfetivacao.vencimento);
      expect(l['id'], 'a');
      expect([l['date'], l['due_date'], l['settled_date']],
          ['2026-11-08', '2026-11-08', '2026-11-08']);
    });

    test('mover troca a ocorrência por outra linha, fora da série', () {
      final l = depois(ModoDeEfetivacao.mover);
      expect(l['id'], 'novo');
      expect(l['date'], '2026-12-21');
      expect(l['due_date'], '2026-11-08');
      expect(l['recurrence_id'], isNull);
      expect(l['settled_from'], origem);
    });

    test('desfazer devolve exatamente o que era', () {
      for (final modo in ModoDeEfetivacao.values) {
        final l = depois(modo);
        final volta = linhasAoDesfazer(l).single.depois!;
        expect(volta['id'], 'a', reason: modo.name);
        expect(volta['date'], '2026-11-08', reason: modo.name);
        expect(volta['confirmation_status'], 'pending', reason: modo.name);
        expect(volta['settled_date'], isNull, reason: modo.name);
      }
    });
  });

  group('fila', () {
    late Mudancas mudancas;
    late FilaDeOperacoes fila;
    late List<String> gravou;
    setUp(() {
      mudancas = Mudancas();
      fila = FilaDeOperacoes(
          mudancas: mudancas, espera: const Duration(milliseconds: 50));
      gravou = [];
    });

    Operacao op(String acao, String id,
            {Future<void> Function()? ate, Gravacao? jaGravada}) =>
        Operacao(
          acao,
          linhas: [LinhaMudada(antes: _l(id), depois: _l(id, valor: 1))],
          jaGravada: jaGravada,
          gravar: () async {
            await ate?.call();
            gravou.add('$acao $id');
            return null;
          },
        );

    test('a mesma ação na mesma linha não entra duas vezes', () async {
      final trava = Completer<void>();
      expect(fila.enfileirar(op('situação', 'a', ate: () => trava.future)),
          isTrue);
      expect(fila.enfileirar(op('situação', 'a')), isFalse);
      expect(fila.enfileirar(op('situação', 'b')), isTrue);
      await pumpEventQueue();
      expect(gravou, ['situação b'], reason: 'outra linha não espera');
      trava.complete();
      await fila.esvaziar();
      expect(gravou, ['situação b', 'situação a']);
    });

    test('ações diferentes na mesma linha gravam em ordem', () async {
      final trava = Completer<void>();
      fila.enfileirar(op('valor', 'a', ate: () => trava.future));
      fila.enfileirar(op('excluir', 'a'));
      await pumpEventQueue();
      expect(gravou, isEmpty);
      trava.complete();
      await fila.esvaziar();
      expect(gravou, ['valor a', 'excluir a']);
    });

    test('se a primeira falhar, a que contava com ela sai junto', () async {
      Object? erro;
      fila.enfileirar(
          op('valor', 'a',
              ate: () async =>
                  throw const PostgrestException(message: 'não', code: '500')),
          aoFalhar: (e) => erro = e);
      fila.enfileirar(op('excluir', 'a'));
      expect(mudancas.depoisDe(0), hasLength(2));
      await fila.esvaziar();
      expect(gravou, isEmpty);
      expect(erro, isA<PostgrestException>());
      expect(mudancas.depoisDe(0), isEmpty, reason: 'a tela volta ao que era');
    });

    test('tentar de novo pergunta antes se já gravou', () async {
      var chegou = false;
      final o = op('valor', 'a',
          ate: () async => throw const SocketException('caiu'),
          jaGravada: () async => chegou ? [_l('a', valor: 1)] : null);
      var falhas = 0;
      fila.enfileirar(o, aoFalhar: (_) => falhas++);
      await fila.esvaziar();
      expect(falhas, 1);

      chegou = true;
      fila.enfileirar(o, aoFalhar: (_) => falhas++);
      await fila.esvaziar();
      expect(falhas, 1);
      expect(gravou, isEmpty, reason: 'não repetiu a gravação');
      expect(mudancas.depoisDe(0).single.noAr, isFalse);
    });

    test('banco mudo não prende a linha para sempre', () async {
      Object? erro;
      fila.enfileirar(op('valor', 'a', ate: () => Completer<void>().future),
          aoFalhar: (e) => erro = e);
      await fila.esvaziar();
      expect(erro, isA<TimeoutException>());
      expect(fila.enfileirar(op('valor', 'a')), isTrue);
      await fila.esvaziar();
    });
  });

  test('a leitura feita depois da confirmação já traz a mudança', () {
    final m = Mudancas();
    final mudanca = Mudanca([LinhaMudada(depois: _l('a'))]);
    final antes = m.agora();
    m.aplicar(mudanca);
    expect(m.depoisDe(antes), [mudanca]);
    m.confirmar(mudanca);
    expect(m.depoisDe(antes), [mudanca]);
    expect(m.depoisDe(m.agora()), isEmpty);
  });

  test('o id que o banco criou passa a valer para o "Desfazer"', () {
    final m = Mudancas();
    final mudanca =
        Mudanca([LinhaMudada(antes: _l('a'), depois: _l('provisorio'))]);
    m.aplicar(mudanca);
    m.confirmar(mudanca, [_l('do-banco')]);
    expect(m.idNoServidor('provisorio'), 'do-banco');
    expect(m.chaveDe('do-banco'), 'provisorio',
        reason: 'a lista não anima a troca de id');
    expect(mudanca.linhas.single.depois!['id'], 'do-banco');
  });
}
