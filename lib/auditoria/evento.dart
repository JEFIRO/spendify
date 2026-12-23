import 'package:uuid/uuid.dart';

import 'nomes_do_app.dart';
import 'redactor.dart';

const _uuid = Uuid();

enum Severidade { info, warn, error, fatal }

/// Uma linha do registro de auditoria.
///
/// Só nasce por [Evento.new], que passa tudo pelo [Redactor]: não existe jeito
/// de montar um evento com um campo que ele não conhece.
class Evento {
  Evento(
    this.tipo, {
    this.severidade = Severidade.info,
    String? tela,
    String? acao,
    num? ms,
    this.ok,
    Object? erro,
    this.correlacao,
    this.rede,
    this.sessao,
    Map<String, Object?> dados = const {},
    DateTime? em,
  })  : assert(Redactor.tipos.contains(tipo), 'tipo fora do catálogo: $tipo'),
        assert(acao == null || acoesDoApp.contains(acao),
            'ação fora do catálogo: $acao'),
        id = _uuid.v4(),
        em = (em ?? DateTime.now()).toUtc(),
        tela = Redactor.tela(tela),
        acao = acoesDoApp.contains(acao) ? acao : null,
        ms = ms == null || !ms.isFinite || ms < 0 ? null : ms.round(),
        erro = Redactor.codigoDeErro(erro),
        dados = Redactor.payload(dados);

  /// Quem deduplica no servidor: reenviar o mesmo lote não cria linha nova.
  final String id;
  final DateTime em;
  final String tipo;
  final Severidade severidade;
  final String tela;
  final String? acao;
  final int? ms;
  final bool? ok;
  final String? erro;

  /// Liga o toque à requisição e ao resultado.
  final String? correlacao;
  final String? rede;

  /// Só quando o evento é de uma sessão que não é a do lote (o fim da
  /// anterior, descoberto na abertura seguinte).
  final String? sessao;
  final Map<String, Object?> dados;

  Map<String, Object?> toJson() => {
        'id': id,
        'ts': em.toIso8601String(),
        'tipo': tipo,
        if (severidade != Severidade.info) 'sev': severidade.name,
        'tela': tela,
        if (acao != null) 'acao': acao,
        if (ms != null) 'ms': ms,
        if (ok != null) 'ok': ok,
        if (erro != null) 'erro': erro,
        if (correlacao != null) 'cor': correlacao,
        if (rede != null) 'rede': rede,
        if (sessao != null) 'sessao': sessao,
        if (dados.isNotEmpty) 'p': dados,
      };

  /// O resumo que entra na trilha dos erros seguintes.
  Map<String, Object?> get passo => {
        'tipo': tipo,
        'tela': tela,
        if (acao != null) 'acao': acao,
        if (dados['alvo'] != null) 'alvo': dados['alvo'],
        if (ms != null) 'ms': ms,
        if (ok != null) 'ok': ok,
      };
}

String novoId() => _uuid.v4();
