import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'evento.dart';

typedef EnviarRelato = Future<void> Function(Map<String, Object?> relato);

/// Tira do texto livre o que o cliente costuma escrever sem perceber.
///
/// Só aqui existe texto livre na auditoria, e por isso o cliente vê o
/// resultado na tela antes de enviar.
String mascarar(String texto) => texto
    .replaceAll(RegExp(r'\S+@\S+'), '[e-mail]')
    .replaceAll(RegExp(r'\beyJ[\w-]+(\.[\w-]+)*'), '[código]')
    .replaceAll(RegExp(r'R\$\s*-?[\d.,]*\d'), r'[valor]')
    .replaceAll(RegExp(r'-?\d{1,3}(\.\d{3})*,\d{2}\b'), '[valor]')
    // CPF, telefone, cartão, conta: seis dígitos ou mais, com ou sem separador.
    .replaceAll(RegExp(r'\+?\(?\d(?:[ .()/-]{0,2}\d){5,}'), '[número]');

/// Os relatos de "Reportar problema" que ainda não chegaram ao servidor.
class CaixaDeRelatos {
  CaixaDeRelatos(this.pasta, this.enviar);

  final Directory pasta;
  final EnviarRelato enviar;
  Future<int> _enviando = Future.value(0);
  DateTime? _naoAntesDe;

  /// Monta exatamente o que vai sair do aparelho: é este mapa que a revisão
  /// mostra e é ele que é enviado.
  static Map<String, Object?> montar({
    required String categoria,
    required String descricao,
    required Map<String, Object?> contexto,
    required List<Map<String, Object?>> trilha,
    Uint8List? imagem,
  }) =>
      {
        'id': novoId(),
        'em': DateTime.now().toUtc().toIso8601String(),
        'categoria': categoria,
        'descricao': mascarar(descricao.trim()),
        ...contexto,
        'trilha': trilha,
        if (imagem != null) 'imagem': base64Encode(imagem),
      };

  Future<void> guardar(Map<String, Object?> relato) async {
    await pasta.create(recursive: true);
    await File('${pasta.path}/${relato['id']}.json')
        .writeAsString(jsonEncode(relato), flush: true);
  }

  /// Quantos ainda esperam depois da tentativa.
  ///
  /// Uma falha espera 15 minutos: um relato pode levar uma imagem, e insistir
  /// a cada minuto gastaria o plano de dados do cliente.
  Future<int> enviarPendentes({bool jaTemRede = false}) {
    if (!jaTemRede && (_naoAntesDe?.isAfter(DateTime.now()) ?? false)) {
      return _enviando;
    }
    return _enviando =
        _enviando.then((_) => _enviarTodos()).catchError((Object _) => 1);
  }

  Future<int> _enviarTodos() async {
    if (!await pasta.exists()) return 0;
    var restam = 0;
    for (final f in await pasta.list().toList()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        await enviar((jsonDecode(await f.readAsString()) as Map).cast())
            .timeout(const Duration(seconds: 30));
        await f.delete();
      } catch (_) {
        restam++;
      }
    }
    _naoAntesDe = restam == 0
        ? null
        : DateTime.now().add(const Duration(minutes: 15));
    return restam;
  }

  Future<void> esvaziar() async {
    if (await pasta.exists()) await pasta.delete(recursive: true);
  }
}
