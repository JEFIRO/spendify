import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/csv/cabecalho_csv.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';

import 'apoio/planilhas.dart';

/// Os casos de robustez que o briefing lista: codificação, cabeçalho fora de
/// ordem, linhas estragadas e volume.
void main() {
  group('codificação', () {
    const planilha = 'Data;Descrição;Valor\n01/12/2026;Alimentação;-10,00\n';

    test('UTF-8 com BOM não estraga o primeiro cabeçalho', () {
      // O Excel brasileiro escreve BOM. Se ele sobrevive até aqui, o
      // cabeçalho "Data" chega como "\uFEFFData" e deixa de ser reconhecido:
      // o cliente vê a coluna de data como "não identificada" e acha que o
      // app não entende o arquivo do próprio banco dele.
      final r = lerBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(planilha)]);
      expect(r.cabecalho!.first, 'Data');
      expect(r.linhas.single.descricao, 'Alimentação');
      expect(r.formato.codificacao, CodificacaoCsv.utf8);
    });

    test('Latin-1 mantém o acento', () {
      final r = lerBytes(latin1.encode(planilha));
      expect(r.linhas.single.descricao, 'Alimentação');
      expect(r.formato.codificacao, CodificacaoCsv.latin1);
    });

    test('Windows-1252 mantém aspas curvas e travessão', () {
      final r = lerBytes([
        ...latin1.encode('Data;Descrição;Valor\n01/12/2026;Pão '),
        0x96, 0x20, 0x93, 0x41, 0x94, //
        ...latin1.encode(';-10,00\n'),
      ]);
      expect(r.linhas.single.descricao, 'Pão – “A”');
    });
  });

  group('cabeçalho', () {
    test('fora de ordem é reconhecido pelo nome, não pela posição', () {
      final c = colunasDosTitulos(['Valor', 'Data', 'Histórico']);
      expect(c[0], CampoCsv.valor);
      expect(c[1], CampoCsv.data);
    });

    test('coluna faltando não vira palpite', () {
      expect(colunasDosTitulos(['Data', 'Valor']).values,
          isNot(contains(CampoCsv.descricao)));
    });
  });

  group('linhas estragadas', () {
    test('vazias, curtas e sem valor não derrubam a leitura', () {
      final r = lerTexto('Data;Descrição;Valor\n'
          '01/12/2026;Mercado;-100,00\n'
          '\n'
          '02/12/2026;Sem valor\n'
          ';;\n'
          'nao-e-data;Lixo;abc\n'
          '03/12/2026;Padaria;-25,90\n');
      expect(r.linhas, hasLength(2),
          reason: 'só Mercado e Padaria são aproveitáveis');
      expect(r.ignoradas.map((i) => (i.numero, i.motivo)),
          [(4, MotivoCsv.incompleta), (6, MotivoCsv.data)],
          reason: 'as ruins precisam ser relatadas, não sumir');
    });

    test('aspas que não fecham não engolem o resto do arquivo', () {
      final r = lerTexto('Data;Descrição;Valor\n'
          '01/12/2026;"Bar do "Zé";-10,00\n'
          '02/12/2026;"Loja aberta;-20,00\n'
          '03/12/2026;"Loja; fechada";-30,00\n');
      expect(r.linhas.map((l) => (l.descricao, l.valor)), [
        ('Bar do Zé', -10.0),
        ('Loja aberta', -20.0),
        ('Loja; fechada', -30.0),
      ]);
    });

    test('célula que começa com = entra como texto, não como fórmula', () {
      final r =
          lerTexto('Data;Descrição;Valor\n01/12/2026;=SOMA(A1:A9);-10,00\n');
      expect(r.linhas.single.descricao, contains('SOMA'),
          reason: 'é texto esquisito, mas é o que o arquivo diz');
      expect(r.linhas.single.valor, -10.00);
    });
  });

  group('volume', () {
    test('5.000 linhas em tempo aceitável', () {
      final relogio = Stopwatch()..start();
      final r = lerTexto(planilhaGrande(5000));
      relogio.stop();

      expect(r.linhas, hasLength(5000));
      expect({for (final l in r.linhas) l.hash}, hasLength(5000));
      expect(relogio.elapsed.inSeconds, lessThan(10),
          reason: 'levou ${relogio.elapsedMilliseconds}ms');
      // ignore: avoid_print
      print('5.000 linhas em ${relogio.elapsedMilliseconds}ms');
    });
  });
}
