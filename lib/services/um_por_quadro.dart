// O que pode esperar um instante, um por quadro.
//
// Trocar de mês ou lançar algo refaz o app inteiro. Tudo no mesmo quadro dava
// 200 ms parados no aparelho de entrada; espalhado, cada parte cabe no seu, e a
// que o cliente tocou sai primeiro.

import 'package:flutter/scheduler.dart';

abstract final class UmPorQuadro {
  static final _fila = <void Function()>{};
  static var _agendado = false;

  /// Põe [fazer] no fim da fila. Quem já está nela não entra duas vezes: faz uma
  /// vez só, com o que houver de mais novo.
  static void entrar(void Function() fazer) {
    _fila.add(fazer);
    _agendar();
  }

  static void sair(void Function() fazer) => _fila.remove(fazer);

  static void _agendar() {
    if (_agendado || _fila.isEmpty) return;
    _agendado = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _agendado = false;
        if (_fila.isEmpty) return;
        final fazer = _fila.first;
        _fila.remove(fazer);
        // Antes de fazer: se falhar, a fila não para.
        _agendar();
        fazer();
      })
      ..scheduleFrame();
  }
}
