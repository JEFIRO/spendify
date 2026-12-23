// Mostrar já, gravar depois.
//
// Cada ação entra na tela no mesmo quadro do toque (mudancas.dart) e a gravação
// corre aqui, por trás. As regras:
//   * o toque repetido enquanto a mesma ação está gravando não faz nada;
//   * ações diferentes na mesma linha gravam uma de cada vez, em ordem;
//   * falhou, a tela volta ao que era e quem pediu fica sabendo. O que estava na
//     fila atrás dela, na mesma linha, sai junto: contava com o que não houve;
//   * tentar de novo não grava duas vezes: antes de repetir, a operação
//     pergunta ao banco se a primeira tentativa chegou lá.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Escreve no banco e devolve como as linhas ficaram, na ordem em que foram
/// previstas. Nulo quando a previsão já diz tudo.
typedef Gravacao = Future<List<Linha?>?> Function();

class Operacao {
  Operacao(
    this.acao, {
    required List<LinhaMudada> linhas,
    required this.gravar,
    this.jaGravada,
  })  : mudanca = Mudanca(linhas),
        _itens = {for (final l in linhas) ...l.ids};

  /// O que está sendo feito ('situação', 'excluir'): repetir a mesma ação na
  /// mesma linha é o que se ignora.
  final String acao;
  final Mudanca mudanca;
  final Gravacao gravar;

  /// A tentativa que pareceu falhar chegou ao banco? Devolve como ficou, ou
  /// nulo se não chegou. Sem ela, repetir [gravar] precisa ser inofensivo.
  final Gravacao? jaGravada;

  final Set<String> _itens;
  var _tentou = false;

  bool tocaEm(Operacao outra) => _itens.any(outra._itens.contains);
}

class FilaDeOperacoes {
  FilaDeOperacoes({
    Mudancas? mudancas,
    this.espera = const Duration(seconds: 20),
  }) : _mudancas = mudancas ?? Mudancas.instancia;

  static final instancia = FilaDeOperacoes();

  final Mudancas _mudancas;

  /// Depois disto a gravação é dada como perdida. O cliente do Supabase não tem
  /// prazo próprio, e uma linha presa "gravando" não aceitaria mais toque.
  final Duration espera;

  final _noAr = <Operacao, Future<bool>>{};

  Iterable<Operacao> _em(Set<String> itens) =>
      _noAr.keys.where((o) => o._itens.any(itens.contains));

  /// Espera o que estiver gravando nesta linha.
  Future<void> terminar(String id) async {
    await Future.wait([
      for (final o in _em({id})) _noAr[o]!
    ]);
  }

  /// Espera tudo que está gravando. Quem sai da conta passa por aqui: a tela já
  /// disse que estava feito.
  Future<void> esvaziar() async {
    await Future.wait(_noAr.values.toList());
  }

  /// Põe [op] na tela e na fila. Falso quando a mesma ação já está gravando
  /// nesta linha.
  bool enfileirar(Operacao op, {void Function(Object erro)? aoFalhar}) {
    final naFrente = _em(op._itens).toList();
    if (naFrente.any((o) => o.acao == op.acao)) return false;

    final antes = Future.wait([for (final o in naFrente) _noAr[o]!]);
    _mudancas.aplicar(op.mudanca);
    _noAr[op] = antes.then((foram) async {
      if (foram.every((foi) => foi)) return _executar(op, aoFalhar);
      _mudancas.descartar(op.mudanca);
      return false;
    }).whenComplete(() {
      // Sem devolver nada: `remove` devolve este mesmo futuro, e ele acabaria
      // esperando por si.
      _noAr.remove(op);
    });
    return true;
  }

  Future<bool> _executar(
      Operacao op, void Function(Object erro)? aoFalhar) async {
    final repetindo = op._tentou;
    op._tentou = true;
    try {
      final chegou = repetindo ? await _conferir(op) : null;
      _mudancas.confirmar(
          op.mudanca,
          chegou ??
              await telaJaMudou(() => Mudancas.gravando(op.gravar))
                  .timeout(espera));
      return true;
    } catch (e) {
      debugPrint('FilaDeOperacoes: "${op.acao}" não gravou — $e');
      // Sem resposta não é o mesmo que sem gravação: só a recusa do banco é
      // certeza de que nada mudou.
      final chegou = e is PostgrestException ? null : await _conferir(op);
      if (chegou != null) {
        _mudancas.confirmar(op.mudanca, chegou);
        return true;
      }
      _mudancas.descartar(op.mudanca);
      aoFalhar?.call(e);
      return false;
    }
  }

  Future<List<Linha?>?> _conferir(Operacao op) async {
    try {
      return await op.jaGravada?.call().timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }
}
