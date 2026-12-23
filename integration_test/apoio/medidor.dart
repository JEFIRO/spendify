// O motor do roteiro de medição: faz o gesto, olha cada quadro e diz quando a
// tela respondeu, quando mostrou algo útil e quando terminou.
//
// Nada depende de saber como cada tela é por dentro. A cada quadro ele anota os
// textos que estão na rota da frente e se há indicador de carga. Quando a tela
// assenta, os textos do fim dizem o que era "o dado":
//   * tela nova: o primeiro conteúdo útil é o primeiro quadro com metade dos
//     números finais, e o dado completo é o quadro a partir do qual todos ficam;
//   * mesma tela (ação, troca de mês): conta só o que mudou entre o toque e o
//     fim — o que entrou tem de estar lá e o que saiu não pode mais estar.
// Ícones contam, porque no Flutter eles também são texto. O critério é o mesmo
// antes e depois das correções.
//
// Os tempos saem do relógio monotônico dos próprios quadros (FrameTiming), do
// toque até o fim da rasterização.

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/services/registro_de_rede.dart';

typedef Json = Map<String, dynamic>;

class _Quadro {
  final int numero;
  final int agora;
  final Route<dynamic>? rota;
  final Set<String> textos;
  final bool carregando;
  _Quadro(this.numero, this.agora, this.rota, this.textos, this.carregando);

  bool difereDe(_Quadro o) =>
      !identical(rota, o.rota) ||
      carregando != o.carregando ||
      !setEquals(textos, o.textos);
}

class Medidor {
  Medidor(this.t) {
    SchedulerBinding.instance.addTimingsCallback(_tempos.addAll);
  }

  final WidgetTester t;

  final _tempos = <FrameTiming>[];
  final _quadros = <_Quadro>[];
  bool _olhando = false;
  int _vez = 0;
  int _mudouEm = 0;
  int _toque = 0;
  _Quadro? _inicial;
  int _custoDeOlhar = 0;
  int _olhadas = 0;

  Iterable<ChamadaDeRede> get _rede => RegistroDeRede.atual!.chamadas;

  /// O que a tela aberta espera. A leitura adiantada corre ao mesmo tempo, mas
  /// ninguém está parado por ela: sai numa conta própria.
  bool get _aTelaEspera => _rede.any((c) => c.emVoo && !c.adiantada);

  /// Faz [gesto] e mede até a tela assentar.
  ///
  /// [ate] segura o fim da medição até algo aparecer: a abertura do app passa
  /// 2 s parada na vinheta e, sem isto, pareceria pronta. [olhar] desligado
  /// serve à rolagem, em que os textos mudam o tempo todo e olhar custa.
  Future<Json> medir(
    Future<void> Function() gesto, {
    bool contarBuilds = false,
    bool olhar = true,
    Finder? ate,
    Duration limite = const Duration(seconds: 15),
  }) async {
    await repousar();
    _tempos.clear();
    _quadros.clear();
    _custoDeOlhar = _olhadas = 0;
    final antes = _rede.length;
    if (contarBuilds) {
      debugProfileBuildsEnabled = true;
      FlutterTimeline.debugCollectionEnabled = true;
      FlutterTimeline.debugReset();
    }

    String? erro;
    _toque = 0;
    if (olhar) _olhar();
    try {
      await gesto();
      if (_toque == 0) tocou();
      if (!await _assentar(limite, antes, ate)) {
        erro = 'não assentou em ${limite.inSeconds} s';
      }
    } catch (e) {
      erro = '$e'.split('\n').first;
      if (_toque == 0) tocou();
    }
    // Os tempos de quadro chegam em lotes de ~100 ms.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _olhando = false;

    Json? builds;
    if (contarBuilds) {
      builds = _colherBuilds();
      FlutterTimeline.debugCollectionEnabled = false;
      debugProfileBuildsEnabled = false;
    }
    return {
      ..._resumir([
        for (final c in _rede.skip(antes))
          if (c.inicio >= _toque) c
      ]),
      if (builds != null) 'builds': builds,
      if (erro != null) 'erro': erro,
    };
  }

  /// Quem faz o gesto avisa a hora do toque: o preparo não conta. O que estava
  /// na tela nesse instante é a referência para saber quando ela respondeu.
  void tocou() {
    _inicial = _fotografar();
    _toque = developer.Timeline.now;
  }

  /// Espera a tela parar: sem chamada em voo, sem carga e sem texto mudando.
  ///
  /// O silêncio é maior que os 400 ms que o app espera antes de ler os meses
  /// vizinhos: o passo seguinte começa com essa leitura terminada.
  Future<void> repousar({int silencio = 600, int limite = 12000}) async {
    final jaOlhava = _olhando;
    if (!jaOlhava) _olhar();
    final fim = DateTime.now().add(Duration(milliseconds: limite));
    _mudouEm = developer.Timeline.now;
    while (DateTime.now().isBefore(fim)) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (RegistroDeRede.atual!.emVoo == 0 &&
          !(_quadros.lastOrNull?.carregando ?? false) &&
          developer.Timeline.now - _mudouEm > silencio * 1000) {
        break;
      }
    }
    _olhando = jaOlhava;
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  Future<bool> _assentar(Duration limite, int antes, Finder? ate) async {
    final fim = DateTime.now().add(limite);
    var esperando = ate != null;
    while (DateTime.now().isBefore(fim)) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final agora = developer.Timeline.now;
      if (esperando) {
        esperando = ate!.evaluate().isEmpty;
        continue;
      }
      // Uma tela que só pede dados depois do primeiro quadro ainda não
      // assentou, mesmo que nada tenha mudado até aqui.
      if (agora - _toque < 600000) continue;
      final fimDaRede = _rede
          .skip(antes)
          .where((c) => !c.adiantada)
          .fold(0, (m, c) => (c.fim ?? 0) > m ? c.fim! : m);
      if (!_aTelaEspera &&
          !(_olhando && (_quadros.lastOrNull?.carregando ?? false)) &&
          agora - _mudouEm > 450000 &&
          agora - fimDaRede > 450000) {
        return true;
      }
    }
    return false;
  }

  // ── O que está na tela ────────────────────────────────────────────────

  /// Olha cada quadro logo depois de ele ser entregue. Dentro do quadro, a conta
  /// entraria no tempo de montagem e atrasaria a própria tela.
  void _olhar() {
    _olhando = true;
    final vez = ++_vez;
    void colher(Duration _) {
      if (!_olhando || vez != _vez) return;
      final numero =
          SchedulerBinding.instance.platformDispatcher.frameData.frameNumber;
      Timer.run(() {
        if (!_olhando || vez != _vez) return;
        final antes = developer.Timeline.now;
        final q = _fotografar(numero);
        if (_quadros.isEmpty || q.difereDe(_quadros.last)) _mudouEm = antes;
        _quadros.add(q);
        _custoDeOlhar += developer.Timeline.now - antes;
        _olhadas++;
      });
      SchedulerBinding.instance.addPostFrameCallback(colher);
    }

    SchedulerBinding.instance.addPostFrameCallback(colher);
    SchedulerBinding.instance.scheduleFrame();
  }

  _Quadro _fotografar([int numero = -1]) {
    final rota = rotaDaFrente();
    final contexto = rota is ModalRoute ? rota.subtreeContext : null;
    final raiz = contexto?.findRenderObject() ??
        WidgetsBinding.instance.rootElement?.findRenderObject();
    final textos = <String>{};
    var carregando = false;
    var chaves = 0;

    void visitar(RenderObject o) {
      if (o is RenderOffstage && o.offstage) return;
      if (o is RenderParagraph) {
        final s = o.text;
        textos.add(s is TextSpan && s.children == null
            ? s.text ?? ''
            : s.toPlainText());
        return;
      }
      if (o is RenderCustomPaint) {
        final p = o.foregroundPainter ?? o.painter;
        final nome = _nomeDe(p.runtimeType);
        if (nome.endsWith('ProgressIndicatorPainter')) {
          // Com valor é barra de dado; sem valor é "carregando".
          if ((p as dynamic).value == null) carregando = true;
        } else if (nome == '_SwitchPainter') {
          final onde = (p as dynamic).position.value as double;
          final estado = onde == 0
              ? 'desligada'
              : onde == 1
                  ? 'ligada'
                  : 'andando';
          textos.add('chave ${String.fromCharCode(65 + chaves++)} $estado');
        }
      } else if (_nomeDe(o.runtimeType) == '_ShimmerFilter') {
        carregando = true;
      }
      o.visitChildren(visitar);
    }

    if (raiz != null) visitar(raiz);
    return _Quadro(
      numero,
      developer.Timeline.now,
      rota,
      textos,
      carregando,
    );
  }

  static final _nomes = <Type, String>{};
  static String _nomeDe(Type t) => _nomes[t] ??= '$t';

  /// Página, folha ou diálogo: o que o cliente está vendo na frente.
  static Route<dynamic>? rotaDaFrente() {
    Route<dynamic>? topo;
    Get.key.currentState?.popUntil((r) {
      topo = r;
      return true;
    });
    return topo;
  }

  /// Os textos de agora, para explicar um passo que não achou o alvo.
  List<String> textosDaTela() =>
      _fotografar().textos.where((s) => s.length > 1).take(60).toList();

  // ── Contas ────────────────────────────────────────────────────────────

  static final _digito = RegExp(r'\d');

  Json _resumir(List<ChamadaDeRede> todas) {
    final chamadas = [
      for (final c in todas)
        if (!c.adiantada) c
    ];
    final adiantadas = todas.where((c) => c.adiantada);
    final inicial = _inicial!;
    final fimDoQuadro = {
      for (final q in _tempos)
        q.frameNumber: q.timestampInMicroseconds(FramePhase.rasterFinish),
    };
    int naTela(_Quadro q) => fimDoQuadro[q.numero] ?? q.agora;
    int? ms(_Quadro? q) =>
        q == null ? null : ((naTela(q) - _toque) / 1000).round();

    final depois = _quadros.where((q) => naTela(q) > _toque).toList();
    _Quadro? resposta, util, pronto;
    var mudou = false;
    if (depois.isNotEmpty) {
      final fim = depois.last;
      final mesmaTela = identical(fim.rota, inicial.rota);
      final Set<String> entrou, saiu;
      if (mesmaTela) {
        entrou = fim.textos.difference(inicial.textos);
        saiu = inicial.textos.difference(fim.textos);
      } else {
        final comNumero = fim.textos.where(_digito.hasMatch).toSet();
        entrou = comNumero.isEmpty ? fim.textos : comNumero;
        saiu = const {};
      }
      mudou = !mesmaTela || entrou.isNotEmpty || saiu.isNotEmpty;
      for (final q in depois) {
        if (resposta == null && q.difereDe(inicial)) resposta = q;
        if (!identical(q.rota, fim.rota)) {
          pronto = null;
          continue;
        }
        final chegaram = entrou.where(q.textos.contains).length;
        final foram = saiu.where((s) => !q.textos.contains(s)).length;
        final cobre = entrou.isNotEmpty
            ? chegaram / entrou.length
            : saiu.isEmpty
                ? 1.0
                : foram / saiu.length;
        final total = entrou.length + saiu.length;
        final tudo = total == 0 ? 1.0 : (chegaram + foram) / total;
        if (util == null && cobre >= .5) util = q;
        if (tudo >= .98 && !q.carregando) {
          pronto ??= q;
        } else {
          pronto = null;
        }
      }
    }

    final daMedida = [
      for (final q in _tempos)
        if (q.timestampInMicroseconds(FramePhase.vsyncStart) >= _toque) q
    ];
    final custos = [
      for (final q in daMedida)
        (q.buildDuration > q.rasterDuration
                    ? q.buildDuration
                    : q.rasterDuration)
                .inMicroseconds /
            1000
    ]..sort();
    // Só o intervalo entre quadros seguidos: a pausa entre dois arrastos não é
    // quadro perdido.
    var emMovimento = 0, intervalos = 0;
    for (var i = 1; i < daMedida.length; i++) {
      final d = daMedida[i].timestampInMicroseconds(FramePhase.vsyncStart) -
          daMedida[i - 1].timestampInMicroseconds(FramePhase.vsyncStart);
      if (d > 0 && d < 250000) {
        emMovimento += d;
        intervalos++;
      }
    }

    return {
      'resposta_ms': ms(resposta),
      'conteudo_ms': ms(util),
      'completo_ms': ms(pronto),
      'requisicoes': chamadas.length,
      'em_serie': _emSerie(chamadas),
      'rede_ms': chamadas.fold<double>(0, (s, c) => s + c.ms).round(),
      'kb': (chamadas.fold<int>(0, (s, c) => s + c.bytes) / 1024).round(),
      'quadros': daMedida.length,
      'quadros_16': custos.where((c) => c > 16.7).length,
      'quadros_100': custos.where((c) => c > 100).length,
      'pior_quadro_ms': custos.isEmpty ? 0 : custos.last.round(),
      'fps': emMovimento == 0 ? null : (intervalos * 1e6 / emMovimento).round(),
      'memoria_mb': (ProcessInfo.currentRss / 1048576).round(),
      if (!mudou && _quadros.isNotEmpty) 'nota': 'nada mudou na tela',
      if (adiantadas.isNotEmpty) ...{
        'adiantadas': adiantadas.length,
        'adiantadas_kb':
            (adiantadas.fold<int>(0, (s, c) => s + c.bytes) / 1024).round(),
      },
      if (_olhadas > 0) 'olhar_ms': _custoDeOlhar / _olhadas / 1000,
      'chamadas': [
        for (final c in chamadas)
          {
            'alvo': '${c.metodo} ${c.alvo}',
            'filtros': c.filtros,
            'tela': c.tela,
            'inicio': ((c.inicio - _toque) / 1000).round(),
            'ms': c.ms.round(),
            'status': c.status,
            'bytes': c.bytes,
          }
      ],
    };
  }

  /// A maior corrente em que uma chamada só saiu depois de outra voltar.
  static int _emSerie(List<ChamadaDeRede> chamadas) {
    final porFim = [...chamadas]
      ..sort((a, b) => (a.fim ?? a.inicio).compareTo(b.fim ?? b.inicio));
    var n = 0, livre = 0;
    for (final c in porFim) {
      if (c.inicio >= livre) {
        n++;
        livre = c.fim ?? c.inicio;
      }
    }
    return n;
  }

  /// Quantas vezes cada tipo de widget foi construído ou atualizado. Quem lê o
  /// resultado no PC separa os que são do app.
  static Json _colherBuilds() {
    final porTipo = <String, int>{};
    for (final b in FlutterTimeline.debugCollect().aggregatedBlocks) {
      if (_fase.hasMatch(b.name)) continue;
      porTipo[b.name] = (porTipo[b.name] ?? 0) + b.count;
    }
    return porTipo;
  }

  static final _fase = RegExp(r'^(Animate|[A-Z_ ()]+)$|\(root\)');

  // ── Gestos ────────────────────────────────────────────────────────────

  Future<void> tocar(Finder f, {int n = 0}) async {
    final alvo = f.hitTestable();
    final quantos = alvo.evaluate().length;
    if (quantos == 0) {
      throw StateError('sem alvo: ${f.describeMatch(Plurality.one)}');
    }
    final onde = t.getCenter(alvo.at(n < 0 ? quantos + n : n));
    tocou();
    await t.tapAt(onde);
  }

  Future<void> arrastar(Finder f, int dy, {int n = 0}) async {
    final onde = t.getCenter(f.hitTestable().at(n));
    tocou();
    await t.timedDragFrom(
        onde, Offset(0, dy.toDouble()), const Duration(milliseconds: 300));
  }

  /// O voltar do sistema.
  Future<void> voltar() async {
    tocou();
    await Get.key.currentState!.maybePop();
  }

  /// Escreve num campo pelo mesmo caminho do teclado, com formatadores e
  /// `onChanged`, sem abrir o teclado do sistema.
  void digitar(Finder campo, String texto) {
    final estado = t.state<EditableTextState>(
        find.descendant(of: campo, matching: find.byType(EditableText)).first);
    tocou();
    estado.userUpdateTextEditingValue(
      TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: texto.length),
      ),
      SelectionChangedCause.keyboard,
    );
  }

  /// Traz o alvo para a tela, montando a lista até ele quando ela é preguiçosa.
  Future<void> trazer(Finder f) async {
    Future<void> quadro() =>
        Future<void>.delayed(const Duration(milliseconds: 60));
    final lista = f.evaluate().isEmpty ? _rolavel()?.position : null;
    while (lista != null &&
        f.evaluate().isEmpty &&
        lista.pixels < lista.maxScrollExtent) {
      lista.jumpTo((lista.pixels + lista.viewportDimension * .7)
          .clamp(0, lista.maxScrollExtent));
      await quadro();
    }
    if (f.evaluate().isEmpty) return;
    await Scrollable.ensureVisible(f.evaluate().first,
        alignment: .5, duration: Duration.zero);
    await quadro();
  }

  /// A lista vertical mais alta da rota da frente.
  ScrollableState? _rolavel() {
    final r = rotaDaFrente();
    final contexto = r is ModalRoute ? r.subtreeContext : null;
    ScrollableState? maior;
    void visitar(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        if (axisDirectionToAxis(s.axisDirection) == Axis.vertical &&
            s.position.hasContentDimensions &&
            s.position.maxScrollExtent > 24 &&
            s.position.viewportDimension >
                (maior?.position.viewportDimension ?? 0)) {
          maior = s;
        }
      }
      e.visitChildren(visitar);
    }

    contexto?.visitChildElements(visitar);
    return maior;
  }

  bool get temRolagem => _rolavel() != null;

  /// Rola com o dedo por 5 s, para baixo e para cima.
  Future<void> rolar() async {
    final lista = _rolavel();
    if (lista == null) throw StateError('nada para rolar');
    final caixa = lista.context.findRenderObject()! as RenderBox;
    final meio = caixa.localToGlobal(caixa.size.center(Offset.zero));
    final passo = (caixa.size.height * .55).clamp(120.0, 420.0);
    tocou();
    final fim = DateTime.now().add(const Duration(seconds: 5));
    var desce = true;
    while (DateTime.now().isBefore(fim) && lista.mounted) {
      final p = lista.position;
      if (p.pixels >= p.maxScrollExtent - 4) desce = false;
      if (p.pixels <= 4) desce = true;
      final dy = desce ? -passo : passo;
      await t.timedDragFrom(meio.translate(0, -dy / 2), Offset(0, dy),
          const Duration(milliseconds: 260));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  void aoTopo() => _rolavel()?.position.jumpTo(0);
}
