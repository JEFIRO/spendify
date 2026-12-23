// Onde a auditoria encosta no app: o que `main` chama.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../controller/theme_controller.dart';
import 'audit_logger.dart';
import 'evento.dart';
import 'remetente.dart';
import 'telas.dart';

/// Liga a auditoria. Nunca lança nem atrasa a abertura por mais que ler um
/// arquivo pequeno: sem ela o app abre igual.
Future<void> iniciarAuditoria(SupabaseClient banco) async {
  try {
    final base = await getApplicationSupportDirectory();
    final prefs = await SharedPreferences.getInstance();
    await AuditLogger.iniciar(
      raiz: Directory('${base.path}/auditoria'),
      servidor: ServidorSupabase(banco),
      enviarRelato: (relato) =>
          banco.rpc('enviar_relato', params: {'p_relato': relato}),
      uid: banco.auth.currentUser?.id,
      contas: banco.auth.onAuthStateChange.map((e) => e.session?.user.id),
      dadosDaSessao: () => {
        'idioma': PlatformDispatcher.instance.locale.toLanguageTag(),
        'tema': ThemeController.abreNoEscuro(prefs.getBool('isDarkMode'))
            ? 'escuro'
            : 'claro',
      },
    );
    observadorDeTelas.ligar();
  } catch (e) {
    debugPrint('auditoria não ligou: $e');
  }
}

/// Os erros que ninguém tratou. O tratamento de antes continua valendo.
void ouvirErros() {
  final deAntes = FlutterError.onError;
  FlutterError.onError = (detalhes) {
    if (!detalhes.silent) {
      AuditLogger.erro(detalhes.exception, detalhes.stack);
    }
    deAntes?.call(detalhes);
  };
  PlatformDispatcher.instance.onError = (e, pilha) {
    AuditLogger.erro(e, pilha);
    // Falso: o Flutter ainda escreve o erro no console.
    return false;
  };
}

/// O que escapou da zona do app.
void erroDaZona(Object e, StackTrace pilha) {
  AuditLogger.erro(e, pilha, severidade: Severidade.error);
  FlutterError.presentError(FlutterErrorDetails(
      exception: e, stack: pilha, library: 'fora do Flutter'));
}
