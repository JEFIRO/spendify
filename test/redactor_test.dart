// Nada do cliente sai no registro de auditoria.
//
// Cada teste planta um dado sensível fictício num evento e procura por ele no
// JSON final, inteiro e em pedaços.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/auditoria/redactor.dart';

const _sensiveis = <String, String>{
  'valor': r'R$ 1.234,56',
  'valor cru': '1234.56',
  'descrição': 'Consulta Dra. Helena',
  'conta': 'Nubank da Marina',
  'conta de uma palavra': 'Nubank',
  'categoria em minúsculas': 'farmacia',
  'nome': 'Marina Albuquerque',
  'e-mail': 'marina@exemplo.com',
  'telefone': '+5511987654321',
  'cpf': '123.456.789-09',
  'cartão': '4111111111111111',
  'token': 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.assinatura',
  'sms': r'Compra de R$ 82,10 APROVADA em PADARIA SOL cartao final 4321',
  'linha de csv': '05/12/2026;Farmacia Vida;-45,90',
};

void _naoVaza(Object? saida, String segredo) {
  final json = jsonEncode(saida).toLowerCase();
  final pedacos = segredo
      .toLowerCase()
      .split(RegExp(r'[\s;/]+'))
      .where((p) => p.length > 3);
  for (final p in [segredo.toLowerCase(), ...pedacos]) {
    expect(json, isNot(contains(p)), reason: 'vazou "$p" em $json');
  }
}

void main() {
  _sensiveis.forEach((nome, segredo) {
    test('$nome não sai por nenhum campo permitido', () {
      for (final campo in Redactor.camposPermitidos.keys) {
        _naoVaza(Redactor.payload({campo: segredo}), segredo);
        _naoVaza(
            Redactor.payload({
              campo: [segredo]
            }),
            segredo);
        _naoVaza(
            Redactor.payload({
              campo: {'tela': segredo}
            }),
            segredo);
      }
    });

    test('$nome não sai dentro da trilha, da mensagem nem da pilha', () {
      final saida = Redactor.payload({
        'trilha': [
          for (final c in ['tipo', 'tela', 'acao', 'alvo', 'ms', 'ok', 'extra'])
            {c: segredo},
        ],
        'mensagem': 'duplicate key value violates constraint: $segredo',
        'pilha': '#0 $segredo\n#1 A.b (package:x/y.dart:1:2) $segredo',
      });
      _naoVaza(saida, segredo);
    });

    test('$nome não sai por campo fora da lista, tela ou código', () {
      expect(
          Redactor.payload({'descricao': segredo, 'amount': segredo}), isEmpty);
      _naoVaza(Redactor.tela('/Tela?x=$segredo'), segredo);
      _naoVaza(Redactor.codigoDeErro(segredo), segredo);
    });
  });

  test('o erro do Postgres perde o dado e conserva o sentido', () {
    expect(
      Redactor.payload({
        'mensagem': 'duplicate key value violates unique constraint '
            '"accounts_name_key" Key (name)=(Nubank) already exists',
      })['mensagem'],
      'duplicate key value violates unique constraint ▢ key ▢ exists',
    );
  });

  test('o que serve ao diagnóstico passa', () {
    final p = {
      'origem': 'BottomNav',
      'alvo': 'rpc/settle_transaction',
      'metodo': 'POST',
      'status': 200,
      'entidade_id': '10000000-0000-4000-8000-000000000001',
      'faixa_valor': Redactor.faixaDeValor(-320.5),
    };
    expect(Redactor.payload(p), p);
    expect(p['faixa_valor'], '100-500');
    expect(Redactor.tela('/BottomNav'), 'BottomNav');
    expect(Redactor.codigoDeErro('PGRST116'), 'PGRST116');
    expect(
      Redactor.payload({
        'pilha': '#0      CardsRepository.pagar '
            '(package:spendify/data/repositories/cards_repository.dart:150:7)',
      })['pilha'],
      hasLength(1),
    );
  });

  test('a trilha guarda só os últimos 50 passos', () {
    final t = Redactor.payload({
      'trilha': [
        for (var i = 0; i < 80; i++) {'tipo': 'tela', 'ms': i}
      ],
    })['trilha']! as List;
    expect(t, hasLength(50));
    expect((t.first as Map)['ms'], 30);
  });
}
