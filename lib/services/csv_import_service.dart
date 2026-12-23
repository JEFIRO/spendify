import 'package:csv/csv.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:spendify/services/sms_parser_service.dart';

/// Uma linha lida da planilha, já interpretada.
class CsvLinha {
  final DateTime? data;
  final double? valor;
  final String descricao;
  final String bruto;

  /// Por que esta linha não serve, em português, para mostrar ao cliente.
  final String? problema;

  const CsvLinha({
    this.data,
    this.valor,
    this.descricao = '',
    this.bruto = '',
    this.problema,
  });

  bool get valida => problema == null && data != null && valor != null;

  /// Identidade da linha, para não importar a mesma coisa duas vezes.
  ///
  /// Não usa o número da linha nem o nome do arquivo: a mesma planilha
  /// reexportada com uma coluna a mais, ou com as linhas em outra ordem,
  /// continua sendo a mesma movimentação.
  String get hash {
    final d = data == null
        ? ''
        : '${data!.year}${data!.month.toString().padLeft(2, '0')}'
            '${data!.day.toString().padLeft(2, '0')}';
    final chave = '$d|${valor?.toStringAsFixed(2)}|'
        '${descricao.toLowerCase().trim()}';
    return sha256.convert(utf8.encode(chave)).toString();
  }
}

/// Como as colunas da planilha viram os campos da movimentação.
class CsvMapa {
  final int? data;
  final int? valor;
  final int? descricao;

  const CsvMapa({this.data, this.valor, this.descricao});

  bool get completo => data != null && valor != null && descricao != null;

  CsvMapa copyWith({int? data, int? valor, int? descricao}) => CsvMapa(
        data: data ?? this.data,
        valor: valor ?? this.valor,
        descricao: descricao ?? this.descricao,
      );
}

/// Leitura de extratos em planilha.
///
/// Tudo aqui é função pura. Banco brasileiro exporta de um jeito cada um, e
/// o que quebra não é a importação — é a interpretação: data virada,
/// vírgula lida como ponto, valor negativo entendido como receita. Separado
/// da tela e do banco, dá para testar cada formato antes de o cliente ver.
class CsvImportService {
  static const dataNaoEntendida = 'Data não entendida';
  static const valorNaoEntendido = 'Valor não entendido';

  /// O separador mais provável.
  ///
  /// Extrato brasileiro costuma vir com ponto e vírgula, porque a vírgula
  /// já é o separador decimal. Decide pela primeira linha, que é o
  /// cabeçalho e não tem valores para confundir a contagem.
  static String detectarSeparador(String conteudo) {
    final primeira = conteudo.split(RegExp(r'\r?\n')).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '',
        );
    final pontoVirgula = ';'.allMatches(primeira).length;
    final virgula = ','.allMatches(primeira).length;
    final tab = '\t'.allMatches(primeira).length;

    if (tab > pontoVirgula && tab > virgula) return '\t';
    if (pontoVirgula >= virgula && pontoVirgula > 0) return ';';
    return ',';
  }

  static List<List<String>> ler(String conteudo) {
    final sep = detectarSeparador(conteudo);
    final linhas = CsvDecoder(
      fieldDelimiter: sep,
      // Números ficam como texto: o parse de valor é nosso, porque o
      // formato brasileiro confunde quem lê ponto como decimal.
      dynamicTyping: false,
    ).convert(conteudo.replaceAll('\r\n', '\n'));
    return linhas
        .map((l) => l.map((c) => (c ?? '').toString().trim()).toList())
        .where((l) => l.any((c) => c.isNotEmpty))
        .toList();
  }

  /// Valor no formato brasileiro, e também no americano.
  ///
  /// "1.234,56" e "1234.56" significam a mesma coisa; quem decide é a
  /// posição do último separador. Parênteses e sinal viram valor negativo,
  /// porque extrato usa os dois para dizer saída.
  static double? parseValor(String bruto) {
    var s = bruto.trim();
    if (s.isEmpty) return null;

    var negativo = false;
    if (s.startsWith('(') && s.endsWith(')')) {
      negativo = true;
      s = s.substring(1, s.length - 1);
    }
    s = s.replaceAll(RegExp(r'[R$\s\u00a0]'), '');
    if (s.startsWith('-')) {
      negativo = true;
      s = s.substring(1);
    } else if (s.startsWith('+')) {
      s = s.substring(1);
    }
    if (s.isEmpty) return null;

    final ultimaVirgula = s.lastIndexOf(',');
    final ultimoPonto = s.lastIndexOf('.');
    final ultimo = ultimaVirgula > ultimoPonto ? ultimaVirgula : ultimoPonto;

    if (ultimo < 0) {
      // Nem ponto nem vírgula: inteiro.
    } else {
      // Quantos dígitos vêm depois do último separador decide o que ele é.
      //
      // "1.500" é ambíguo: mil e quinhentos no extrato brasileiro, um e meio
      // na notação americana. Três dígitos depois do separador são um grupo
      // de milhar — centavo tem dois. Ler "1.500" como 1,50 transformaria
      // mil e quinhentos reais em um e cinquenta, que é o tipo de erro que
      // só aparece quando o cliente confere o saldo.
      final depois = s.length - ultimo - 1;
      final milhar = depois == 3;

      if (milhar) {
        s = s.replaceAll('.', '').replaceAll(',', '');
      } else if (ultimaVirgula > ultimoPonto) {
        // Vírgula é o decimal: 1.234,56
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // Ponto é o decimal: 1,234.56
        s = s.replaceAll(',', '');
      }
    }

    final v = double.tryParse(s);
    if (v == null) return null;
    return negativo ? -v : v;
  }

  /// Data em dia/mês/ano, ano-mês-dia, com barra, traço ou ponto.
  ///
  /// Na dúvida entre dia e mês, **assume dia primeiro**: é o que o banco
  /// brasileiro exporta. Trocar isso silenciosamente jogaria a movimentação
  /// para outro mês, e o cliente só descobriria no fechamento.
  static DateTime? parseData(String bruto) {
    final s = bruto.trim();
    if (s.isEmpty) return null;

    final partes = s.split(RegExp(r'[/\-.]'));
    if (partes.length != 3) return null;

    final a = int.tryParse(partes[0]);
    final b = int.tryParse(partes[1]);
    final c = int.tryParse(partes[2]);
    if (a == null || b == null || c == null) return null;

    int dia, mes, ano;
    if (partes[0].length == 4) {
      // 2026-10-05
      ano = a;
      mes = b;
      dia = c;
    } else {
      dia = a;
      mes = b;
      ano = c < 100 ? 2000 + c : c;
    }

    if (mes < 1 || mes > 12) return null;
    if (dia < 1 || dia > 31) return null;

    final d = DateTime(ano, mes, dia);
    // Rejeita 31 de fevereiro em vez de deixar virar 3 de março.
    if (d.day != dia || d.month != mes) return null;
    return d;
  }

  /// Palpite de qual coluna é qual, pelo cabeçalho.
  static CsvMapa sugerirColunas(List<String> cabecalho) {
    int? data, valor, descricao;

    for (var i = 0; i < cabecalho.length; i++) {
      final c = cabecalho[i].toLowerCase();
      if (data == null && (c.contains('data') || c.contains('date') ||
          c.contains('dia'))) {
        data = i;
      } else if (valor == null &&
          (c.contains('valor') ||
              c.contains('amount') ||
              c.contains('quantia') ||
              c.contains('montante'))) {
        valor = i;
      } else if (descricao == null &&
          (c.contains('descri') ||
              c.contains('histórico') ||
              c.contains('historico') ||
              c.contains('lançamento') ||
              c.contains('lancamento') ||
              c.contains('description') ||
              c.contains('memo') ||
              c.contains('estabelecimento'))) {
        descricao = i;
      }
    }

    return CsvMapa(data: data, valor: valor, descricao: descricao);
  }

  /// Interpreta as linhas conforme o mapa. A primeira linha é o cabeçalho.
  static List<CsvLinha> interpretar(
    List<List<String>> linhas,
    CsvMapa mapa, {
    bool temCabecalho = true,
  }) {
    if (!mapa.completo) return const [];

    final corpo = temCabecalho && linhas.isNotEmpty ? linhas.sublist(1) : linhas;

    return corpo.map((l) {
      String campo(int? i) =>
          (i == null || i >= l.length) ? '' : l[i];

      final bruto = l.join(' | ');
      final data = parseData(campo(mapa.data));
      final valor = parseValor(campo(mapa.valor));
      final descricao = campo(mapa.descricao);

      if (data == null) {
        return CsvLinha(
            bruto: bruto, descricao: descricao, problema: dataNaoEntendida);
      }
      if (valor == null || valor == 0) {
        return CsvLinha(
            data: data,
            bruto: bruto,
            descricao: descricao,
            problema: valorNaoEntendido);
      }
      if (descricao.isEmpty) {
        return CsvLinha(
            data: data,
            valor: valor,
            bruto: bruto,
            problema: 'Sem descrição');
      }

      if (SmsParserService.compraNaoAconteceu(bruto)) {
        return CsvLinha(
            data: data,
            valor: valor,
            descricao: descricao,
            bruto: bruto,
            problema: 'Compra recusada ou não concluída');
      }

      return CsvLinha(
        data: data,
        valor: valor,
        descricao: descricao,
        bruto: bruto,
      );
    }).toList();
  }
}
