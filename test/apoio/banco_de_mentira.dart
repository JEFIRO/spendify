// Um PostgREST pequeno, em memória: guarda o que o app grava, responde às
// consultas com os filtros que o app usa e deixa o teste derrubar a rede.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:spendify/model/wallet/mudanca.dart' show efeitoEmConta;

import 'supabase_de_mentira.dart';

typedef LinhaDoBanco = Map<String, dynamic>;

/// Como a rede se comporta com o próximo pedido.
enum Rede {
  boa,

  /// O pedido nem chega ao banco.
  semRede,

  /// O banco grava, e o que se perde é a resposta do que foi escrito em
  /// [BancoDeMentira.perdeDe].
  perdeAResposta,
}

class ErroDoBanco implements Exception {
  final String codigo;
  final String mensagem;
  const ErroDoBanco(this.codigo, this.mensagem);
}

class BancoDeMentira {
  final tabelas = <String, List<LinhaDoBanco>>{};

  /// As que o banco calcula a cada consulta, a partir das tabelas.
  final views = <String, List<LinhaDoBanco> Function()>{};
  final pedidos = <http.Request>[];

  /// As funções do banco, pelo nome. Quem lança [ErroDoBanco] responde com ele.
  final funcoes =
      <String, Object? Function(Map<String, dynamic> parametros)>{};

  /// Os saldos contados como o banco conta: a abertura da conta mais tudo que
  /// foi efetivado nela.
  void comSaldos() {
    views['account_balances'] = () => [
          for (final c in tabelas['accounts'] ?? const <LinhaDoBanco>[])
            {
              ...c,
              'account_id': c['id'],
              'balance': (tabelas['transactions'] ?? const <LinhaDoBanco>[])
                  .where((l) => l['account_id'] == c['id'])
                  .fold<double>((c['initial_balance'] as num? ?? 0).toDouble(),
                      (soma, l) => soma + efeitoEmConta(l)),
            },
        ];
    views['user_balances'] = () => [
          {
            'user_id': usuarioDeTeste,
            'balance': views['account_balances']!()
                .fold<double>(0, (soma, c) => soma + (c['balance'] as double)),
          },
        ];
  }

  var rede = Rede.boa;
  var perdeDe = 'transactions';
  var _ids = 0;

  /// Os pedidos feitos a [tabela], com o método na frente: `GET transactions`.
  Iterable<String> get resumo =>
      pedidos.map((r) => '${r.method} ${r.url.pathSegments.skip(2).join('/')}');

  Future<http.Response> responder(http.Request r) async {
    pedidos.add(r);
    if (rede == Rede.semRede) throw const SocketException('sem rede');
    final resposta = _atender(r);
    if (rede == Rede.perdeAResposta &&
        r.method != 'GET' &&
        r.url.pathSegments.last == perdeDe) {
      throw const SocketException('caiu no meio');
    }
    return resposta;
  }

  http.Response _atender(http.Request r) {
    final nome = r.url.pathSegments.last;
    if (r.url.pathSegments.contains('rpc') && funcoes[nome] != null) {
      try {
        return jsonDe(
            r, funcoes[nome]!(jsonDecode(r.body) as Map<String, dynamic>));
      } on ErroDoBanco catch (e) {
        return jsonDe(r, {'code': e.codigo, 'message': e.mensagem}, 400);
      }
    }
    final linhas = views[nome]?.call() ?? (tabelas[nome] ??= []);
    bool passa(LinhaDoBanco l) => _passa(l, r.url.queryParametersAll);
    final prefere = r.headers['Prefer'] ?? '';

    switch (r.method) {
      case 'POST':
        final corpo = jsonDecode(r.body);
        final novas = [
          for (final n in corpo is List ? corpo : [corpo])
            <String, dynamic>{'id': '$nome-${++_ids}', ...n as Map},
        ];
        bool jaTem(LinhaDoBanco n) => linhas.any((l) => l['id'] == n['id']);
        if (prefere.contains('ignore-duplicates')) {
          novas.removeWhere(jaTem);
        } else if (prefere.contains('merge-duplicates')) {
          linhas.removeWhere((l) => novas.any((n) => n['id'] == l['id']));
        } else if (novas.any(jaTem)) {
          return jsonDe(
              r,
              {
                'code': '23505',
                'message': 'duplicate key value violates unique constraint '
                    '"${nome}_pkey"',
              },
              409);
        }
        linhas.addAll(novas);
        return _responder(r, prefere, novas, 201);
      case 'PATCH':
        final campos = jsonDecode(r.body) as Map<String, dynamic>;
        final mudam = linhas.where(passa).toList();
        for (final l in mudam) {
          l.addAll(campos);
        }
        return _responder(r, prefere, mudam, 200);
      case 'DELETE':
        final saem = linhas.where(passa).toList();
        linhas.removeWhere(passa);
        return _responder(r, prefere, saem, 200);
    }

    final q = r.url.queryParameters;
    var achadas = linhas.where(passa).toList();
    for (final o in (q['order'] ?? '').split(',').reversed) {
      final partes = o.split('.');
      if (partes.first.isEmpty) continue;
      final sinal = partes.contains('desc') ? -1 : 1;
      achadas.sort((a, b) =>
          sinal * '${a[partes.first]}'.compareTo('${b[partes.first]}'));
    }
    achadas = achadas
        .skip(int.parse(q['offset'] ?? '0'))
        .take(int.parse(q['limit'] ?? '1000'))
        .toList();
    return _umaOuVarias(r, achadas, 200);
  }

  http.Response _responder(http.Request r, String prefere,
          List<LinhaDoBanco> linhas, int status) =>
      prefere.contains('return=representation')
          ? _umaOuVarias(r, linhas, status)
          : jsonDe(r, null, status);

  http.Response _umaOuVarias(
      http.Request r, List<LinhaDoBanco> linhas, int status) {
    final uma = (r.headers['Accept'] ?? '').contains('pgrst.object');
    if (!uma) return jsonDe(r, linhas, status);
    if (linhas.length == 1) return jsonDe(r, linhas.single, status);
    return jsonDe(
        r,
        {
          'code': 'PGRST116',
          'message': 'não é uma linha só',
          'details': 'Results contain ${linhas.length} rows'
        },
        406);
  }

  static bool _passa(LinhaDoBanco l, Map<String, List<String>> filtros) {
    const fora = {
      'select',
      'order',
      'limit',
      'offset',
      'or',
      'on_conflict',
      'columns'
    };
    for (final MapEntry(key: coluna, value: regras) in filtros.entries) {
      if (fora.contains(coluna)) continue;
      final v = l[coluna];
      for (var regra in regras) {
        final nega = regra.startsWith('not.');
        if (nega) regra = regra.substring(4);
        final ponto = regra.indexOf('.');
        final (op, x) = (regra.substring(0, ponto), regra.substring(ponto + 1));
        final passou = switch (op) {
          'eq' => '$v' == x,
          'neq' => '$v' != x,
          'is' => v == null,
          'in' => _lista(x).contains('$v'),
          'gte' => v != null && _dia(v, x) >= 0,
          'gt' => v != null && _dia(v, x) > 0,
          'lte' => v != null && _dia(v, x) <= 0,
          'lt' => v != null && _dia(v, x) < 0,
          _ => throw UnsupportedError('filtro $coluna=$regra'),
        };
        if (passou == nega) return false;
      }
    }
    return true;
  }

  static Set<String> _lista(String x) => {
        for (final p in x.substring(1, x.length - 1).split(','))
          p.replaceAll('"', ''),
      };

  /// As datas do banco são dias; o app às vezes pergunta com a hora junto.
  static int _dia(Object v, String x) =>
      '$v'.compareTo(x.length > 10 ? x.substring(0, 10) : x);
}
