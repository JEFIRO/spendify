// O modelo de planilha que a pessoa guardou: um formato com nome.
//
// Não tem nada do que havia na planilha: nem valor, nem descrição, nem nome de
// arquivo. O arquivo de modelo (.json) também não leva a conta nem o uso.

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';
import 'package:uuid/uuid.dart';

/// Some 1 quando o que está guardado deixar de ser lido pelo app antigo.
const versaoDoModelo = 1;

/// A impressão digital de um tipo de arquivo: cabeçalho, separador e número de
/// colunas. Sem cabeçalho, sobram os dois últimos.
String assinaturaDaPlanilha(List<String>? cabecalho, String separador,
        int colunas) =>
    sha256
        .convert(utf8.encode([
          separador,
          colunas,
          if (cabecalho != null)
            for (final t in cabecalho) normalizar(t),
        ].join('\n')))
        .toString();

/// A de uma cópia de modelo pronto que ainda não viu um arquivo: casa com o que o
/// pronto casaria. Na primeira importação ela passa a ser a do arquivo.
String assinaturaDoPronto(String id) =>
    sha256.convert(utf8.encode('pronto:$id')).toString();

class ModeloCsv {
  final String id;
  final String nome;
  final String assinatura;
  final FormatoCsv formato;
  final String? contaId;
  final String? cartaoId;

  /// O escolhido quando mais de um casa e o dinheiro é desta conta.
  final bool padraoDaConta;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? usadoEm;
  final int usos;

  /// Apagado fica guardado até sincronizar: some em todos os aparelhos.
  final DateTime? excluidoEm;

  const ModeloCsv({
    required this.id,
    required this.nome,
    required this.assinatura,
    required this.formato,
    required this.criadoEm,
    required this.atualizadoEm,
    this.contaId,
    this.cartaoId,
    this.padraoDaConta = false,
    this.usadoEm,
    this.usos = 0,
    this.excluidoEm,
  });

  factory ModeloCsv.novo({
    required String nome,
    required String assinatura,
    required FormatoCsv formato,
    String? contaId,
    String? cartaoId,
  }) {
    final agora = DateTime.now().toUtc();
    return ModeloCsv(
      id: const Uuid().v4(),
      nome: nome.trim(),
      assinatura: assinatura,
      formato: formato,
      contaId: contaId,
      cartaoId: cartaoId,
      criadoEm: agora,
      atualizadoEm: agora,
    );
  }

  bool get ativo => excluidoEm == null;

  /// Toda cópia é uma mudança: a mais nova vence na sincronização.
  ModeloCsv copyWith({
    String? nome,
    String? assinatura,
    FormatoCsv? formato,
    ({String? conta, String? cartao})? destino,
    bool? padraoDaConta,
    DateTime? usadoEm,
    int? usos,
    DateTime? Function()? excluidoEm,
  }) =>
      ModeloCsv(
        id: id,
        nome: nome?.trim() ?? this.nome,
        assinatura: assinatura ?? this.assinatura,
        formato: formato ?? this.formato,
        contaId: destino == null ? contaId : destino.conta,
        cartaoId: destino == null ? cartaoId : destino.cartao,
        padraoDaConta: padraoDaConta ?? this.padraoDaConta,
        criadoEm: criadoEm,
        atualizadoEm: DateTime.now().toUtc(),
        usadoEm: usadoEm ?? this.usadoEm,
        usos: usos ?? this.usos,
        excluidoEm: excluidoEm == null ? this.excluidoEm : excluidoEm(),
      );

  /// Uma linha da tabela `csv_models`, sem o dono.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': nome,
        'signature': assinatura,
        'config': formato.toJson(),
        'schema_version': versaoDoModelo,
        'account_id': contaId,
        'card_id': cartaoId,
        'account_default': padraoDaConta,
        'use_count': usos,
        'last_used_at': usadoEm?.toUtc().toIso8601String(),
        'created_at': criadoEm.toUtc().toIso8601String(),
        'updated_at': atualizadoEm.toUtc().toIso8601String(),
        'deleted_at': excluidoEm?.toUtc().toIso8601String(),
      };

  /// Nulo quando veio de uma versão mais nova do app, ou quebrado: um modelo que
  /// não se entende não pode derrubar os outros.
  static ModeloCsv? doBanco(Map<String, dynamic> j) {
    try {
      if ((j['schema_version'] as int) > versaoDoModelo) return null;
      DateTime? quando(String k) =>
          j[k] == null ? null : DateTime.parse(j[k] as String).toUtc();
      return ModeloCsv(
        id: j['id'] as String,
        nome: j['name'] as String,
        assinatura: j['signature'] as String,
        formato: FormatoCsv.fromJson(
            (j['config'] as Map).cast<String, dynamic>()),
        contaId: j['account_id'] as String?,
        cartaoId: j['card_id'] as String?,
        padraoDaConta: j['account_default'] as bool? ?? false,
        usos: j['use_count'] as int? ?? 0,
        usadoEm: quando('last_used_at'),
        criadoEm: quando('created_at')!,
        atualizadoEm: quando('updated_at')!,
        excluidoEm: quando('deleted_at'),
      );
    } catch (_) {
      return null;
    }
  }

  static const _tipoDoArquivo = 'modelo_csv';

  String paraArquivo() => const JsonEncoder.withIndent('  ').convert({
        'tipo': _tipoDoArquivo,
        'versao': versaoDoModelo,
        'nome': nome,
        'assinatura': assinatura,
        'formato': formato.toJson(),
      });

  /// Lança [ModeloInvalido] com a frase que a pessoa lê.
  factory ModeloCsv.doArquivo(String texto) {
    final Object? j;
    try {
      j = jsonDecode(
          texto.startsWith('\uFEFF') ? texto.substring(1) : texto);
    } on FormatException {
      throw const ModeloInvalido('Este arquivo não é um modelo de planilha.');
    }
    if (j is! Map<String, dynamic> || j['tipo'] != _tipoDoArquivo) {
      throw const ModeloInvalido('Este arquivo não é um modelo de planilha.');
    }
    final versao = j['versao'];
    if (versao is int && versao > versaoDoModelo) {
      throw const ModeloInvalido(
          'Este modelo é de uma versão mais nova do app. Atualize e tente de '
          'novo.');
    }
    final nome = j['nome'], assinatura = j['assinatura'];
    final formato = j['formato'];
    if (versao is! int ||
        nome is! String ||
        nome.trim().isEmpty ||
        nome.length > tamanhoDoNome ||
        assinatura is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(assinatura) ||
        formato is! Map<String, dynamic>) {
      throw const ModeloInvalido('Este modelo está incompleto.');
    }
    try {
      final f = FormatoCsv.fromJson(formato);
      if (!f.completo) {
        throw const ModeloInvalido(
            'Este modelo não diz qual coluna é a data e qual é o valor.');
      }
      return ModeloCsv.novo(nome: nome, assinatura: assinatura, formato: f);
    } on FormatException {
      throw const ModeloInvalido('Este modelo está incompleto.');
    }
  }
}

const tamanhoDoNome = 60;

class ModeloInvalido implements Exception {
  final String mensagem;
  const ModeloInvalido(this.mensagem);
  @override
  String toString() => mensagem;
}

/// Por que este modelo não pode ser salvo, ou nulo.
String? problemaDoModelo(ModeloCsv m, Iterable<ModeloCsv> outros) {
  if (m.nome.trim().isEmpty) return 'Dê um nome ao modelo.';
  if (m.nome.length > tamanhoDoNome) return 'Use um nome mais curto.';
  final nome = m.nome.trim().toLowerCase();
  if (outros.any((o) =>
      o.ativo && o.id != m.id && o.nome.trim().toLowerCase() == nome)) {
    return 'Você já tem um modelo com este nome.';
  }
  if (!m.formato.completo) {
    return 'Diga qual coluna é a data e qual é o valor.';
  }
  return null;
}

/// "Nubank" → "Nubank 2" quando já existe.
String nomeLivre(String nome, Iterable<ModeloCsv> outros) {
  final usados = {
    for (final m in outros)
      if (m.ativo) m.nome.trim().toLowerCase(),
  };
  var livre = nome;
  for (var i = 2; usados.contains(livre.toLowerCase()); i++) {
    livre = '$nome $i';
  }
  return livre;
}

/// Junta o que está no aparelho com o que está no servidor: de cada modelo fica
/// a versão mexida por último, inclusive a exclusão.
List<ModeloCsv> juntarModelos(
    Iterable<ModeloCsv> daqui, Iterable<ModeloCsv> deLa) {
  final todos = <String, ModeloCsv>{for (final m in daqui) m.id: m};
  for (final m in deLa) {
    final meu = todos[m.id];
    if (meu == null || m.atualizadoEm.isAfter(meu.atualizadoEm)) {
      todos[m.id] = m;
    }
  }
  return todos.values.toList();
}
