import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'consentimento.dart';
import 'fila.dart';

/// O servidor, visto da auditoria. Interface para o teste trocar.
abstract interface class ServidorDaAuditoria implements RegistroDoAceite {
  Future<void> enviarEventos(
      Map<String, Object?> contexto, List<Map<String, Object?>> eventos);
}

/// Esvazia a fila em lotes, com espera crescente quando não dá.
class Remetente {
  Remetente({
    required this.fila,
    required this.consentimento,
    required this.servidor,
    this.aoRecuperar,
    this.aoPerderAceite,
    Random? sorte,
  }) : _sorte = sorte ?? Random();

  final FilaEmDisco fila;
  final Consentimento consentimento;
  final ServidorDaAuditoria servidor;

  /// Avisa quantas tentativas falharam antes desta dar certo.
  final void Function(int falhas, int lotes)? aoRecuperar;

  /// O servidor não tem mais o aceite: o cliente revogou em outro aparelho.
  final Future<void> Function()? aoPerderAceite;
  final Random _sorte;

  Future<void>? _enviando;
  bool parado = false;
  int falhas = 0;
  DateTime? _naoAntesDe;

  /// 5 s, 10 s, 20 s... até 15 min, com até 20% de folga para os aparelhos não
  /// voltarem todos juntos.
  static Duration espera(int falhas, [double folga = 0]) {
    final s = min(5 * pow(2, min(falhas - 1, 10)), 15 * 60) * (1 + folga * .2);
    return Duration(milliseconds: (s * 1000).round());
  }

  /// Só volta depois que o que está no ar terminar.
  Future<void> terminar() async => await _enviando;

  Future<void> enviar({bool jaTemRede = false}) async {
    // O que está no ar pode ter saído antes do que este pedido quer mandar.
    while (_enviando != null) {
      await _enviando;
    }
    if (parado) return;
    if (jaTemRede && falhas > 0) _naoAntesDe = null;
    if (_naoAntesDe != null && DateTime.now().isBefore(_naoAntesDe!)) return;
    await (_enviando = _esvaziarFila().whenComplete(() => _enviando = null));
  }

  Future<void> _esvaziarFila() async {
    try {
      // O aceite (ou a revogação) chega antes de qualquer evento.
      await consentimento.sincronizar();
      if (consentimento.estado != Participacao.aceita) return;
      await fila.fechar();
      var lotes = 0;
      for (final arquivo in await fila.prontos()) {
        if (parado || consentimento.estado != Participacao.aceita) return;
        final lote = await fila.ler(arquivo);
        if (lote == null || lote.eventos.isEmpty) {
          await fila.apagar(arquivo);
          continue;
        }
        try {
          await servidor
              .enviarEventos(lote.contexto, lote.eventos)
              .timeout(const Duration(seconds: 20));
        } on PostgrestException catch (e) {
          if (e.code == '42501' && await servidor.versaoAceita() == null) {
            await aoPerderAceite?.call();
            return;
          }
          if (!_conteudoRecusado(e.code)) rethrow;
          await fila.isolar(arquivo);
          continue;
        }
        await fila.apagar(arquivo);
        lotes++;
      }
      if (falhas > 0) aoRecuperar?.call(falhas, lotes);
      falhas = 0;
      _naoAntesDe = null;
    } catch (e) {
      falhas++;
      // A função ainda não existe no banco: insistir a cada minuto não ajuda.
      final semFuncao = e is PostgrestException &&
          (e.code == 'PGRST202' || e.code == '404' || e.code == '42883');
      _naoAntesDe = DateTime.now().add(semFuncao
          ? const Duration(hours: 1)
          : espera(falhas, _sorte.nextDouble()));
    }
  }

  // 22xxx: dado malformado. 23xxx: regra da tabela. Mandar de novo daria o
  // mesmo erro para sempre e travaria os lotes seguintes.
  static bool _conteudoRecusado(String? codigo) =>
      codigo != null && RegExp(r'^2[23]\w{3}$').hasMatch(codigo);
}

/// O Supabase de verdade.
class ServidorSupabase implements ServidorDaAuditoria {
  const ServidorSupabase(this._banco);

  final SupabaseClient _banco;

  String get _uid => _banco.auth.currentUser?.id ?? '';

  @override
  Future<void> enviarEventos(Map<String, Object?> contexto,
          List<Map<String, Object?>> eventos) =>
      _banco.rpc('registrar_eventos',
          params: {'p_contexto': contexto, 'p_eventos': eventos});

  @override
  Future<String?> versaoAceita() async {
    final linha = await _banco
        .from('consents')
        .select('versao')
        .eq('user_id', _uid)
        .eq('tipo', tipoDoConsentimento)
        .isFilter('revogado_em', null)
        .order('aceito_em', ascending: false)
        .limit(1)
        .maybeSingle();
    return linha?['versao'] as String?;
  }

  @override
  Future<void> aceitar(String versao, DateTime em) =>
      _banco.rpc('responder_termo_do_piloto', params: {
        'p_aceita': true,
        'p_versao': versao,
        'p_em': em.toIso8601String(),
      });

  @override
  Future<void> revogar(DateTime em) =>
      _banco.rpc('responder_termo_do_piloto', params: {
        'p_aceita': false,
        'p_versao': versaoDoTermo,
        'p_em': em.toIso8601String(),
      });
}
