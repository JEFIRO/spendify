// Quanto cada tela demora, do ponto de vista de quem olha para ela.
//
// - primeiro quadro: a tela apareceu, mesmo que só com o esqueleto;
// - conteúdo: a primeira resposta do banco virou quadro;
// - completo: a rede ficou quieta por 300 ms;
// - permanência: o tempo com a tela aberta e o app na frente.
//
// Sai um evento por tela, quando ela deixa de ser a atual. Os quadros são
// somados aqui e saem no mesmo evento: um evento por quadro custaria mais do
// que o problema que se quer medir.

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../services/registro_de_rede.dart';
import 'audit_logger.dart';
import 'evento.dart';
import 'redactor.dart';

class _TelaAberta {
  _TelaAberta(this.nome, this.origem, {this.retorno = false});

  final String nome;
  final String origem;

  /// Voltou para uma tela que já estava montada: não há carga para medir.
  final bool retorno;
  final relogio = Stopwatch()..start();
  int? primeiroQuadro;
  int? conteudo;
  int? completo;
  int requisicoes = 0;
  /// As desta tela ainda sem resposta. As da tela anterior não contam.
  final abertas = <ChamadaDeRede>{};
  int quadros = 0;
  int lentos = 0;
  int pior = 0;
  Timer? silencio;

  int get agora => relogio.elapsedMilliseconds;
}

class ObservadorDeTelas extends NavigatorObserver {
  /// A aba aberta de cada rota com abas. O nome da rota é o da primeira, e ao
  /// voltar para ela a tela é a que ficou aberta.
  static final abaDa = Expando<String>();

  _TelaAberta? _atual;
  bool _ligado = false;

  void ligar() {
    if (_ligado) return;
    _ligado = true;
    RegistroDeRede.aoComecar = _comecou;
    final jaOuvia = RegistroDeRede.aoTerminar;
    RegistroDeRede.aoTerminar = (c) {
      jaOuvia?.call(c);
      _terminou(c);
    };
    SchedulerBinding.instance.addTimingsCallback(_quadros);
    AuditLogger.aoIrParaOFundo.add(_sair);
    AuditLogger.aoVoltar.add(() {
      final nome = AuditLogger.telaAtual;
      _atual = _TelaAberta(nome, nome, retorno: true);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _entrar(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _entrar(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _entrar(previousRoute, retorno: true);
  }

  void _entrar(Route<dynamic>? rota, {bool retorno = false}) {
    // Diálogo e folha não são tela: a de baixo continua sendo a atual.
    if (rota is! PageRoute) return;
    final nome = Redactor.tela(abaDa[rota] ?? rota.settings.name);
    final origem = _atual?.nome ?? AuditLogger.telaAtual;
    _sair();
    AuditLogger.telaAtual = nome;
    if (!AuditLogger.ligado) return;
    final t = _atual = _TelaAberta(nome, origem, retorno: retorno);
    if (retorno) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      t.primeiroQuadro = t.agora;
      _esperarSilencio(t);
    });
  }

  void _comecou(ChamadaDeRede c) {
    final t = _atual;
    if (t == null || t.retorno || t.completo != null) return;
    t.silencio?.cancel();
    t.requisicoes++;
    t.abertas.add(c);
  }

  void _terminou(ChamadaDeRede c) {
    final t = _atual;
    if (t == null || !t.abertas.remove(c)) return;
    if (t.conteudo == null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => t.conteudo ??= t.agora);
    }
    _esperarSilencio(t);
  }

  void _esperarSilencio(_TelaAberta t) {
    if (t.abertas.isNotEmpty || t.completo != null) return;
    t.silencio?.cancel();
    final quando = t.agora;
    t.silencio = Timer(const Duration(milliseconds: 300), () {
      if (t.abertas.isNotEmpty) return;
      t.completo ??= quando;
      // A resposta não mudou nada na tela: sem isto, o conteúdo "chegaria" só
      // no próximo quadro, que pode ser o cliente digitando segundos depois.
      if (t.requisicoes > 0) t.conteudo ??= quando;
    });
  }

  void _quadros(List<FrameTiming> tempos) {
    final t = _atual;
    if (t == null || !AuditLogger.ligado) return;
    for (final q in tempos) {
      final ms = q.totalSpan.inMilliseconds;
      t.quadros++;
      if (ms > 32) t.lentos++;
      if (ms > t.pior) t.pior = ms;
      if (ms > 700) {
        AuditLogger.registrar('travamento',
            severidade: Severidade.warn,
            tela: t.nome,
            ms: ms,
            dados: {
              'construcao_ms': q.buildDuration.inMilliseconds,
              'desenho_ms': q.rasterDuration.inMilliseconds,
            });
      }
    }
  }

  void _sair() {
    final t = _atual;
    _atual = null;
    if (t == null) return;
    t.silencio?.cancel();
    AuditLogger.registrar('tela', tela: t.nome, ms: t.agora, dados: {
      'origem': t.origem,
      if (t.retorno) 'retorno': true,
      if (!t.retorno) ...{
        'primeiro_quadro_ms': t.primeiroQuadro,
        'conteudo_ms': t.conteudo ?? t.primeiroQuadro,
        'completo_ms': t.completo,
        'requisicoes': t.requisicoes,
        // Saiu antes de terminar de carregar.
        'interrompida': t.completo == null,
      },
      'quadros': t.quadros,
      'quadros_lentos': t.lentos,
      'pior_quadro_ms': t.pior,
      'memoria_mb': AuditLogger.memoriaMb,
    });
  }
}

final observadorDeTelas = ObservadorDeTelas();
