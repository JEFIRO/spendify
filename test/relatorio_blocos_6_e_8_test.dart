import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/model/month_report_model.dart';
import 'package:spendify/services/pdf_report_service.dart';

/// Os blocos 6 e 8 do PRD: "principais pontos identificados" e "plano de ações
/// para o próximo período". São os únicos dois blocos que não saem de conta
/// nenhuma — vêm do que o profissional escreveu na revisão.
void main() {
  setUpAll(() => initializeDateFormatting('pt_BR', null));

  Map<String, dynamic> cru({Object? pontos, Object? plano}) => {
        'liberado': true,
        'estado': 'approved',
        'mes': '2026-12-01',
        'resumo': {
          'entrou': 1743.0,
          'saiu': 1900.0,
          'margem': -157.0,
          'saldo': -400.0,
        },
        'pontos_identificados': pontos,
        'plano_de_acoes': plano,
      };

  test('o relatório carrega os dois textos do profissional', () {
    final r = MonthReport.fromJson(cru(
      pontos: 'O mercado passou de metade das despesas.',
      plano: 'Fechar a fatura do cartão antes do dia 20.',
    ));
    expect(r.pontosIdentificados, 'O mercado passou de metade das despesas.');
    expect(r.planoDeAcoes, 'Fechar a fatura do cartão antes do dia 20.');
  });

  test('texto em branco conta como ausente, e não como bloco vazio', () {
    // O profissional que abre o campo, pensa e sai sem escrever manda "" ou
    // "   ", não null. Sem este tratamento o relatório ganharia um título com
    // nada embaixo.
    final r = MonthReport.fromJson(cru(pontos: '   ', plano: ''));
    expect(r.pontosIdentificados, isNull);
    expect(r.planoDeAcoes, isNull);
  });

  test('ausentes no JSON não quebram o relatório', () {
    final r = MonthReport.fromJson(cru());
    expect(r.pontosIdentificados, isNull);
    expect(r.planoDeAcoes, isNull);
    expect(r.liberado, isTrue);
  });

  test('os dois textos chegam ao PDF', () async {
    final r = MonthReport.fromJson(cru(
      pontos: 'Mercado virou o maior gasto do mes.',
      plano: 'Guardar duzentos reais por mes ate marco.',
    ));
    final bytes = await PdfReportService.gerar(
      r: r,
      transacoes: const [],
      nomeDoCliente: 'Teste',
      revisado: true,
    );
    expect(bytes, isNotEmpty);
    // O conteúdo do PDF é comprimido, então aqui só se verifica que gerar com
    // os dois blocos não quebra o layout. A conferência visual do texto foi
    // feita lendo o PDF de amostra.
    expect(bytes.length, greaterThan(1000));
  });
}
