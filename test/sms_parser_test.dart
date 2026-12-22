// O parser de SMS, e sobretudo o que ele precisa RECUSAR.
//
// O caso que motivou esta suíte: no app de referência, a mensagem
// "sua transacao nao foi concluida, verifique se ha saldo suficiente" virou uma
// despesa de R$ 8,00. A mensagem tem valor e tem verbo de operação, mas o
// dinheiro nunca saiu da conta — e um lançamento inventado assim é pior que
// nenhum, porque o cliente precisa descobrir sozinho que ele não existe.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/sms_parser_service.dart';

/// As mensagens de recusa, como os bancos brasileiros as escrevem. Fixtures
/// de verdade, não variações de uma frase só: cada banco tem a sua.
const _recusadas = <String>[
  'Sua transacao nao foi concluida, verifique se ha saldo suficiente. Valor: R\$ 8,00',
  'Sua transação não foi concluída, verifique se há saldo suficiente. Valor: R\$ 8,00',
  'CAIXA: Compra no valor de R\$ 25,90 NAO AUTORIZADA. Cartao final 1234.',
  'Nubank: sua compra de R\$ 149,90 foi recusada por saldo insuficiente.',
  'Itau: Pagamento de R\$ 1.200,00 negado. Entre em contato com a central.',
  'Santander: transacao de R\$ 80,00 cancelada pelo portador.',
  'Bradesco: nao foi possivel concluir o pagamento de R\$ 59,90.',
  'C6 Bank: compra de R\$ 32,00 nao aprovada - limite insuficiente.',
  'PicPay: falha na transacao de R\$ 15,00. Tente novamente.',
  'Inter: seu Pix de R\$ 300,00 nao foi efetivado.',
  'Nubank: cancelamento da compra de R\$ 45,00 no MERCADO X.',
];

/// As que continuam valendo: o parser não pode ficar medroso e passar a
/// descartar compra de verdade.
const _aprovadas = <String>[
  'Compra aprovada no cartao final 1234 PADARIA SAO JOSE R\$ 25,90',
  'CAIXA: Compra aprovada MERCADO X R\$ 1.234,56 em 05/12',
  'Pix enviado de R\$ 80,00 para JOAO P. em 05/12/2026',
];

void main() {
  group('Operação que não aconteceu', () {
    for (final msg in _recusadas) {
      test('descarta: "${msg.substring(0, msg.length.clamp(0, 54))}…"', () {
        expect(
          SmsParserService.parseAll([msg]),
          isEmpty,
          reason: 'recusa, negativa ou cancelamento não é lançamento',
        );
      });
    }

    test('o caso do app de referência não vira despesa de R\$ 8,00', () {
      final r = SmsParserService.parseAll([
        'Sua transacao nao foi concluida, verifique se ha saldo suficiente. '
            'Valor: R\$ 8,00',
      ]);
      expect(r, isEmpty);
    });

    test('uma recusa no meio de um lote não contamina as outras', () {
      final r = SmsParserService.parseAll([
        'Compra aprovada no cartao final 1234 PADARIA SAO JOSE R\$ 25,90',
        'Sua transacao nao foi concluida, verifique se ha saldo suficiente. '
            'Valor: R\$ 8,00',
        'CAIXA: Compra aprovada MERCADO X R\$ 1.234,56 em 05/12',
      ]);

      expect(r.length, 2);
      expect(r.every((t) => t.amount != 8.00), isTrue);
      expect(r.map((t) => t.amount).toSet(), {25.90, 1234.56});
    });
  });

  group('Estorno', () {
    test('"compra estornada" é crédito, não despesa', () {
      // Sem a regra do estorno, "compra" e "estornada" na mesma frase caíam no
      // desempate e lançavam de novo o gasto que o banco acabara de devolver.
      final r = SmsParserService.parseAll([
        'Nubank: sua compra de R\$ 25,90 no MERCADO X foi estornada.',
      ]);

      expect(r.length, 1);
      expect(r.single.type, 'income');
      expect(r.single.amount, 25.90);
    });

    test('reembolso e devolução também são crédito', () {
      for (final msg in [
        'Itau: reembolso de R\$ 59,90 referente a compra no cartao final 1234.',
        'Pagamento de R\$ 40,00 devolvido para sua conta.',
      ]) {
        final r = SmsParserService.parseAll([msg]);
        expect(r.single.type, 'income', reason: msg);
      }
    });
  });

  group('O que continua valendo', () {
    for (final msg in _aprovadas) {
      test('lê: "${msg.substring(0, msg.length.clamp(0, 44))}…"', () {
        final r = SmsParserService.parseAll([msg]);
        expect(r.length, 1, reason: msg);
        expect(r.single.amount, greaterThan(0));
      });
    }

    test('compra aprovada é despesa, com valor e estabelecimento', () {
      final r = SmsParserService.parseAll([
        'Compra aprovada no cartao final 1234 PADARIA SAO JOSE R\$ 25,90',
      ]);

      expect(r.single.type, 'expense');
      expect(r.single.amount, 25.90);
      expect(r.single.merchant.toLowerCase(), contains('padaria'));
    });

    test('Pix recebido é receita', () {
      final r = SmsParserService.parseAll([
        'Nubank: Voce recebeu um Pix de R\$ 150,00 de Maria Silva',
      ]);

      expect(r.single.type, 'income');
      expect(r.single.amount, 150.00);
    });

    test('código de verificação continua descartado', () {
      expect(
        SmsParserService.parseAll([
          'Seu codigo e 123456. Nao compartilhe com ninguem.',
        ]),
        isEmpty,
      );
    });
  });
}
