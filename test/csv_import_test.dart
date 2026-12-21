// Ler extrato de banco brasileiro.
//
// O que quebra aqui não é a importação: é a interpretação. Data virada joga
// a movimentação para outro mês e o cliente só descobre no fechamento;
// vírgula lida como ponto transforma R$ 1.234,56 em R$ 1,23. Por isso cada
// formato que um banco daqui exporta tem um caso.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/csv_import_service.dart';

void main() {
  group('valor', () {
    test('formato brasileiro', () {
      expect(CsvImportService.parseValor('1.234,56'), 1234.56);
      expect(CsvImportService.parseValor('0,99'), 0.99);
      expect(CsvImportService.parseValor('1.000.000,00'), 1000000.00);
    });

    test('formato americano', () {
      expect(CsvImportService.parseValor('1,234.56'), 1234.56);
      expect(CsvImportService.parseValor('1234.56'), 1234.56);
    });

    test('inteiro sem decimal', () {
      expect(CsvImportService.parseValor('1500'), 1500);
    });

    test('três dígitos depois do separador são milhar, não centavo', () {
      // O erro que isto evita: ler mil e quinhentos como um e meio.
      expect(CsvImportService.parseValor('1.500'), 1500);
      expect(CsvImportService.parseValor('1,500'), 1500);
      expect(CsvImportService.parseValor('12.000'), 12000);
    });

    test('dois dígitos continuam sendo centavos', () {
      expect(CsvImportService.parseValor('1.50'), 1.50);
      expect(CsvImportService.parseValor('1,50'), 1.50);
    });

    test('saída vem negativa, de três jeitos', () {
      expect(CsvImportService.parseValor('-150,00'), -150.00);
      expect(CsvImportService.parseValor('(150,00)'), -150.00);
      expect(CsvImportService.parseValor('R\$ -150,00'), -150.00);
    });

    test('com símbolo e espaço', () {
      expect(CsvImportService.parseValor('R\$ 1.234,56'), 1234.56);
      expect(CsvImportService.parseValor(' 89,90 '), 89.90);
    });

    test('lixo devolve nulo', () {
      expect(CsvImportService.parseValor(''), isNull);
      expect(CsvImportService.parseValor('abc'), isNull);
      expect(CsvImportService.parseValor('-'), isNull);
    });
  });

  group('data', () {
    test('dia primeiro, que é o que banco daqui exporta', () {
      final d = CsvImportService.parseData('05/10/2026');
      expect(d, DateTime(2026, 10, 5));
    });

    test('não vira o dia com o mês', () {
      // 03/12 é 3 de dezembro, não 12 de março. Virar isto jogaria a
      // movimentação nove meses para trás.
      expect(CsvImportService.parseData('03/12/2026'), DateTime(2026, 12, 3));
    });

    test('aceita traço e ponto', () {
      expect(CsvImportService.parseData('05-10-2026'), DateTime(2026, 10, 5));
      expect(CsvImportService.parseData('05.10.2026'), DateTime(2026, 10, 5));
    });

    test('aceita ano primeiro', () {
      expect(CsvImportService.parseData('2026-10-05'), DateTime(2026, 10, 5));
    });

    test('ano de dois dígitos', () {
      expect(CsvImportService.parseData('05/10/26'), DateTime(2026, 10, 5));
    });

    test('recusa data que não existe, em vez de deslizar', () {
      // DateTime(2026, 2, 31) viraria 3 de março sem reclamar.
      expect(CsvImportService.parseData('31/02/2026'), isNull);
      expect(CsvImportService.parseData('32/01/2026'), isNull);
      expect(CsvImportService.parseData('05/13/2026'), isNull);
    });

    test('lixo devolve nulo', () {
      expect(CsvImportService.parseData(''), isNull);
      expect(CsvImportService.parseData('ontem'), isNull);
      expect(CsvImportService.parseData('05/10'), isNull);
    });
  });

  group('separador', () {
    test('ponto e vírgula, o mais comum aqui', () {
      expect(
        CsvImportService.detectarSeparador('Data;Valor;Descrição\n'),
        ';',
      );
    });

    test('vírgula', () {
      expect(CsvImportService.detectarSeparador('Date,Amount,Memo\n'), ',');
    });

    test('tabulação', () {
      expect(
        CsvImportService.detectarSeparador('Data\tValor\tDescrição\n'),
        '\t',
      );
    });
  });

  group('cabeçalho', () {
    test('reconhece nomes em português', () {
      final m = CsvImportService.sugerirColunas(
          ['Data', 'Histórico', 'Valor', 'Saldo']);
      expect(m.data, 0);
      expect(m.descricao, 1);
      expect(m.valor, 2);
      expect(m.completo, isTrue);
    });

    test('reconhece nomes em inglês', () {
      final m = CsvImportService.sugerirColunas(['Date', 'Description', 'Amount']);
      expect(m.data, 0);
      expect(m.descricao, 1);
      expect(m.valor, 2);
    });

    test('cabeçalho que não dá para adivinhar fica incompleto', () {
      final m = CsvImportService.sugerirColunas(['A', 'B', 'C']);
      expect(m.completo, isFalse);
    });
  });

  group('planilha inteira', () {
    const extrato = '''
Data;Histórico;Valor
05/10/2026;Mercado Dia;-152,40
07/10/2026;Salário;3.500,00
10/10/2026;;-80,00
99/99/2026;Linha podre;-10,00
''';

    test('lê e interpreta, separando o que não serve', () {
      final linhas = CsvImportService.ler(extrato);
      final mapa = CsvImportService.sugerirColunas(linhas.first);
      final interpretadas = CsvImportService.interpretar(linhas, mapa);

      expect(interpretadas.length, 4);

      final boas = interpretadas.where((l) => l.valida).toList();
      expect(boas.length, 2);
      expect(boas[0].valor, -152.40);
      expect(boas[0].descricao, 'Mercado Dia');
      expect(boas[1].valor, 3500.00);

      final ruins = interpretadas.where((l) => !l.valida).toList();
      expect(ruins.length, 2);
      expect(ruins[0].problema, 'Sem descrição');
      expect(ruins[1].problema, 'Data não entendida');
    });

    test('a mesma linha dá o mesmo hash, em qualquer ordem', () {
      final a = CsvImportService.interpretar(
        CsvImportService.ler(extrato),
        CsvImportService.sugerirColunas(CsvImportService.ler(extrato).first),
      ).firstWhere((l) => l.valida);

      // Mesma movimentação, planilha com uma coluna a mais e outra ordem.
      const outra = '''
Agência;Data;Histórico;Valor
0001;05/10/2026;Mercado Dia;-152,40
''';
      final linhas = CsvImportService.ler(outra);
      final b = CsvImportService
          .interpretar(linhas, CsvImportService.sugerirColunas(linhas.first))
          .firstWhere((l) => l.valida);

      expect(b.hash, a.hash,
          reason: 'reexportar a planilha não pode criar duplicata');
    });

    test('linhas diferentes dão hashes diferentes', () {
      final linhas = CsvImportService.ler(extrato);
      final todas = CsvImportService
          .interpretar(linhas, CsvImportService.sugerirColunas(linhas.first))
          .where((l) => l.valida)
          .map((l) => l.hash)
          .toSet();
      expect(todas.length, 2);
    });
  });
}
