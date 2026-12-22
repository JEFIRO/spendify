// O alcance de uma correção numa conta fixa: o que viaja para os outros
// meses, e o que fica onde está.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/series_edit.dart';

TransactionModel ocorrencia(String id, DateTime data,
        {String status = 'pending'}) =>
    TransactionModel(
      id: id,
      userId: 'user-1',
      amount: 100,
      description: 'Internet',
      type: 'expense',
      category: 'Contas',
      date: data,
      recurrenceId: 'serie-1',
      confirmationStatus: status,
    );

final gravados = <String, dynamic>{
  'amount': 120.0,
  'description': 'Internet 500 mega',
  'category': 'Contas',
  'subcategory': 'Internet',
  'account_id': 'conta-1',
  'notes': 'plano novo',
  'tags': ['casa'],
  'date': '2026-12-28',
  'due_date': '2026-12-28',
  'settled_date': '2026-12-28',
  'confirmation_status': 'confirmed',
};

void main() {
  group('o que viaja', () {
    test('1) a série recebe o que a descreve', () {
      final vai = oQueVaiParaASerie(gravados);
      expect(vai['amount'], 120.0);
      expect(vai['description'], 'Internet 500 mega');
      expect(vai['subcategory'], 'Internet');
      expect(vai['account_id'], 'conta-1');
      expect(vai['notes'], 'plano novo');
      expect(vai['tags'], ['casa']);
    });

    test('2) datas e efetivação são de um mês só, e não viajam', () {
      final vai = oQueVaiParaASerie(gravados);
      for (final campo in const [
        'date',
        'due_date',
        'settled_date',
        'confirmation_status',
      ]) {
        expect(vai.containsKey(campo), isFalse, reason: campo);
      }
    });
  });

  group('quem é alcançado', () {
    final serie = [
      ocorrencia('a', DateTime(2026, 10, 28), status: 'confirmed'),
      ocorrencia('b', DateTime(2026, 11, 28), status: 'confirmed'),
      ocorrencia('c', DateTime(2026, 12, 28)),
      ocorrencia('d', DateTime(2027, 1, 28)),
    ];
    final atual = serie[2];

    test('3) "só esta" não toca em mais ninguém', () {
      expect(
        ocorrenciasAlcancadas(
            alcance: AlcanceDaEdicao.soEsta, serie: serie, atual: atual),
        isEmpty,
      );
    });

    test('4) "esta e as próximas" pega só o que vem depois', () {
      final alvos = ocorrenciasAlcancadas(
          alcance: AlcanceDaEdicao.estaEAsProximas, serie: serie, atual: atual);
      expect(alvos.map((o) => o.id), ['d']);
    });

    test('5) "todas" pega o passado também', () {
      final alvos = ocorrenciasAlcancadas(
          alcance: AlcanceDaEdicao.todas, serie: serie, atual: atual);
      expect(alvos.map((o) => o.id), ['a', 'b', 'd']);
    });

    test('6) a linha aberta nunca entra duas vezes', () {
      for (final alcance in AlcanceDaEdicao.values) {
        final alvos =
            ocorrenciasAlcancadas(alcance: alcance, serie: serie, atual: atual);
        expect(alvos.any((o) => o.id == atual.id), isFalse);
      }
    });

    test('7) duas no mesmo dia não arrastam uma à outra', () {
      final gemea = ocorrencia('e', DateTime(2026, 12, 28));
      final alvos = ocorrenciasAlcancadas(
        alcance: AlcanceDaEdicao.estaEAsProximas,
        serie: [...serie, gemea],
        atual: atual,
      );
      expect(alvos.map((o) => o.id), ['d']);
    });
  });

  group('o molde da recorrência', () {
    test('8) leva o que a série repete todo mês', () {
      final molde = moldeAtualizado(gravados);
      expect(molde['amount'], 120.0);
      expect(molde['description'], 'Internet 500 mega');
      expect(molde['category'], 'Contas');
      expect(molde['account_id'], 'conta-1');
    });

    test('9) o dia do vencimento não se muda por aqui', () {
      final molde = moldeAtualizado(gravados);
      expect(molde.containsKey('day_of_month'), isFalse);
      expect(molde.containsKey('due_date'), isFalse);
      expect(molde.containsKey('date'), isFalse);
    });

    test('10) conta em branco é uma escolha, e é gravada', () {
      final molde = moldeAtualizado({...gravados, 'account_id': null});
      expect(molde.containsKey('account_id'), isTrue);
      expect(molde['account_id'], isNull);
    });
  });

  test('11) a conta fixa que passa para o cartão leva o cartão', () {
    final noCartao = {
      ...gravados,
      'account_id': null,
      'card_id': 'cartao-1',
      'payment_method': 'credit',
    };
    final vai = oQueVaiParaASerie(noCartao);
    expect(vai['card_id'], 'cartao-1');
    expect(vai['payment_method'], 'credit');
    expect(moldeAtualizado(noCartao)['card_id'], 'cartao-1');
    // Quem não mexe em cartão não apaga o da série.
    expect(moldeAtualizado(gravados).containsKey('card_id'), isFalse);
  });
}
