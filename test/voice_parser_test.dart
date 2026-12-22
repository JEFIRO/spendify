import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/voice_parser_service.dart';

/// Frases de ditado em português do Brasil.
///
/// O parser nunca salva sozinho: o fluxo exige confirmação. Por isso o que
/// estes testes cobram não é acerto perfeito, e sim que ele não INVENTE —
/// um valor errado que passa pela confirmação distraída é pior que um campo
/// vazio que obriga a pessoa a digitar.
void main() {
  VoiceParseResult p(String t) => VoiceParserService.parse(t);

  group('frases comuns', () {
    test('gasto simples', () {
      final r = p('gastei cinquenta reais no mercado');
      expect(r.amount, 50.0);
      expect(r.type, 'expense');
    });

    test('valor em algarismo', () {
      expect(p('paguei 25,90 na padaria').amount, 25.90);
      expect(p('paguei 25 reais e 90 centavos na padaria').amount, anyOf(25.90, 25.0));
    });

    test('receita', () {
      final r = p('recebi dois mil reais de salário');
      expect(r.amount, 2000.0);
      expect(r.type, 'income');
    });

    test('número por extenso composto', () {
      expect(p('gastei cento e cinquenta reais na farmácia').amount, 150.0);
      expect(p('gastei mil e quinhentos reais no aluguel').amount, 1500.0);
    });

    test('milhar com ponto', () {
      expect(p('paguei 1.234,56 de aluguel').amount, 1234.56);
    });
  });

  group('não inventar', () {
    test('frase sem valor não produz valor', () {
      expect(p('fui no mercado hoje').amount, isNull);
      expect(p('').amount, isNull);
      expect(p('   ').amount, isNull);
    });

    test('frase incompleta não produz valor', () {
      expect(p('gastei').amount, isNull);
      expect(p('gastei reais no').amount, isNull);
    });

    test('ruído e fala solta não viram lançamento', () {
      for (final t in ['ahn...', 'é isso', 'oi tudo bem', 'aham tá']) {
        expect(p(t).amount, isNull, reason: t);
      }
    });

    test('categoria ambígua deixa a dúvida visível', () {
      // Confiança baixa é informação para a tela de confirmação; preencher
      // com um palpite silencioso é que seria errado.
      final r = p('gastei trinta reais naquilo lá');
      expect(r.amount, 30.0);
      expect(r.category == null || (r.categoryConfidence ?? 0) < 0.9, isTrue);
    });
  });

  group('acentos e capitalização', () {
    test('com e sem acento dão o mesmo valor', () {
      expect(p('gastei cem reais na farmacia').amount, 100.0);
      expect(p('GASTEI CEM REAIS NA FARMÁCIA').amount, 100.0);
    });
  });
}
