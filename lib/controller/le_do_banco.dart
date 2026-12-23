// Como uma tela se monta com o que lê do banco.
//
// O controlador escreve [LeDoBanco.ler]: as consultas e, no fim, como pôr o
// resultado na tela. O resto vem pronto: abrir com o que estava guardado,
// conferir por trás, refazer-se quando alguém grava no que ela leu e nunca
// deixar uma resposta atrasada cobrir a mais nova.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/shared/acao_imediata.dart';

/// Põe na tela o que acabou de ser lido.
typedef Mostrar = void Function();

mixin LeDoBanco on GetxController {
  /// Verdadeiro enquanto alguém espera a resposta. A conferência por trás não o
  /// liga.
  RxBool get carregando;

  /// Faz as consultas e devolve como mostrar o que veio. Nada é escrito na tela
  /// antes disso: se pedirem outra leitura no meio, esta é descartada inteira.
  @protected
  Future<Mostrar> ler();

  /// Do que a tela trata: o mês, o cliente. Mudou, o que está nela não serve.
  @protected
  Object? get assunto => null;

  /// Só quem pediu a leitura fica sabendo que ela falhou.
  @protected
  void aoFalhar(Object erro) {}

  late final _leitura = LeituraDeTela(_ler);

  /// O assunto do que está na tela; nulo enquanto não há nada nela.
  ({Object? de})? _naTela;

  bool get _semDados => _naTela == null || _naTela!.de != assunto;

  /// O assunto novo já está na tela, tirado da memória.
  @protected
  void jaMostra() => _naTela = (de: assunto);

  /// Ainda não há o que mostrar: é a hora do esqueleto.
  bool get esperando => carregando.value && _semDados;

  Future<void> carregar() => _leitura.rodar();

  /// Para quem puxou a tela para atualizar: espera o banco.
  Future<void> atualizar() => _leitura.rodar(daRede: true);

  /// Para quando a tela volta a aparecer.
  void conferir() {
    if (!isClosed) _leitura.conferir();
  }

  /// Ao sair da conta: quem sobrevive a ela esquece o que leu, e o que ainda
  /// estiver no ar não volta para a tela.
  @mustCallSuper
  void limpar() {
    _leitura.encerrar();
    _naTela = null;
    _mudadas.clear();
    _ficouParaDepois = false;
  }

  /// As listas com toques que o banco ainda não confirmou.
  final _mudadas = Map<Object, _Mudada>.identity();
  var _ficouParaDepois = false;

  /// As gravações daqui, uma de cada vez e na ordem dos toques.
  Future<void> _fila = Future.value();

  /// [lista] muda no toque e [gravar] corre por trás. Deu certo, segue para
  /// [deu]; se não, só este toque é desfeito e o aviso de [falhou] oferece
  /// tentar de novo, por isso repetir [gravar] precisa ser inofensivo. Responde
  /// se gravou.
  @protected
  Future<bool> mudar<T>(
    RxList<T> lista,
    List<T> Function(List<T> atual) como, {
    required Future<void> Function() gravar,
    required String falhou,
    VoidCallback? deu,
  }) {
    final mudada = (_mudadas[lista] ??= _Mudada<T>(lista)) as _Mudada<T>;
    mudada.tocar(como);
    final vez = _fila.then((_) async {
      Object? erro;
      try {
        await telaJaMudou(gravar).timeout(const Duration(seconds: 20));
      } catch (e) {
        debugPrint('$runtimeType: não gravou — $e');
        erro = e;
      }
      // Depois de sair da conta a lista já é de outra pessoa.
      if (!identical(_mudadas[lista], mudada)) return erro == null;

      mudada.terminou(como, gravou: erro == null);
      if (mudada.semToques) _mudadas.remove(lista);
      if (_mudadas.isEmpty && _ficouParaDepois && !isClosed) {
        _ficouParaDepois = false;
        unawaited(carregar());
      }
      if (erro == null) {
        deu?.call();
        return true;
      }
      avisarFalha(
        erro,
        falhou,
        repetir: () =>
            mudar(lista, como, gravar: gravar, falhou: falhou, deu: deu),
      );
      return false;
    });
    _fila = vez.then((_) {}, onError: (_) {});
    return vez;
  }

  @override
  void onClose() {
    _leitura.encerrar();
    super.onClose();
  }

  Future<void> _ler() async {
    final porTras = LeituraDeTela.silenciosa;
    final alvo = assunto;
    Timer? demora;
    if (!porTras) {
      if (_naTela == null) {
        carregando.value = true;
      } else {
        // Com a resposta guardada, a troca de mês cabe em poucos quadros, e um
        // esqueleto no meio seria só uma piscada.
        demora = Timer(const Duration(milliseconds: 80), () {
          // Quem trocou de mês de novo já não espera por este.
          if (!LeituraDeTela.superada) carregando.value = true;
        });
      }
    }
    try {
      final mostrar = await ler();
      if (LeituraDeTela.superada) return;
      if (_mudadas.isNotEmpty) {
        // Esta resposta não conhece o toque que ainda está gravando.
        _ficouParaDepois = true;
        carregando.value = _semDados;
        return;
      }
      mostrar();
      _naTela = (de: alvo);
      carregando.value = false;
    } catch (e) {
      debugPrint('$runtimeType: a leitura falhou — $e');
      if (LeituraDeTela.superada) return;
      LeituraDeTela.falhou();
      if (porTras) return;
      // Sem nada para mostrar, o esqueleto fica: vazio ou zero seria mentira. A
      // leitura se repete sozinha.
      carregando.value = _semDados;
      aoFalhar(e);
    } finally {
      demora?.cancel();
    }
  }
}

/// Uma lista como o banco a tem, mais os toques que ele ainda não confirmou.
class _Mudada<T> {
  _Mudada(this._lista) : _noBanco = _lista.toList();

  final RxList<T> _lista;
  List<T> _noBanco;
  final _toques = <List<T> Function(List<T>)>[];

  bool get semToques => _toques.isEmpty;

  void tocar(List<T> Function(List<T>) como) {
    _toques.add(como);
    _lista.assignAll(como(_lista.toList()));
  }

  void terminou(List<T> Function(List<T>) como, {required bool gravou}) {
    _toques.remove(como);
    if (gravou) {
      _noBanco = como(_noBanco);
    } else {
      _lista.assignAll(_toques.fold<List<T>>(_noBanco, (l, f) => f(l)));
    }
  }
}
