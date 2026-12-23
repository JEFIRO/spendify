import 'dart:io';

import 'package:flutter/services.dart';

/// Versão do app e modelo do aparelho.
///
/// Nada aqui identifica o aparelho: modelo e versão do Android são iguais em
/// milhões deles. Serial, IMEI, MAC e id de publicidade nunca são lidos.
class Aparelho {
  const Aparelho({
    this.versao = 'desconhecida',
    this.build = '0',
    this.modelo = 'desconhecido',
    this.sistema = 'desconhecido',
  });

  final String versao;
  final String build;
  final String modelo;
  final String sistema;

  static const _canal = MethodChannel('com.devjefiro.financas/aparelho');

  static Future<Aparelho> ler() async {
    try {
      final m = await _canal
          .invokeMapMethod<String, String>('ler')
          .timeout(const Duration(seconds: 2));
      return Aparelho(
        versao: m?['versao'] ?? 'desconhecida',
        build: m?['build'] ?? '0',
        modelo: m?['modelo'] ?? 'desconhecido',
        sistema: m?['sistema'] ?? 'desconhecido',
      );
    } catch (_) {
      // Sem o lado nativo (iOS, testes): vai o que o Dart sabe.
      return Aparelho(sistema: Platform.operatingSystem);
    }
  }
}
