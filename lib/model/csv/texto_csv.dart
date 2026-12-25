// Do arquivo às células: letras, separador e linhas.
//
// Extrato de banco vem com aspas que não fecham, linhas pela metade e texto solto
// em volta da tabela. Nada aqui lança por causa do conteúdo.

import 'dart:convert';
import 'dart:typed_data';

import 'package:spendify/model/csv/formato_csv.dart';

const _acentos = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', //
  'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o',
  'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'ç': 'c', 'ñ': 'n',
};
final _acentuada = RegExp('[${_acentos.keys.join()}]');
final _naoAlfanumerico = RegExp(r'[^a-z0-9]+');

/// Só letras sem acento e números, em caixa baixa e com um espaço entre as
/// palavras: "Transferência  enviada - PIX" e "TRANSFERENCIA ENVIADA PIX" são a
/// mesma coisa.
String normalizar(String s) => s
    .toLowerCase()
    .replaceAllMapped(_acentuada, (m) => _acentos[m[0]]!)
    .replaceAll(_naoAlfanumerico, ' ')
    .trim();

/// O que não é uma planilha de texto: Excel (zip ou o antigo) e PDF.
bool pareceBinario(Uint8List b) =>
    b.length > 3 &&
    ((b[0] == 0x50 && b[1] == 0x4B) ||
        (b[0] == 0xD0 && b[1] == 0xCF) ||
        (b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46));

/// O texto e a codificação que funcionou. Banco brasileiro ainda exporta em
/// Windows-1252: lido como UTF-8, "Alimentação" chega quebrado.
(String, CodificacaoCsv) decodificar(Uint8List bytes, [CodificacaoCsv? como]) {
  if (bytes.length > 1 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    // O "Texto Unicode" do Excel.
    return (
      String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          bytes[i] | bytes[i + 1] << 8,
      ]),
      CodificacaoCsv.utf8
    );
  }
  if (como != CodificacaoCsv.latin1) {
    try {
      final s = utf8.decode(bytes, allowMalformed: como != null);
      return (s.startsWith('\uFEFF') ? s.substring(1) : s, CodificacaoCsv.utf8);
    } on FormatException {
      // Segue para a antiga.
    }
  }
  return (
    String.fromCharCodes([
      for (final b in bytes) b >= 0x80 && b < 0xA0 ? _cp1252[b - 0x80] : b,
    ]),
    CodificacaoCsv.latin1
  );
}

/// Onde o Windows-1252 difere do Latin-1: aspas curvas, travessão, euro.
const _cp1252 = [
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];

/// Uma linha com alguma coisa escrita, e onde ela está no arquivo.
class LinhaBruta {
  final int numero;
  final List<String> celulas;
  const LinhaBruta(this.numero, this.celulas);
}

/// Separa em células. As linhas vazias saem. [maximo] é para olhar só o começo.
List<LinhaBruta> separar(String texto, String separador, {int? maximo}) {
  final linhas = <LinhaBruta>[];
  final sep = separador.codeUnitAt(0);
  final fim = texto.length;
  var i = 0, numero = 1;

  while (i < fim && (maximo == null || linhas.length < maximo)) {
    final celulas = <String>[];
    final daqui = numero;
    while (true) {
      while (i < fim && texto.codeUnitAt(i) == 0x20) {
        i++;
      }
      final citada = i < fim && texto.codeUnitAt(i) == 0x22
          ? _citada(texto, i, sep)
          : null;
      if (citada != null) {
        final (valor, ate, quebras) = citada;
        celulas.add(valor.trim());
        numero += quebras;
        i = ate;
      } else {
        final de = i;
        while (i < fim && !_acaba(texto.codeUnitAt(i), sep)) {
          i++;
        }
        celulas.add(texto.substring(de, i).replaceAll('"', '').trim());
      }
      if (i < fim && texto.codeUnitAt(i) == sep) {
        i++;
        continue;
      }
      break;
    }
    if (i < fim && texto.codeUnitAt(i) == 0x0D) i++;
    if (i < fim && texto.codeUnitAt(i) == 0x0A) i++;
    numero++;
    if (celulas.any((c) => c.isNotEmpty)) {
      linhas.add(LinhaBruta(daqui, celulas));
    }
  }
  return linhas;
}

bool _acaba(int c, int sep) => c == sep || c == 0x0A || c == 0x0D;

/// A célula entre aspas que começa em [de]: o valor, onde ela acaba e quantas
/// quebras de linha tem. Nula quando as aspas não fecham direito: ela engoliria o
/// resto do arquivo.
(String, int, int)? _citada(String t, int de, int sep) {
  final valor = StringBuffer();
  var quebras = 0;
  for (var i = de + 1; i < t.length; i++) {
    final c = t.codeUnitAt(i);
    if (c == 0x22) {
      if (i + 1 < t.length && t.codeUnitAt(i + 1) == 0x22) {
        valor.write('"');
        i++;
        continue;
      }
      var j = i + 1;
      while (j < t.length && t.codeUnitAt(j) == 0x20) {
        j++;
      }
      if (j >= t.length || _acaba(t.codeUnitAt(j), sep)) {
        return (valor.toString(), j, quebras);
      }
      return null;
    }
    if (c == 0x0A && ++quebras > 3) return null;
    valor.writeCharCode(c == 0x0A || c == 0x0D ? 0x20 : c);
  }
  return null;
}
