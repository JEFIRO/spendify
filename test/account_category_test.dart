// A categoria da conta, agora que o ícone viaja pelo nome.
//
// O ponto desses testes é a ida e a volta pelo banco: o que `toRow` grava em
// `category_icon` é o que `fromRow` consegue ler de volta. Era aqui que o
// formato antigo falhava — ele gravava um `codePoint`, e um `codePoint` que o
// pacote de ícones renumerasse voltaria como outro desenho.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

Map<String, dynamic> _linhaDe(AccountCategory c) => Account(
      userId: 'u1',
      nome: 'Conta',
      categoria: c,
      saldoInicial: 0,
    ).toRow();

const _roxo = Color(0xFFC58AF9);

void main() {
  group('categoria da conta', () {
    test('o ícone vai e volta pelo nome', () {
      const criada = AccountCategory(
        nome: 'Corretora',
        cor: _roxo,
        iconeNome: 'trend_up',
        kind: AccountKind.other,
      );

      final linha = _linhaDe(criada);
      expect(linha['category_icon'], 'trend_up');

      final lida = AccountCategory.fromRow(linha, AccountKind.other);
      expect(lida.nome, 'Corretora');
      expect(lida.iconeNome, 'trend_up');
      expect(lida.icone, iconePeloNome('trend_up'));
      expect(lida.cor.toARGB32(), criada.cor.toARGB32());
    });

    test('nome que o catálogo não conhece cai no ícone do kind', () {
      final linha = _linhaDe(const AccountCategory(
        nome: 'Corretora',
        cor: _roxo,
        iconeNome: 'trend_up',
        kind: AccountKind.other,
      ));
      linha['category_icon'] = 'icone_que_nao_existe';

      final lida = AccountCategory.fromRow(linha, AccountKind.savings);
      expect(lida.iconeNome, AccountCategory.reserva.iconeNome);
    });

    test('sem category_name, a linha cai na categoria do kind', () {
      final lida = AccountCategory.fromRow(
          const <String, dynamic>{}, AccountKind.checking);
      expect(lida, AccountCategory.contaCorrente);
    });

    test('todas as fixas têm ícone no catálogo', () {
      for (final c in AccountCategory.padroes) {
        expect(temIcone(c.iconeNome), isTrue,
            reason: '${c.nome} aponta para "${c.iconeNome}"');
      }
    });

    test('duas categorias com o mesmo nome e ícones diferentes não são iguais',
        () {
      const a = AccountCategory(
          nome: 'X',
          cor: _roxo,
          iconeNome: 'bank',
          kind: AccountKind.other);
      const b = AccountCategory(
          nome: 'X',
          cor: _roxo,
          iconeNome: 'wallet',
          kind: AccountKind.other);
      expect(a == b, isFalse);
    });
  });
}
