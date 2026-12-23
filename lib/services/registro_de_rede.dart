// O que o app pede ao Supabase, visto do aparelho.
//
// É a única escuta de rede do app, e serve a dois: à medição de desempenho e à
// auditoria do piloto. Cada chamada tem tabela ou RPC, filtros, status, duração,
// bytes já descomprimidos e a tela que estava aberta.
//
// Em release a lista e os filtros não existem: filtro leva dado do cliente
// (descrição, valor), e só a auditoria escuta, sem ele.
//
// O console do DevTools mostra uma linha por chamada (canal "rede"), e o
// roteiro de integration_test/ lê a lista inteira.

import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:io' show HttpClient;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// O cliente HTTP do app. O padrão fecha a conexão com 15 s sem uso, e abrir
/// outra custa de meio a um segundo no 4G: quem para para ler o mês pagava isso
/// no toque seguinte.
http.Client clienteDeRede() =>
    IOClient(HttpClient()..idleTimeout = const Duration(minutes: 1));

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

  /// O que a auditoria pendurou aqui: a ação que pediu esta chamada.
  final Object? marca;

  /// Lida antes de alguém pedir: nenhuma tela está esperando por ela.
  final bool adiantada;

  ChamadaDeRede._(this.metodo, this.alvo, this.filtros, this.tela, this.marca,
      {required this.adiantada})
      : inicio = developer.Timeline.now;

  bool get emVoo => fim == null;
  double get ms => ((fim ?? developer.Timeline.now) - inicio) / 1000;

  @override
  String toString() => '$metodo $alvo $status ${ms.round()} ms '
      '${(bytes / 1024).toStringAsFixed(1)} kB [$tela] $filtros';
}

class RegistroDeRede extends http.BaseClient {
  RegistroDeRede([http.Client? cliente])
      : _cliente = cliente ?? clienteDeRede() {
    atual = this;
  }

  /// O que o app está usando, quando há um.
  static RegistroDeRede? atual;

  static Object? Function()? marcaDaChamada;
  static void Function(ChamadaDeRede)? aoComecar;
  static void Function(ChamadaDeRede)? aoTerminar;

  /// As mais antigas saem: uma sessão longa de debug não pode crescer sem fim.
  static const _limite = 2000;

  final http.Client _cliente;
  final Queue<ChamadaDeRede> chamadas = Queue();

  int get emVoo => chamadas.where((c) => c.emVoo).length;

  /// O que [corpo] pedir à rede não é da tela aberta nem da ação em curso.
  static T adiantando<T>(T Function() corpo) =>
      runZoned(corpo, zoneValues: const {#leituraAdiantada: true});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest pedido) async {
    final adiantada = Zone.current[#leituraAdiantada] == true;
    final c = ChamadaDeRede._(
      pedido.method,
      _alvo(pedido.url),
      kReleaseMode ? '' : _filtros(pedido.url),
      Get.currentRoute,
      adiantada ? null : marcaDaChamada?.call(),
      adiantada: adiantada,
    );
    if (!kReleaseMode) {
      chamadas.addLast(c);
      if (chamadas.length > _limite) chamadas.removeFirst();
    }
    aoComecar?.call(c);

    void terminar() {
      if (!c.emVoo) return;
      c.fim = developer.Timeline.now;
      if (!kReleaseMode) developer.log('$c', name: 'rede');
      aoTerminar?.call(c);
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
