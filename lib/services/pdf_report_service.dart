/// O relatório do mês em PDF.
///
/// Tudo aqui é função pura: entra um [MonthReport], uma lista de
/// movimentações e um nome; sai um PDF em bytes. Nada de Supabase, nada de
/// GetX, nada de disco. É o que permite gerar o arquivo dentro de um teste e
/// olhar o resultado — um PDF é a espécie de saída que passa em todo teste
/// automático e ainda assim sai com o acento quebrado na mão do cliente.
///
/// Sobre a fonte: o pacote `pdf` traz as Type1 padrão, que codificam
/// WinAnsi/Latin-1. Todo o português cabe em Latin-1 (á à â ã é ê í ó ô õ ú
/// ç), então não embutimos TTF nenhuma. Isso evita somar ~300 KB ao APK e
/// evita carregar uma licença de fonte para dentro do projeto. O teste
/// `pdf_report_test.dart` grava um PDF com acentos de propósito, justamente
/// para que essa decisão não vire fé.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../config/formatters.dart';
import '../model/month_report_model.dart';
import '../model/transaction_model.dart';
import '../model/wallet/extrato_mensal.dart';

class PdfReportService {
  const PdfReportService._();

  static const _tinta = PdfColor.fromInt(0xFF101828);
  static const _suave = PdfColor.fromInt(0xFF667085);
  static const _linha = PdfColor.fromInt(0xFFE4E7EC);
  static const _verde = PdfColor.fromInt(0xFF067647);
  static const _vermelho = PdfColor.fromInt(0xFFB42318);
  static const _avisoFundo = PdfColor.fromInt(0xFFFFFAEB);
  static const _avisoBorda = PdfColor.fromInt(0xFFF79009);

  /// Gera o PDF.
  ///
  /// [revisado] decide a identidade do documento, e é a regra da seção 7 do
  /// PRD, não um detalhe de layout: no plano sem gestão o cliente exporta um
  /// resumo dos próprios dados, e esse material **não pode** se apresentar
  /// como relatório revisado. Por isso o aviso não é rodapé discreto — é a
  /// primeira coisa depois do título, na cor de alerta.
  static Future<Uint8List> gerar({
    required MonthReport r,
    required List<TransactionModel> transacoes,
    required String nomeDoCliente,
    required bool revisado,
  }) async {
    final doc = pw.Document(
      title: '${revisado ? 'Relatório' : 'Resumo'} de ${Fmt.monthYear(r.mes)}',
      author: nomeDoCliente,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        // O padrão do pacote é 20 páginas, e um mês com algumas centenas de
        // movimentações passa disso — a exportação falhava inteira, com
        // exceção, justamente para o cliente que mais registra. O teto alto
        // continua sendo um teto: ele existe para que um widget que não saiba
        // quebrar estoure com erro em vez de gerar páginas para sempre.
        maxPages: 500,
        margin: const pw.EdgeInsets.fromLTRB(40, 44, 40, 48),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 14),
                child: pw.Text(
                  '${revisado ? 'Relatório' : 'Resumo'} de ${Fmt.monthYear(r.mes)} · $nomeDoCliente',
                  style: pw.TextStyle(fontSize: 8, color: _suave),
                ),
              ),
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                revisado
                    ? 'Relatório revisado profissionalmente.'
                    : 'Resumo dos seus próprios dados. Não revisado profissionalmente.',
                style: pw.TextStyle(fontSize: 7.5, color: _suave),
              ),
              pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                  style: pw.TextStyle(fontSize: 7.5, color: _suave)),
            ],
          ),
        ),
        build: (ctx) => [
          ..._capa(r, nomeDoCliente, revisado),
          if (r.resumo != null) ..._resumo(r.resumo!),
          if (r.categorias.isNotEmpty) ..._categorias(r.categorias),
          if (r.dividas.isNotEmpty) ..._dividas(r.dividas),
          if (r.mesAnterior != null && r.resumo != null)
            ..._comparativo(r.resumo!, r.mesAnterior!),
          if (r.faturas.isNotEmpty) ..._faturas(r.faturas),
          if (r.fixas.isNotEmpty) ..._fixas(r.fixas),
          // Blocos 6, 7 e 8 do PRD, nesta ordem e junto: o que o profissional
          // viu, o que ele recomenda e o que fazer no próximo mês. Separá-los
          // por tabelas de números no meio quebraria a leitura — é aqui que o
          // relatório deixa de ser extrato e vira orientação.
          if (r.pontosIdentificados != null)
            ..._textoDoProfissional(
                'Principais pontos identificados', r.pontosIdentificados!),
          if (r.recomendacoes.isNotEmpty) ..._recomendacoes(r.recomendacoes),
          if (r.planoDeAcoes != null)
            ..._textoDoProfissional(
                'Plano de ações para o próximo período', r.planoDeAcoes!),
          if (revisado && r.aprovacao != null) ..._assinatura(r.aprovacao!),
          ..._movimentacoes(transacoes),
        ],
      ),
    );

    return doc.save();
  }

  /// O extrato do mês. São os números da tela, na ordem do calendário.
  static Future<Uint8List> extrato(
    ExtratoParaExportar x, {
    required DateTime geradoEm,
  }) async {
    final e = x.extrato;
    final totais = x.totais;
    final titulo = 'Extrato de ${Fmt.monthYear(x.mes)}';
    PdfColor cor(double v) => v < 0 ? _vermelho : _tinta;
    pw.Widget nota(String s) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child:
              pw.Text(s, style: const pw.TextStyle(fontSize: 8.5, color: _suave)),
        );

    final doc = pw.Document(title: titulo);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 500,
        margin: const pw.EdgeInsets.fromLTRB(40, 44, 40, 48),
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Gerado em ${Fmt.date(geradoEm)}. '
                'Não revisado profissionalmente.',
                style: const pw.TextStyle(fontSize: 7.5, color: _suave),
              ),
              pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                  style: const pw.TextStyle(fontSize: 7.5, color: _suave)),
            ],
          ),
        ),
        build: (_) => [
          pw.Text(titulo,
              style: pw.TextStyle(
                  fontSize: 22, fontWeight: pw.FontWeight.bold, color: _tinta)),
          pw.SizedBox(height: 3),
          pw.Text(
              '${Fmt.date(x.mes)} a '
              '${Fmt.date(DateTime(x.mes.year, x.mes.month + 1, 0))} · '
              '${x.conta}',
              style: const pw.TextStyle(fontSize: 11, color: _suave)),
          pw.SizedBox(height: 14),
          pw.Row(children: [
            _celula('Saldo inicial', Fmt.money(e.inicial), cor(e.inicial)),
            _celula('Saldo atual', Fmt.money(e.atual), cor(e.atual)),
            _celula('Saldo previsto', Fmt.money(e.previsto), cor(e.previsto)),
          ]),
          pw.SizedBox(height: 10),
          pw.Row(children: [
            _celula('Receitas', Fmt.money(totais.receitas), _verde),
            _celula('Despesas', Fmt.money(totais.despesas), _vermelho),
            _celula('Transferências', Fmt.money(totais.transferencias), _tinta),
          ]),
          pw.SizedBox(height: 18),
          if (e.total == 0)
            pw.Text('Nenhum lançamento neste mês.',
                style: const pw.TextStyle(fontSize: 10, color: _suave))
          else
            _tabela(
              ['Data', 'Lançamento', 'Conta', 'Valor'],
              [
                for (final d in x.dias) ...[
                  for (final l in d.linhas)
                    [
                      Fmt.date(d.dia),
                      [
                        l.t.description,
                        if (l.selo != null) '(${l.selo})',
                        if (!l.efetivada) '- pendente',
                      ].join(' '),
                      x.contaDe(l),
                      Fmt.money(l.valor),
                    ],
                  ['', 'Saldo em ${Fmt.dayMonth(d.dia)}', '', Fmt.money(d.saldo)],
                ],
              ],
            ),
          nota('O saldo de cada dia inclui o que ainda está pendente.'),
          if (x.linhas.any((l) => l.t.cardId != null))
            nota('Compras no cartão aparecem no dia da compra e entram em '
                'despesas. O saldo só muda quando a fatura é paga.'),
        ],
      ),
    );
    return doc.save();
  }

  // ---------------------------------------------------------------- partes

  static List<pw.Widget> _capa(MonthReport r, String nome, bool revisado) {
    return [
      pw.Text(revisado ? 'Relatório do mês' : 'Resumo do mês',
          style: pw.TextStyle(
              fontSize: 22, fontWeight: pw.FontWeight.bold, color: _tinta)),
      pw.SizedBox(height: 3),
      pw.Text('${Fmt.monthYear(r.mes)} · $nome',
          style: pw.TextStyle(fontSize: 11, color: _suave)),
      pw.SizedBox(height: 14),
      if (!revisado)
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: _avisoFundo,
            border: pw.Border.all(color: _avisoBorda, width: 0.8),
            borderRadius: pw.BorderRadius.circular(5),
          ),
          child: pw.Text(
            'Este documento não foi revisado por um profissional. '
            'É uma organização dos dados que você mesmo registrou.',
            style: pw.TextStyle(fontSize: 9.5, color: _tinta),
          ),
        ),
      pw.SizedBox(height: 18),
    ];
  }

  static List<pw.Widget> _resumo(ReportResumo s) => [
        _blocoCurto('O mês em uma linha', [
          pw.Row(children: [
            _celula('Entrou', Fmt.money(s.entrou), _verde),
            _celula('Saiu', Fmt.money(s.saiu), _vermelho),
            _celula('Margem', Fmt.money(s.margem),
                s.margem < 0 ? _vermelho : _verde),
            _celula('Saldo', Fmt.money(s.saldo), _tinta),
          ])
        ]),
        pw.SizedBox(height: 18),
      ];

  static List<pw.Widget> _categorias(List<ReportCategoria> cs) {
    final maior = cs.fold<double>(0, (m, c) => c.total > m ? c.total : m);
    return [
      ..._titulo('Para onde foi o dinheiro'),
      ...cs.map((c) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 7),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(c.categoria,
                            style: pw.TextStyle(fontSize: 10, color: _tinta)),
                        pw.Text(Fmt.money(c.total),
                            style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                                color: _tinta)),
                      ]),
                  pw.SizedBox(height: 3),
                  pw.Stack(children: [
                    pw.Container(
                        height: 4, width: double.infinity, color: _linha),
                    pw.Container(
                      height: 4,
                      width: maior <= 0
                          ? 0
                          : (515 * (c.total / maior)).clamp(0, 515).toDouble(),
                      color: _tinta,
                    ),
                  ]),
                ]),
          )),
      pw.SizedBox(height: 18),
    ];
  }

  static List<pw.Widget> _dividas(List<ReportDivida> ds) => [
        _blocoCurto('Dívidas', [
          _tabela(
            ['Dívida', 'Parcelas', 'Parcela', 'Falta'],
            ds
                .map((d) => [
                      d.nome,
                      '${d.pagas}/${d.total}',
                      Fmt.money(d.parcela),
                      Fmt.money(d.falta),
                    ])
                .toList(),
          )
        ]),
        pw.SizedBox(height: 18),
      ];

  static List<pw.Widget> _comparativo(
      ReportResumo hoje, ReportMesAnterior antes) {
    String delta(double a, double b) {
      final d = a - b;
      final sinal = d > 0 ? '+' : '';
      return '$sinal${Fmt.money(d)}';
    }

    return [
      _blocoCurto('Comparado a ${Fmt.monthYear(antes.mes)}', [
        _tabela(
          ['', Fmt.monthYear(antes.mes), 'Este mês', 'Diferença'],
          [
            [
              'Entrou',
              Fmt.money(antes.entrou),
              Fmt.money(hoje.entrou),
              delta(hoje.entrou, antes.entrou)
            ],
            [
              'Saiu',
              Fmt.money(antes.saiu),
              Fmt.money(hoje.saiu),
              delta(hoje.saiu, antes.saiu)
            ],
            [
              'Margem',
              Fmt.money(antes.margem),
              Fmt.money(hoje.margem),
              delta(hoje.margem, antes.margem)
            ],
          ],
        ),
      ]),
      pw.SizedBox(height: 18),
    ];
  }

  static List<pw.Widget> _faturas(List<ReportFatura> fs) => [
        _blocoCurto('Faturas do mês', [
          _tabela(
            ['Cartão', 'Vencimento', 'Situação', 'Total'],
            fs
                .map((f) => [
                      f.cartao,
                      f.vencimento == null ? '—' : Fmt.date(f.vencimento!),
                      f.paga ? 'Paga' : 'Em aberto',
                      Fmt.money(f.total),
                    ])
                .toList(),
          )
        ]),
        pw.SizedBox(height: 18),
      ];

  static List<pw.Widget> _fixas(List<ReportFixa> fs) => [
        _blocoCurto('Todo mês', [
          _tabela(
            ['Descrição', 'Dia', 'Tipo', 'Valor'],
            fs
                .map((f) => [
                      f.descricao,
                      'dia ${f.dia}',
                      f.tipo == 'income' ? 'Entra' : 'Sai',
                      Fmt.money(f.valor),
                    ])
                .toList(),
          )
        ]),
        pw.SizedBox(height: 18),
      ];

  static String _estadoLegivel(String e) => switch (e) {
        'accepted' => 'Aceita',
        'declined' => 'Recusada',
        'done' => 'Concluída',
        _ => 'Esperando resposta',
      };

  static List<pw.Widget> _recomendacoes(List<ReportRecomendacao> rs) => [
        _blocoCurto('Recomendações do profissional', [
          _tabela(
            ['Recomendação', 'Situação', 'Decidida em'],
            rs
                .map((r) => [
                      r.titulo,
                      _estadoLegivel(r.estado),
                      r.decidida == null ? '—' : Fmt.date(r.decidida!),
                    ])
                .toList(),
          )
        ]),
        pw.SizedBox(height: 18),
      ];

  static List<pw.Widget> _assinatura(ReportAprovacao a) => [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(11),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _linha),
            borderRadius: pw.BorderRadius.circular(5),
          ),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                    a.aprovadoEm == null
                        ? 'Aprovado'
                        : 'Aprovado em ${Fmt.date(a.aprovadoEm!)}',
                    style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: _tinta)),
                if (a.nota != null && a.nota!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(a.nota!,
                      style: pw.TextStyle(fontSize: 9.5, color: _suave)),
                ],
              ]),
        ),
        pw.SizedBox(height: 18),
      ];

  /// A lista de movimentações.
  ///
  /// Vai por último de propósito: é o anexo que comprova os números de cima,
  /// não a leitura principal. `MultiPage` quebra a tabela entre linhas, então
  /// nenhuma movimentação sai cortada ao meio na virada de página.
  static List<pw.Widget> _movimentacoes(List<TransactionModel> ts) {
    if (ts.isEmpty) {
      return [
        ..._titulo('Movimentações'),
        pw.Text('Nenhuma movimentação registrada neste mês.',
            style: pw.TextStyle(fontSize: 10, color: _suave)),
      ];
    }

    final ordenadas = [...ts]..sort((a, b) => a.date.compareTo(b.date));
    return [
      ..._titulo('Movimentações (${ordenadas.length})'),
      _tabela(
        ['Data', 'Descrição', 'Categoria', 'Valor'],
        ordenadas
            .map((t) => [
                  Fmt.date(t.date),
                  t.description,
                  t.category,
                  '${t.type == 'income' ? '' : '-'}${Fmt.money(t.amount)}',
                ])
            .toList(),
      ),
    ];
  }

  // --------------------------------------------------------------- pedaços

  static pw.Widget _tituloWidget(String t) => pw.Text(t,
      style: pw.TextStyle(
          fontSize: 13, fontWeight: pw.FontWeight.bold, color: _tinta));

  static List<pw.Widget> _titulo(String t) => [
        _tituloWidget(t),
        pw.SizedBox(height: 8),
      ];

  /// Um bloco de texto corrido escrito pelo profissional (blocos 6 e 8).
  ///
  /// Fica fora do `_blocoCurto` de propósito: um texto longo pode passar de
  /// uma página, e widget que não se divide não pode. O título aqui corre o
  /// risco de ficar órfão; é o preço de não cortar a análise no meio.
  static List<pw.Widget> _textoDoProfissional(String titulo, String corpo) => [
        _tituloWidget(titulo),
        pw.SizedBox(height: 8),
        pw.Text(corpo,
            style: pw.TextStyle(fontSize: 10, color: _tinta, lineSpacing: 2.5)),
        pw.SizedBox(height: 18),
      ];

  /// Mantém o título colado no que ele anuncia.
  ///
  /// `MultiPage` divide todo widget que use `SpanningWidget`, e no pacote
  /// `pdf` isso é quase tudo: `Column`, `Table`, `Wrap`, e também
  /// `SingleChildWidget` — ou seja, `Container`, `Padding`, `SizedBox`. Foi
  /// por isso que as duas tentativas anteriores falharam, e eu as tinha
  /// registrado como "MultiPage quebra dentro de Column e de Container" sem
  /// saber a razão.
  ///
  /// `Stack` é `MultiChildWidget` puro, sem SpanningWidget: ele não sabe se
  /// dividir, então vai inteiro para a página seguinte quando não cabe. É o
  /// que se quer de um título com a sua tabela.
  ///
  /// Só os blocos curtos vêm por aqui, e a razão é dura: um widget que não se
  /// divide também não pode passar de uma página. As movimentações podem ter
  /// centenas de linhas, então seguem soltas e contam com o cabeçalho
  /// repetido da tabela, que já diz de que são as colunas na página seguinte.
  static pw.Widget _blocoCurto(String titulo, List<pw.Widget> conteudo) =>
      pw.Stack(
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _tituloWidget(titulo),
              pw.SizedBox(height: 8),
              ...conteudo,
            ],
          ),
        ],
      );

  static pw.Widget _celula(String rotulo, String valor, PdfColor cor) =>
      pw.Expanded(
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(rotulo, style: pw.TextStyle(fontSize: 9, color: _suave)),
              pw.SizedBox(height: 2),
              pw.Text(valor,
                  style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: cor)),
            ]),
      );

  static pw.Widget _tabela(
    List<String> cabecalho,
    List<List<String>> linhas,
  ) {
    final cab = cabecalho;

    pw.Widget cel(String s, {bool forte = false, bool fim = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: pw.Text(s,
              textAlign: fim ? pw.TextAlign.right : pw.TextAlign.left,
              style: pw.TextStyle(
                  fontSize: 9.5,
                  color: forte ? _suave : _tinta,
                  fontWeight:
                      forte ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );

    return pw.Table(
      border: pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _linha, width: 0.6),
          bottom: pw.BorderSide(color: _linha, width: 0.6)),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.2),
        1: const pw.FlexColumnWidth(2.6),
        2: const pw.FlexColumnWidth(1.8),
        3: const pw.FlexColumnWidth(1.6),
      },
      children: [
        pw.TableRow(
          // Em uma tabela que atravessa páginas, o cabeçalho precisa vir
          // junto: sem isto, a partir da segunda página o leitor vê quatro
          // colunas de números sem saber qual é qual.
          repeat: true,
          decoration: pw.BoxDecoration(
              border:
                  pw.Border(bottom: pw.BorderSide(color: _linha, width: 0.6))),
          children: [
            for (var i = 0; i < cab.length; i++)
              cel(cab[i], forte: true, fim: i == cab.length - 1),
          ],
        ),
        for (final l in linhas)
          pw.TableRow(children: [
            for (var i = 0; i < l.length; i++)
              cel(l[i], fim: i == l.length - 1),
          ]),
      ],
    );
  }
}
