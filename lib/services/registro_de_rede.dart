// O que o app pede ao Supabase, visto do aparelho.
//
// Existe para medir, não para o cliente: `main.dart` só o instala em debug e
// profile, e o build de release sai sem ele. Cada chamada guarda tabela ou RPC,
// filtros, status, duração, bytes já descomprimidos e a tela que estava aberta.
// O console do DevTools mostra uma linha por chamada (canal "rede"), e o
// roteiro de integration_test/ lê a lista inteira.

import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;

import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class ChamadaDeRede {
  final String metodo;

  /// `transactions`, `rpc/settle_transaction`, `auth/token`.
  final String alvo;
  final String filtros;

  /// A rota aberta quando a chamada saiu.
  final String tela;

  /// Microssegundos do relógio monotônico, o mesmo dos quadros do Flutter.
  final int inicio;
  int? fim;
  int status = 0;
  int bytes = 0;

  ChamadaDeRede._(this.metodo, this.alvo, this.filtros, this.tela)
      : inicio = developer.Timeline.now;

  bool get emVoo => fim == null;
  double get ms => ((fim ?? developer.Timeline.now) - inicio) / 1000;

  @override
  String toString() => '$metodo $alvo $status ${ms.round()} ms '
      '${(bytes / 1024).toStringAsFixed(1)} kB [$tela] $filtros';
}

class RegistroDeRede extends http.BaseClient {
  RegistroDeRede([http.Client? cliente]) : _cliente = cliente ?? http.Client() {
    atual = this;
  }

  /// O que o app está usando, quando há um.
  static RegistroDeRede? atual;

  /// As mais antigas saem: uma sessão longa de debug não pode crescer sem fim.
  static const _limite = 2000;

  final http.Client _cliente;
  final Queue<ChamadaDeRede> chamadas = Queue();

  int get emVoo => chamadas.where((c) => c.emVoo).length;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest pedido) async {
    final c = ChamadaDeRede._(
      pedido.method,
      _alvo(pedido.url),
      _filtros(pedido.url),
      Get.currentRoute,
    );
    chamadas.addLast(c);
    if (chamadas.length > _limite) chamadas.removeFirst();

    void terminar() {
      if (!c.emVoo) return;
      c.fim = developer.Timeline.now;
      developer.log('$c', name: 'rede');
    }

    try {
      final r = await _cliente.send(pedido);
      c.status = r.statusCode;
      return http.StreamedResponse(
        r.stream.transform(StreamTransformer.fromHandlers(
          handleData: (parte, saida) {
            c.bytes += parte.length;
            saida.add(parte);
          },
          handleError: (e, pilha, saida) {
            terminar();
            saida.addError(e, pilha);
          },
          handleDone: (saida) {
            terminar();
            saida.close();
          },
        )),
        r.statusCode,
        contentLength: r.contentLength,
        request: r.request,
        headers: r.headers,
        isRedirect: r.isRedirect,
        persistentConnection: r.persistentConnection,
        reasonPhrase: r.reasonPhrase,
      );
    } catch (_) {
      terminar();
      rethrow;
    }
  }

  @override
  void close() => _cliente.close();

  static String _alvo(Uri url) => url.path
      .replaceFirst(RegExp(r'^/rest/v1/'), '')
      .replaceFirst(RegExp(r'^/auth/v1/'), 'auth/');

  /// O id do dono está em toda consulta e só faria barulho.
  static String _filtros(Uri url) => Uri.decodeQueryComponent(url.query)
      .split('&')
      .where((p) => !p.startsWith('user_id=eq.'))
      .join('&');
}
