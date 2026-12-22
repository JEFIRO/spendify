import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/csv_import_service.dart';

/// Os casos de robustez que o briefing lista: codificação, cabeçalho fora de
/// ordem, linhas estragadas e volume.
void main() {
  group('codificação', () {
    test('UTF-8 com BOM não estraga o primeiro cabeçalho', () {
      // O Excel brasileiro escreve BOM. Se ele sobrevive até aqui, o
      // cabeçalho "Data" chega como "\uFEFFData" e deixa de ser reconhecido:
      // o cliente vê a coluna de data como "não identificada" e acha que o
      // app não entende o arquivo do próprio banco dele.
      final mapa = CsvImportService.sugerirColunas(
          ['\uFEFFData', 'Descrição', 'Valor']);
      expect(mapa.data, 0, reason: 'o BOM comeu a coluna de data');
    });

    test('Latin-1 decodificado mantém o acento', () {
      final bytes = latin1.encode('Data;Descrição;Valor');
      expect(latin1.decode(bytes), contains('Descrição'));
    });

    test('bytes Latin-1 não são UTF-8 válido (por isso existe o fallback)', () {
      final bytes = latin1.encode('Alimentação');
      expect(() => utf8.decode(bytes), throwsFormatException);
    });
  });

  group('cabeçalho', () {
    test('fora de ordem é reconhecido pelo nome, não pela posição', () {
      final m = CsvImportService.sugerirColunas(['Valor', 'Data', 'Histórico']);
      expect(m.valor, 0);
      expect(m.data, 1);
    });

    test('coluna faltando não vira palpite', () {
      final m = CsvImportService.sugerirColunas(['Data', 'Valor']);
      expect(m.data, 0);
      expect(m.valor, 1);
      expect(m.descricao, isNull, reason: 'sem descrição, melhor nulo que chute');
    });
  });

  group('linhas estragadas', () {
    test('vazias, curtas e sem valor não derrubam a leitura', () {
      const csv = 'Data;Descrição;Valor\n'
          '01/12/2026;Mercado;-100,00\n'
          '\n'
          '02/12/2026;Sem valor\n'
          ';;\n'
          'nao-e-data;Lixo;abc\n'
          '03/12/2026;Padaria;-25,90\n';
      final linhas = CsvImportService.ler(csv);
      final r = CsvImportService.interpretar(
        linhas,
        CsvImportService.sugerirColunas(linhas.first),
      );
      final boas = r.where((l) => l.problema == null).toList();
      expect(boas.length, 2, reason: 'só Mercado e Padaria são aproveitáveis');
      expect(r.length, greaterThan(2), reason: 'as ruins precisam ser relatadas, não sumir');
    });

    test('célula que começa com = entra como texto, não como fórmula', () {
      const csv = 'Data;Descrição;Valor\n01/12/2026;=SOMA(A1:A9);-10,00\n';
      final linhas = CsvImportService.ler(csv);
      final r = CsvImportService.interpretar(
        linhas,
        CsvImportService.sugerirColunas(linhas.first),
      );
      expect(r.first.descricao, contains('SOMA'),
          reason: 'é texto esquisito, mas é o que o arquivo diz');
      expect(r.first.valor, -10.00);
    });
  });

  group('volume', () {
    test('5.000 linhas em tempo aceitável', () {
      final b = StringBuffer('Data;Descrição;Valor\n');
      for (var i = 0; i < 5000; i++) {
        b.writeln('${(i % 28) + 1}/12/2026;Compra $i;-${(i % 90) + 10},00');
      }
      final relogio = Stopwatch()..start();
      final linhas = CsvImportService.ler(b.toString());
      final r = CsvImportService.interpretar(
        linhas,
        CsvImportService.sugerirColunas(linhas.first),
      );
      relogio.stop();

      expect(r.where((l) => l.problema == null).length, 5000);
      expect(relogio.elapsed.inSeconds, lessThan(10),
          reason: 'levou ${relogio.elapsedMilliseconds}ms');
      // ignore: avoid_print
      print('5.000 linhas em ${relogio.elapsedMilliseconds}ms');
    });
  });
}
