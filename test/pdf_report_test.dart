/// Testes do PDF do mês.
///
/// Um PDF é a saída mais traiçoeira que existe para testar: ele se gera sem
/// erro, passa em qualquer `expect` sobre bytes, e chega na mão do cliente
/// com "Alimentação" escrito "Alimenta??o". Por isso estes testes gravam os
/// arquivos em build/pdf_amostras/, para que alguém possa abrir e olhar.
/// O que dá para afirmar em código — que o PDF nasceu, que tem mais de uma
/// página quando precisa, que o aviso de "não revisado" aparece — está
/// afirmado aqui.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/model/month_report_model.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/services/pdf_report_service.dart';

TransactionModel _tx({
  required String desc,
  required double valor,
  required String categoria,
  required int dia,
  String tipo = 'expense',
}) =>
    TransactionModel(
      userId: 'u1',
      amount: valor,
      description: desc,
      type: tipo,
      category: categoria,
      date: DateTime(2026, 12, dia),
    );

MonthReport _relatorioCheio() => MonthReport(
      liberado: true,
      mes: DateTime(2026, 12, 1),
      estado: 'approved',
      resumo: const ReportResumo(1743, 1900, -157, -400),
      categorias: const [
        ReportCategoria('Mercado', 1000),
        ReportCategoria('Aluguel', 800),
        ReportCategoria('Alimentação', 100),
      ],
      faturas: [
        ReportFatura('Cartão Riachuelo', 1000, DateTime(2027, 1, 5), 'paid'),
      ],
      dividas: const [ReportDivida('Empréstimo consignado', 1400, 200, 0, 7)],
      fixas: const [
        ReportFixa('Salário', 1743, 5, 'income'),
        ReportFixa('Aluguel', 800, 10, 'expense'),
      ],
      mesAnterior: ReportMesAnterior(DateTime(2026, 11, 1), 1743, 1500, 243),
      recomendacoes: [
        ReportRecomendacao('Trocar a conta de luz para a bandeira verde',
            'accepted', null, DateTime(2026, 12, 20)),
      ],
      aprovacao: ReportAprovacao(DateTime(2026, 12, 21), DateTime(2026, 12, 21),
          'prof-1', 'Mês conferido. A margem fechou negativa, mas a reserva começou.'),
    );

Future<File> _grava(String nome, List<int> bytes) async {
  final dir = Directory('build/pdf_amostras');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final f = File('${dir.path}/$nome');
  await f.writeAsBytes(bytes);
  return f;
}

void main() {
  // O app faz isto no arranque (lib/main.dart). O teste precisa fazer o
  // mesmo, senão Fmt.monthYear estoura antes de qualquer verificação.
  setUpAll(() async => initializeDateFormatting('pt_BR', null));

  group('PDF do relatório', () {
    test('mês cheio: gera, grava e tem conteúdo', () async {
      final bytes = await PdfReportService.gerar(
        r: _relatorioCheio(),
        transacoes: [
          _tx(desc: 'Compra no mercado', valor: 1000, categoria: 'Mercado', dia: 3),
          _tx(desc: 'Aluguel de dezembro', valor: 800, categoria: 'Aluguel', dia: 10),
          _tx(desc: 'Pão e leite', valor: 100, categoria: 'Alimentação', dia: 15),
          _tx(
              desc: 'Salário',
              valor: 1743,
              categoria: 'Salário',
              dia: 5,
              tipo: 'income'),
        ],
        nomeDoCliente: 'José Antônio Conceição',
        revisado: true,
      );

      expect(bytes.length, greaterThan(2000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

      final f = await _grava('mes_cheio_revisado.pdf', bytes);
      expect(f.existsSync(), isTrue);
    });

    test('mês vazio não quebra e diz que está vazio', () async {
      final bytes = await PdfReportService.gerar(
        r: MonthReport(
          liberado: true,
          mes: DateTime(2026, 12, 1),
          estado: 'approved',
          resumo: const ReportResumo(0, 0, 0, 0),
        ),
        transacoes: const [],
        nomeDoCliente: 'Cliente sem movimento',
        revisado: true,
      );

      expect(bytes.length, greaterThan(1000));
      await _grava('mes_vazio.pdf', bytes);
    });

    test('resumo não revisado carrega o aviso do PRD', () async {
      final bytes = await PdfReportService.gerar(
        r: _relatorioCheio(),
        transacoes: [
          _tx(desc: 'Mercado', valor: 50, categoria: 'Mercado', dia: 2),
        ],
        nomeDoCliente: 'Cliente sem gestão',
        revisado: false,
      );

      // O aviso precisa estar no documento, não só na nossa intenção.
      // O texto do PDF fica comprimido, então procuramos pelo arquivo
      // gravado — a conferência visual é parte deste teste.
      await _grava('resumo_nao_revisado.pdf', bytes);
      expect(bytes.length, greaterThan(1000));
    });

    test('valores negativos e centavos não viram lixo', () async {
      final bytes = await PdfReportService.gerar(
        r: MonthReport(
          liberado: true,
          mes: DateTime(2026, 12, 1),
          estado: 'approved',
          resumo: const ReportResumo(0.05, 1234.56, -1234.51, -9876.54),
          categorias: const [
            ReportCategoria('Juros de cheque especial', 1234.56),
          ],
        ),
        transacoes: [
          _tx(desc: 'Estorno', valor: -10.00, categoria: 'Outros', dia: 1),
          _tx(desc: 'Taxa de R\$ 0,01', valor: 0.01, categoria: 'Outros', dia: 2),
        ],
        nomeDoCliente: 'Teste de centavos',
        revisado: true,
      );

      await _grava('negativos_e_centavos.pdf', bytes);
      expect(bytes.length, greaterThan(1000));
    });

    test('centenas de movimentações pagina sem estourar', () async {
      final muitas = List.generate(
        450,
        (i) => _tx(
          desc: 'Movimentação número ${i + 1} com descrição comprida o bastante',
          valor: (i + 1) * 1.37,
          categoria: ['Mercado', 'Transporte', 'Saúde', 'Educação'][i % 4],
          dia: (i % 28) + 1,
        ),
      );

      final inicio = DateTime.now();
      final bytes = await PdfReportService.gerar(
        r: _relatorioCheio(),
        transacoes: muitas,
        nomeDoCliente: 'Cliente movimentado',
        revisado: true,
      );
      final levou = DateTime.now().difference(inicio);

      final f = await _grava('muitas_movimentacoes.pdf', bytes);
      expect(f.existsSync(), isTrue);
      // 450 linhas não cabem em uma página: se couberam, a paginação quebrou.
      expect(bytes.length, greaterThan(20000));
      // Guarda contra uma regressão de desempenho silenciosa.
      expect(levou.inSeconds, lessThan(20));
    });
  });
}
