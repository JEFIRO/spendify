// O cartão de um lançamento que veio de fora, e o que nunca pode entrar.
//
// O risco nº 4 do PRD mora aqui: um pagamento de fatura importado como despesa
// conta duas vezes as compras que já estavam lançadas.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance/card_validation.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/csv_import_service.dart';
import 'package:spendify/services/sms_parser_service.dart';
import 'package:spendify/services/voice_parser_service.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';

CardModel cartao(String id, String? last4) => CardModel(
    id: id, userId: 'u', name: id, closingDay: 20, dueDay: 28, last4: last4);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final nu = cartao('nu', '1234');
  final itau = cartao('itau', '9876');
  final cartoes = [nu, itau];

  CardModel? doSms(String texto, {bool despesa = true, CardModel? escolhido}) =>
      cartaoDoSms(texto,
          despesa: despesa, cartoes: cartoes, escolhido: escolhido);

  group('cartão do SMS', () {
    test('o final citado manda, mesmo com outro cartão escolhido', () {
      expect(
          doSms('Compra aprovada no cartao final 1234 PADARIA R\$ 25,90')?.id,
          'nu');
      expect(
          doSms('Compra aprovada no cartao final 1234 PADARIA R\$ 25,90',
                  escolhido: itau)
              ?.id,
          'nu');
    });

    test('sem final na mensagem vale o escolhido', () {
      expect(doSms('Compra aprovada PADARIA R\$ 25,90'), isNull);
      expect(doSms('Compra aprovada PADARIA R\$ 25,90', escolhido: itau)?.id,
          'itau');
    });

    test('compra no débito não é do cartão: já saiu da conta', () {
      const sms = 'Compra no débito cartao final 1234 PADARIA R\$ 25,90';
      expect(doSms(sms), isNull);
      expect(doSms(sms, escolhido: itau), isNull);
      expect(
          doSms('Compra no cartao de credito final 1234, sem debito hoje')?.id,
          'nu');
    });

    test('dinheiro que entrou só vai para o cartão se for estorno', () {
      expect(doSms('Pix recebido de R\$ 50,00', despesa: false, escolhido: nu),
          isNull);
      expect(
          doSms('Estorno de R\$ 50,00 no cartao final 9876', despesa: false)
              ?.id,
          'itau');
    });
  });

  group('o que nunca vira lançamento', () {
    int quantos(String sms) => SmsParserService.parseAll([sms]).length;

    test('fatura do cartão fechada, vencendo ou paga', () {
      expect(
          quantos('Pagamento da fatura do cartao final 1234 no valor de '
              'R\$ 500,00 confirmado'),
          0);
      expect(
          quantos('Sua fatura do cartão final 1234 de R\$ 500,00 foi debitada'),
          0);
    });

    test('conta de luz que se chama fatura continua entrando', () {
      expect(quantos('Pagamento da fatura CEMIG de R\$ 120,00 efetuado'), 1);
    });

    test('compra que cita a fatura continua sendo compra', () {
      expect(
          quantos('Compra aprovada no cartão final 1234 PADARIA R\$ 25,90. '
              'Entra na próxima fatura.'),
          1);
    });

    test('compra recusada ou não concluída, no SMS e na planilha', () {
      expect(
          quantos('Compra no cartao final 1234 de R\$ 80,00 nao foi concluida'),
          0);
      final linhas = CsvImportService.interpretar([
        ['Data', 'Descrição', 'Valor', 'Situação'],
        ['10/12/2026', 'Mercado', '-80,00', 'Não concluída'],
        ['11/12/2026', 'Mercado', '-90,00', 'Aprovada'],
        ['12/12/2026', 'Cancelamento de seguro', '30,00', 'Aprovada'],
      ], const CsvMapa(data: 0, descricao: 1, valor: 2));
      expect(linhas.map((l) => l.valida), [false, true, true]);
      expect(linhas.first.problema, contains('não concluída'));
    });
  });

  group('ditado', () {
    test('o final não é lido como valor', () {
      for (final frase in [
        'gastei 50 reais no mercado no cartão final 1234',
        'compra no cartão final 1234 de 50 reais no mercado',
      ]) {
        expect(cartaoDaCompra(frase, cartoes)?.id, 'nu', reason: frase);
        expect(VoiceParserService.parse(semFinalDoCartao(frase)).amount, 50,
            reason: frase);
      }
    });

    test('sem final, a frase passa intacta', () {
      const frase = 'gastei 1234 reais no mercado';
      expect(semFinalDoCartao(frase), frase);
    });
  });

  group('planilha da fatura', () {
    List<LinhaDaFatura> tipos(List<(double, String)> linhas) {
      final positivas = comprasVemPositivas(linhas.map((l) => l.$1));
      return [
        for (final (v, texto) in linhas)
          linhaDaFatura(v, texto, comprasPositivas: positivas),
      ];
    }

    test('compras positivas, como o Nubank exporta', () {
      expect(
        tipos([
          (25.9, 'Padaria'),
          (80, 'Mercado'),
          (-500, 'Pagamento recebido'),
          (-10, 'Estorno de Padaria'),
          (12, 'Cinema'),
        ]),
        [
          LinhaDaFatura.compra,
          LinhaDaFatura.compra,
          LinhaDaFatura.pagamento,
          LinhaDaFatura.estorno,
          LinhaDaFatura.compra,
        ],
      );
    });

    test('compras negativas dão o mesmo resultado', () {
      expect(
        tipos([(-25.9, 'Padaria'), (-80, 'Mercado'), (500, 'PGTO FATURA')]),
        [
          LinhaDaFatura.compra,
          LinhaDaFatura.compra,
          LinhaDaFatura.pagamento,
        ],
      );
    });
  });

  group('validação do formulário', () {
    Map<CampoDoCartao, String> validar({
      String nome = 'Nubank',
      bool repetido = false,
      double limite = 1000,
      int? fecha = 20,
      int? vence = 28,
      String digitos = '',
    }) =>
        validarCartao(
          nome: nome,
          nomeRepetido: repetido,
          limite: limite,
          fechamento: fecha,
          vencimento: vence,
          digitos: digitos,
        );

    test('completo, com ou sem final, passa', () {
      expect(validar(), isEmpty);
      expect(validar(digitos: '1234', fecha: 31, vence: 1), isEmpty);
    });

    test('cada campo errado acusa só a si mesmo', () {
      expect(validar(nome: '  ').keys, [CampoDoCartao.nome]);
      expect(
          validar(repetido: true)[CampoDoCartao.nome], contains('Já existe'));
      expect(validar(limite: 0).keys, [CampoDoCartao.limite]);
      expect(validar(fecha: null).keys, [CampoDoCartao.fechamento]);
      expect(validar(vence: 32).keys, [CampoDoCartao.vencimento]);
      expect(validar(digitos: '123').keys, [CampoDoCartao.digitos]);
      expect(validar(digitos: '12a4').keys, [CampoDoCartao.digitos]);
    });
  });

  group('contraste', () {
    test('o texto lê em qualquer cor de cartão, nas duas pontas do gradiente',
        () {
      final cores = [
        ...paletaDeCartoes,
        for (var h = 0; h < 360; h += 10)
          for (final l in [0.1, 0.3, 0.5, 0.7, 0.9])
            HSLColor.fromAHSL(1, h.toDouble(), 0.8, l).toColor(),
      ];
      for (final cor in cores) {
        final tinta = textoSobre(cor);
        final ponta = Color.lerp(
            cor, tinta == Colors.white ? Colors.black : Colors.white, 0.22)!;
        expect(contraste(tinta, cor), greaterThanOrEqualTo(4.5));
        expect(contraste(tinta, ponta), greaterThanOrEqualTo(4.5));
      }
    });

    test('os chips de status leem no claro e no escuro', () {
      for (final tema in [AppTheme.lightTheme(), AppTheme.darkTheme()]) {
        final cs = tema.colorScheme;
        for (final s in StatusDaFatura.values) {
          final cor = corDoStatus(s, cs);
          final fundo = Color.alphaBlend(
              cor.withValues(alpha: 0.16), cs.surfaceContainerLow);
          expect(contraste(tintaLegivel(cor, fundo), fundo),
              greaterThanOrEqualTo(4.5),
              reason: '$s em ${cs.brightness}');
        }
      }
    });
  });
}
