import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Versão do termo de participação no piloto. Mudou o texto, muda aqui: quem
/// aceitou o anterior volta a ser perguntado.
const versaoDoTermo = '2026-12-1';

/// O tipo gravado em `consents`.
const tipoDoConsentimento = 'piloto_diagnostico';

enum Participacao {
  /// Ainda não respondeu: só o log local, nada sai do aparelho.
  semResposta,

  /// Coleta e envia.
  aceita,

  /// Recusou ou revogou: não coleta.
  recusada,
}

/// O que o servidor guarda sobre o aceite. Interface para o teste trocar.
abstract interface class RegistroDoAceite {
  /// A versão aceita e ainda não revogada, se houver.
  Future<String?> versaoAceita();
  Future<void> aceitar(String versao, DateTime em);
  Future<void> revogar(DateTime em);
}

/// A resposta de uma conta ao termo, guardada no aparelho e no servidor.
///
/// A do aparelho manda: revogar sem rede para a coleta na hora, e o servidor
/// fica sabendo depois.
class Consentimento {
  Consentimento(this._chave, this._servidor);

  final String _chave;
  final RegistroDoAceite _servidor;

  Participacao estado = Participacao.semResposta;
  DateTime? em;

  /// Se o servidor já sabe desta resposta. Sem isso nada é enviado.
  bool noServidor = false;

  String get _onde => 'piloto_$_chave';

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_onde);
    if (texto == null) return;
    final j = jsonDecode(texto) as Map<String, dynamic>;
    final recusou = j['estado'] == Participacao.recusada.name;
    em = DateTime.tryParse(j['em'] as String? ?? '');
    noServidor = j['no_servidor'] == true;
    if (recusou) {
      estado = Participacao.recusada;
    } else if (j['versao'] == versaoDoTermo) {
      estado = Participacao.aceita;
    }
  }

  /// Num aparelho novo, o aceite desta versão pode já estar no servidor.
  Future<void> procurarNoServidor() async {
    if (estado != Participacao.semResposta) return;
    try {
      final versao = await _servidor
          .versaoAceita()
          .timeout(const Duration(seconds: 4));
      if (versao != versaoDoTermo || estado != Participacao.semResposta) return;
      estado = Participacao.aceita;
      em = DateTime.now().toUtc();
      noServidor = true;
      await _guardar();
    } catch (_) {
      // Sem rede: pergunta ao cliente, como na primeira vez.
    }
  }

  Future<void> responder(Participacao resposta) async {
    final haviaAceite = estado == Participacao.aceita;
    estado = resposta;
    em = DateTime.now().toUtc();
    // "Agora não" sem aceite anterior não tem o que contar ao servidor.
    noServidor = resposta == Participacao.recusada && !haviaAceite;
    await _guardar();
  }

  Future<void> _guardar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _onde,
      jsonEncode({
        'estado': estado.name,
        'versao': versaoDoTermo,
        'em': em?.toIso8601String(),
        'no_servidor': noServidor,
      }),
    );
  }

  /// Leva a resposta ao servidor, se ele ainda não a tem. Lança se não deu.
  Future<void> sincronizar() async {
    if (noServidor || em == null) return;
    final resposta = estado;
    if (resposta == Participacao.aceita) {
      await _servidor.aceitar(versaoDoTermo, em!);
    } else {
      await _servidor.revogar(em!);
    }
    // Mudou de ideia enquanto a rede respondia: a próxima rodada conta.
    if (estado != resposta) return;
    await jaNoServidor();
  }

  Future<void> jaNoServidor() async {
    noServidor = true;
    await _guardar();
  }

  Future<void> esquecer() async {
    estado = Participacao.semResposta;
    em = null;
    noServidor = false;
    await (await SharedPreferences.getInstance()).remove(_onde);
  }
}
