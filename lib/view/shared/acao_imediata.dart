// O lado visível de uma ação que não espera a rede: a tela muda no mesmo quadro
// do toque, a SnackBar oferece "Desfazer" enquanto dá tempo e, se a gravação
// falhar, a tela já voltou ao que era e o aviso oferece "Tentar novamente".
//
// O aviso da falha não some sozinho nem é atropelado por outro: um lançamento
// novo que não gravou só existe ali.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tempo para desistir. A SnackBar com botão, por padrão, fica na tela até
/// alguém fechá-la; aqui ela sai sozinha.
const _tempoDeDesfazer = Duration(seconds: 5);

/// O botão da SnackBar: o que diz e o que faz.
typedef Botao = (String rotulo, VoidCallback aoTocar);

/// Mostra [operacao] já, grava por trás e avisa.
///
/// Falso quando a mesma ação ainda está gravando nesta linha: o toque repetido
/// não faz nada. [desfazer] só é chamada se o cliente tocar em "Desfazer"; com
/// [botao], é ele que aparece no lugar.
bool agirNaHora(
  BuildContext context, {
  required Operacao operacao,
  required String falhou,
  String? feito,
  Operacao Function()? desfazer,
  Botao? botao,
  Color? cor,
}) =>
    _Aviso(ScaffoldMessenger.of(context), cor).enviar(operacao,
        feito: feito, falhou: falhou, desfazer: desfazer, botao: botao);

/// O caso comum: [linhas] diz como os lançamentos ficam, e é isso que vai ao
/// banco. O "Desfazer" é o mesmo caminho ao contrário.
///
/// [gravar] é para quem escreve algo além das linhas. Se esse algo não volta
/// junto com elas, [comDesfazer] é falso.
bool mudarNaHora(
  BuildContext context,
  String acao,
  List<LinhaMudada> linhas, {
  required String falhou,
  String? feito,
  Gravacao? gravar,
  bool comDesfazer = true,
  Botao? botao,
  Color? cor,
}) {
  final op = _mudar(acao, linhas, gravar);
  return agirNaHora(
    context,
    operacao: op,
    feito: feito,
    falhou: falhou,
    botao: botao,
    cor: cor,
    desfazer: comDesfazer
        ? () => _desfazer([for (final l in op.mudanca.linhas) l.inversa])
        : null,
  );
}

Operacao _mudar(String acao, List<LinhaMudada> linhas, [Gravacao? gravar]) =>
    Operacao(
      acao,
      linhas: linhas,
      gravar: gravar ?? () => TransactionRepository().gravar(linhas),
    );

Operacao _desfazer(List<LinhaMudada> linhas) => _mudar('desfazer', linhas,
    () => TransactionRepository().gravar(linhas, desfazer: true));

/// O mesmo aviso de falha para o que não é lançamento: uma conta, uma meta.
void avisarFalha(Object erro, String falhou, {required VoidCallback repetir}) {
  final barra = scaffoldMessengerKey.currentState;
  if (barra != null) _Aviso(barra, null)._naoGravou(erro, falhou, repetir);
}

/// O que não gravou e espera o cliente decidir.
final _falhas = <({Operacao? op, String aviso, VoidCallback repetir})>[];

/// Ao sair da conta: o que era de um cliente não é repetido por outro.
void esquecerFalhas() => _falhas.clear();

class _Aviso {
  _Aviso(this._barra, this._cor);

  final ScaffoldMessengerState _barra;
  final Color? _cor;

  /// O último aviso posto daqui: só ele pode chamar o próximo.
  static var _ultimo = 0;

  bool enviar(
    Operacao op, {
    required String falhou,
    String? feito,
    Operacao Function()? desfazer,
    Botao? botao,
  }) {
    var desfeita = false;
    final foi = FilaDeOperacoes.instancia.enfileirar(op, aoFalhar: (erro) {
      // Quem já desfez não precisa saber que nem chegou a gravar.
      if (desfeita) return;
      _naoGravou(
        erro,
        falhou,
        () => enviar(op,
            falhou: falhou, feito: feito, desfazer: desfazer, botao: botao),
        op: op,
      );
    });
    if (!foi) return false;
    // Quem mexeu de novo na linha já decidiu por ela.
    _falhas.removeWhere((f) => f.op?.tocaEm(op) ?? false);

    HapticFeedback.lightImpact();
    if (feito != null) {
      final (rotulo, aoTocar) = botao ??
          (
            desfazer == null ? null : 'Desfazer',
            () {
              desfeita = true;
              enviar(desfazer!(), falhou: 'Não deu para desfazer.');
            },
          );
      _mostrar(feito, acao: rotulo, aoTocar: aoTocar);
    }
    return true;
  }

  void _naoGravou(Object erro, String aviso, VoidCallback repetir,
      {Operacao? op}) {
    // O que o banco recusou por regra ele recusa de novo.
    if (_motivo(erro) case final motivo?) return _mostrar(motivo);
    _falhas.add((op: op, aviso: aviso, repetir: repetir));
    _mostrarFalhas();
  }

  /// Um aviso só, com um botão que repete tudo o que falhou.
  void _mostrarFalhas({bool naFila = false}) {
    if (_falhas.isEmpty) return;
    _mostrar(
      _falhas.length == 1
          ? _falhas.single.aviso
          : '${_falhas.length} mudanças não foram gravadas. '
              'Confira a conexão.',
      acao: 'Tentar novamente',
      aoTocar: () {
        final todas = [..._falhas];
        _falhas.clear();
        for (final f in todas) {
          f.repetir();
        }
      },
      ateDecidir: true,
      naFila: naFila,
    );
  }

  void _mostrar(
    String texto, {
    String? acao,
    VoidCallback? aoTocar,
    bool ateDecidir = false,
    bool naFila = false,
  }) {
    if (!_barra.mounted) return;
    final este = ++_ultimo;
    if (!naFila) _barra.clearSnackBars();
    final aviso = _barra.showSnackBar(SnackBar(
      content: Text(texto),
      duration: _tempoDeDesfazer,
      persist: ateDecidir,
      showCloseIcon: ateDecidir,
      behavior: SnackBarBehavior.floating,
      action: acao == null
          ? null
          : SnackBarAction(label: acao, textColor: _cor, onPressed: aoTocar!),
    ));
    aviso.closed.then((porque) {
      if (ateDecidir &&
          const {SnackBarClosedReason.dismiss, SnackBarClosedReason.swipe}
              .contains(porque)) {
        _falhas.clear();
      }
      // Se outro aviso passou na frente, o da falha volta depois dele.
      if (este == _ultimo) _mostrarFalhas(naFila: true);
    });
  }

  /// O recado do próprio banco, quando ele recusou por uma regra que o cliente
  /// entende: mês fechado, fatura já paga.
  static String? _motivo(Object erro) => switch (erro) {
        PostgrestException(code: 'P0001', :final message) => message,
        // O mesmo código serve à regra escrita por nós e à restrição da tabela,
        // que o Postgres recusa em inglês e com nome de coluna.
        PostgrestException(code: '23514', :final message)
            when !message.contains('check constraint') =>
          message,
        _ => null,
      };
}
