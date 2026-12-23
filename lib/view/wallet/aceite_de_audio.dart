// O aceite de "Registro por áudio", pedido antes da primeira fala.
//
// Ele já existia em Privacidade e dados, mas o microfone abria sem ele.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/data/repositories/privacy_repository.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';
import 'package:uuid/uuid.dart';

/// Verdadeiro para quem já aceitou, aqui ou em Privacidade e dados, e para quem
/// aceita agora.
Future<bool> pedirAceiteDeAudio() async {
  if (await _jaAceitou()) return true;
  return await Get.dialog<bool>(const _PedidoDeAceite()) ?? false;
}

/// Não deu para saber é o mesmo que não: perguntar de novo não faz mal.
Future<bool> _jaAceitou() async {
  var aceitou = false;
  // Dentro de uma leitura, a resposta vem do que está guardado no aparelho: só
  // a primeira vez espera a rede.
  final leitura = LeituraDeTela(() async {
    aceitou = PrivacyController.valendo(
        await const PrivacyRepository().consentimentos(), 'audio');
  });
  try {
    await leitura.rodar().timeout(const Duration(seconds: 2));
  } catch (e) {
    debugPrint('Aceite de áudio: não deu para ler — $e');
  } finally {
    leitura.encerrar();
  }
  return aceitou;
}

class _PedidoDeAceite extends StatefulWidget {
  const _PedidoDeAceite();

  @override
  State<_PedidoDeAceite> createState() => _PedidoDeAceiteState();
}

class _PedidoDeAceiteState extends State<_PedidoDeAceite> {
  /// Um só por pedido: tentar de novo não registra duas vezes.
  final _id = const Uuid().v4();
  var _gravando = false;
  var _falhou = false;

  /// O microfone só abre com o aceite registrado.
  Future<void> _aceitar() async {
    setState(() {
      _gravando = true;
      _falhou = false;
    });
    try {
      await const PrivacyRepository()
          .aceitar('audio', versaoDosTextos, id: _id)
          .timeout(const Duration(seconds: 15));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Aceite de áudio: não gravou — $e');
      if (!mounted) return;
      setState(() {
        _gravando = false;
        _falhou = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final corDoTexto =
        isDark ? AppColor.textSecondary : const Color(0xFF52525B);
    return AlertDialog(
      backgroundColor: isDark ? AppColor.darkCard : Colors.white,
      scrollable: true,
      title: const Text('Lançar por voz'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(textoDoAceiteDeAudio,
              style: TextStyle(color: corDoTexto, fontSize: 14, height: 1.45)),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Get.to(() => const PoliticaPrivacidadeScreen()),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Ler a política de privacidade'),
          ),
          if (_falhou)
            Semantics(
              liveRegion: true,
              child: const Text(
                'Não deu para registrar o seu aceite. Confira a conexão e '
                'tente de novo.',
                style: TextStyle(
                    color: AppColor.expense, fontSize: 13, height: 1.4),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Agora não', style: TextStyle(color: corDoTexto)),
        ),
        TextButton(
          onPressed: _gravando ? null : _aceitar,
          child: Text(_gravando ? 'Registrando…' : 'Aceitar e falar'),
        ),
      ],
    );
  }
}
