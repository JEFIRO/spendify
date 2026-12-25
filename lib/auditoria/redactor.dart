// O único caminho de um dado até o registro de auditoria.
//
// Lista de permitidos, não de proibidos: um campo que não está em
// `camposPermitidos` some, e um campo permitido com valor fora do formato dele
// também some. Esquecer de cadastrar um campo novo perde um dado de
// diagnóstico; esquecer de proibir um campo novo vazaria a vida financeira de
// alguém. O erro possível é sempre o primeiro.
//
// Texto livre não existe aqui. Mensagem de erro passa por um vocabulário
// técnico fechado, porque o Postgres e o Dart citam o dado dentro dela
// ("Key (name)=(Nubank) already exists").

import 'nomes_do_app.dart';

/// Devolve o valor limpo, ou null quando ele não pode ser gravado.
typedef Regra = Object? Function(Object? valor);

class Redactor {
  Redactor._();

  static final _uuid =
      RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
  static final _erro = RegExp(r'^_?[A-Z]\w{0,50}(Error|Exception)$');
  // SQLSTATE sempre tem algarismo: sem essa exigência "INTER" passaria.
  static final _codigo =
      RegExp(r'^(PGRST\d{3}|\d{3}|(?=.*\d)[0-9A-Z]{5}|[a-z]+(_[a-z]+)+)$');
  static final _quadroDaPilha = RegExp(
      r'^#\d+\s+[\w.<>$ ]{1,120} \((?:package|dart):[\w/.\-]+(?::\d+){0,2}\)$');

  static Regra _inteiro([int maximo = 1 << 31]) => (v) =>
      v is num && v.isFinite && v >= 0 ? v.round().clamp(0, maximo) : null;
  static Object? _booleano(Object? v) => v is bool ? v : null;
  static Regra _formato(RegExp r) =>
      (v) => v is String && r.hasMatch(v) ? v : null;
  static Regra _umDe(Set<String> opcoes) =>
      (v) => v is String && opcoes.contains(v) ? v : null;

  static const faixas = {
    '0-50', '50-100', '100-500', '500-1000', '1000-5000', '5000+', //
  };

  static const tipos = {
    'sessao_inicio', 'sessao_fim', 'encerramento_anormal', 'tela', 'acao', //
    'requisicao', 'erro', 'travamento', 'importacao', 'exportacao', 'permissao',
    'sincronizacao', 'alerta', 'plano', 'relato',
  };

  static const _codigosDoApp = {'sem_rede', 'timeout', 'outro', 'erro_do_app'};

  /// Um valor em reais só sai do aparelho como faixa, e ela nasce aqui.
  static String faixaDeValor(num valor) => switch (valor.abs()) {
        < 50 => '0-50',
        < 100 => '50-100',
        < 500 => '100-500',
        < 1000 => '500-1000',
        < 5000 => '1000-5000',
        _ => '5000+',
      };

  static final Map<String, Regra> camposPermitidos = {
    // Sessão e aparelho
    'inicio': _umDe({'frio', 'quente'}),
    'idioma': _formato(RegExp(r'^[a-z]{2}([_-][A-Z]{2})?$')),
    'tema': _umDe({'claro', 'escuro'}),
    'plano': _umDe({'free', 'full', 'managed'}),
    'memoria_mb': _inteiro(100000),
    // Telas
    'origem': _umDe(telasDoApp),
    'primeiro_quadro_ms': _inteiro(),
    'conteudo_ms': _inteiro(),
    'completo_ms': _inteiro(),
    'requisicoes': _inteiro(),
    'retorno': _booleano,
    'interrompida': _booleano,
    'quadros': _inteiro(),
    'quadros_lentos': _inteiro(),
    'pior_quadro_ms': _inteiro(),
    'construcao_ms': _inteiro(),
    'desenho_ms': _inteiro(),
    // Ações
    'entidade_id': _formato(_uuid),
    'relato_id': _formato(_uuid),
    'otimista': _booleano,
    'rollback': _booleano,
    'desfazer': _booleano,
    'faixa_valor': _umDe(faixas),
    // Requisições
    'alvo': _umDe(alvosDoApp),
    'metodo': _umDe({'GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'HEAD'}),
    'status': _inteiro(599),
    'bytes': _inteiro(),
    'tentativa': _inteiro(100),
    // Erros
    'erro_tipo': _formato(_erro),
    'mensagem': _mensagem,
    'pilha': _pilha,
    'trilha': _trilha,
    'repeticoes': _inteiro(),
    // Importações: só contagens
    'fonte': _umDe({'csv', 'sms', 'audio'}),
    // De onde veio o formato, nunca qual banco: o nome dele diz onde a pessoa tem
    // conta.
    'modelo': _umDe({'usuario', 'pronto', 'generico'}),
    'linhas': _inteiro(),
    'linhas_com_erro': _inteiro(),
    'erros_data': _inteiro(),
    'erros_valor': _inteiro(),
    'recebidas': _inteiro(),
    'processadas': _inteiro(),
    'ignoradas_antigas': _inteiro(),
    'ignoradas_repetidas': _inteiro(),
    'ignoradas_nao_financeiras': _inteiro(),
    'sem_lancamento': _inteiro(),
    'motivo': _umDe({
      'sem_permissao', 'sem_fala', 'sem_rede', 'timeout', 'cancelado', //
      'formato', 'indisponivel', 'outro',
    }),
    // Sistema
    'permissao': _umDe({'sms', 'microfone', 'notificacao'}),
    'estado': _umDe({'concedida', 'negada', 'revogada'}),
    'alerta': _umDe({
      'orcamento', 'marco', 'pico_de_gasto', 'divisao', 'lembrete', //
      'vencimento', 'fatura', 'fechamento', 'reuniao', 'relatorio', 'outro',
    }),
    'fila': _inteiro(),
    'agendados': _inteiro(),
    'falhas': _inteiro(),
    'tamanho_kb': _inteiro(),
  };

  /// O payload que pode ser gravado. Nunca lança: auditar não pode derrubar a
  /// ação que está sendo auditada.
  static Map<String, Object?> payload(Map<String, Object?> bruto) {
    final limpo = <String, Object?>{};
    bruto.forEach((campo, valor) {
      final v = camposPermitidos[campo]?.call(valor);
      if (v != null) limpo[campo] = v;
    });
    return limpo;
  }

  /// SQLSTATE, código HTTP ou código do Auth. Outra coisa vira 'outro'.
  static String? codigoDeErro(Object? v) => v == null
      ? null
      : _codigosDoApp.contains('$v') || _codigo.hasMatch('$v')
          ? '$v'
          : 'outro';

  // Rota do Get vem como "/ContaFormScreen"; parâmetro de rota não entra.
  static String tela(String? rota) {
    final nome = (rota ?? '').split('?').first.replaceFirst('/', '');
    return telasDoApp.contains(nome) ? nome : 'desconhecida';
  }

  static Object? _pilha(Object? v) {
    if (v == null) return null;
    final linhas = '$v'
        .split('\n')
        .map((l) => l.trim())
        .where(_quadroDaPilha.hasMatch)
        .take(30)
        .toList();
    return linhas.isEmpty ? null : linhas;
  }

  /// Os últimos 50 passos, cada um só com nome e resultado.
  static Object? _trilha(Object? v) {
    if (v is! List) return null;
    final passos = <Map<String, Object?>>[];
    for (final p in v.length > 50 ? v.sublist(v.length - 50) : v) {
      if (p is! Map) continue;
      final passo = {
        if (_umDe(tipos)(p['tipo']) case final Object s) 'tipo': s,
        if (_umDe(telasDoApp)(p['tela']) case final Object s) 'tela': s,
        if (_umDe(acoesDoApp)(p['acao']) case final Object s) 'acao': s,
        if (_umDe(alvosDoApp)(p['alvo']) case final Object s) 'alvo': s,
        if (_inteiro()(p['ms']) case final Object n) 'ms': n,
        if (p['ok'] is bool) 'ok': p['ok'],
      };
      if (passo.isNotEmpty) passos.add(passo);
    }
    return passos.isEmpty ? null : passos;
  }

  static final _pedaco = RegExp(r'[^\s]+');
  static final _numero = RegExp(r'^[-+]?\d+([.,]\d+)*$');

  /// Só sobrevive o que é jargão de framework e de banco; o resto vira "▢" e
  /// número vira "#". O que está entre aspas ou parênteses sai inteiro.
  static Object? _mensagem(Object? v) {
    if (v is! String) return null;
    final sem = v.split('\n').first.replaceAll(
        RegExp(r'"[^"]*"?|' r"'[^']*'?" r'|\([^)]*\)?|=\S*'), ' ▢ ');
    final saida = <String>[];
    for (final m in _pedaco.allMatches(sem).take(40)) {
      final p = m[0]!.replaceAll(RegExp(r'^[,.:;!?]+|[,.:;!?]+$'), '');
      if (p.isEmpty) continue;
      final item = _numero.hasMatch(p)
          ? '#'
          : _vocabulario.contains(p.toLowerCase())
              ? p.toLowerCase()
              : '▢';
      if (saida.isEmpty || item != '▢' || saida.last != '▢') saida.add(item);
    }
    return saida.every((p) => p == '▢' || p == '#') ? null : saida.join(' ');
  }

  static final _vocabulario = ('a an and are as at be been before being bottom '
          'build but by call called cannot cast check column connection '
          'constraint constraints content could current dart data deactivated '
          'denied descendant did dispose disposed does duplicate during element '
          'error exception exists expected failed for foreign found from has '
          'have height host if in index infinite input int invalid is it its '
          'key layout left length level list lookup main match missing more '
          'mounted must negative network no not null object of on operation or '
          'out overflowed parse permission pixels policy private range refused '
          'relation renderbox renderflex request reset right row rows '
          'row-level security setstate size socketexception state string '
          'subtype table than that the this timed timeout to top tried type '
          'unbounded unexpected unique unsupported used value values version '
          'violates was when while widget width with without')
      .split(' ')
      .toSet();
}
