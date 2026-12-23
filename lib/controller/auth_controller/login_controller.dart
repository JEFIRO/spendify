import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart' as dotenv;
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/view/diagnostico/termo_do_piloto.dart';
import 'package:spendify/view/professional/professional_home.dart';
import 'package:spendify/widgets/bottom_navigation.dart';

import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginController extends GetxController {
  RxBool isGoogleLoading = false.obs;
  RxBool isAppleLoading = false.obs;
  RxBool isPasswordLoading = false.obs;

  /// Entrada por e-mail e senha.
  ///
  /// Sem isto, **o profissional não tem como entrar no app**: a conta dele é
  /// criada por quem administra, não por um Google pessoal, e a tela só
  /// oferecia os provedores sociais. O painel profissional inteiro ficava
  /// inalcançável pela interface — existia no banco e não existia para
  /// ninguém.
  Future<void> signInWithEmail(String email, String senha) =>
      audited('entrar_com_email', () async {
    if (email.trim().isEmpty || senha.isEmpty) {
      CustomToast.errorToast('Faltou algo', 'Preencha e-mail e senha.');
      return;
    }
    isPasswordLoading.value = true;
    try {
      await supabaseC.auth.signInWithPassword(
        email: email.trim(),
        password: senha,
      );
      await _navigateAfterAuth();
    } on AuthException catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('LoginController.signInWithEmail: ${e.message}');
      CustomToast.errorToast(
        'Não entrou',
        e.message.contains('Invalid login credentials')
            ? 'E-mail ou senha não conferem.'
            : e.message,
      );
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('LoginController.signInWithEmail: $e');
      CustomToast.errorToast('Não entrou', 'Tente de novo em instantes.');
    } finally {
      isPasswordLoading.value = false;
    }
  });

  Future<void> signInWithGoogle() => audited('entrar_com_google', () async {
    isGoogleLoading.value = true;
    try {
      final serverClientId = dotenv.dotenv.env['GOOGLE_SERVER_CLIENT_ID'];
      if (serverClientId == null || serverClientId.isEmpty) {
        throw Exception(
          'GOOGLE_SERVER_CLIENT_ID ausente no .env — '
          'veja docs/CONFIG_GOOGLE_AUTH.md',
        );
      }
      final GoogleSignIn googleSignIn = GoogleSignIn(
        serverClientId: serverClientId,
      );
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        isGoogleLoading.value = false;
        return;
      }
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;

      if (idToken == null) throw Exception('O Google não devolveu o token');

      await supabaseC.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      isGoogleLoading.value = false;
      await _navigateAfterAuth();
    } catch (e) {
      AuditLogger.marcarFalha(e);
      isGoogleLoading.value = false;
      CustomToast.errorToast('Falha ao entrar', e.toString());
    }
  });

  Future<void> signInWithApple() => audited('entrar_com_apple', () async {
    isAppleLoading.value = true;
    try {
      final rawNonce = _generateNonce();
      final hashedNonce = _sha256ofString(rawNonce);

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );

      final idToken = credential.identityToken;
      if (idToken == null) throw Exception('A Apple não devolveu o token');

      await supabaseC.auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: idToken,
        nonce: rawNonce,
      );

      isAppleLoading.value = false;
      await _navigateAfterAuth();
    } catch (e) {
      AuditLogger.marcarFalha(e);
      isAppleLoading.value = false;
      if (e is SignInWithAppleAuthorizationException &&
          e.code == AuthorizationErrorCode.canceled) {
        return;
      }
      CustomToast.errorToast('Falha ao entrar', e.toString());
    }
  });

  Future<void> _navigateAfterAuth() async {
    final user = supabaseC.auth.currentUser;
    if (user == null) return;
    final userId = user.id;
    await pedirTermoSePreciso();

    // As duas perguntas saem juntas: nenhuma depende da resposta da outra.
    final (quem, profile) = await (
      _linhaDe('users', 'role', 'id', userId),
      _linhaDe('user_profiles', 'onboarding_complete, diagnosis_complete',
          'user_id', userId),
    ).wait;

    // Profissional vai direto ao painel dele.
    //
    // Esta checagem é irmã da do splash, e as duas precisam existir: o splash
    // cobre quem reabre o app já logado, esta cobre quem acabou de entrar.
    // Sem ela, o profissional caía no onboarding logo após o login e só
    // chegava ao painel se fechasse e abrisse o app — pedindo, no caminho, a
    // renda de alguém que não lança dinheiro nenhum.
    if (quem != null && quem['role'] == 'professional') {
      Get.offAll(() => const ProfessionalHome());
      return;
    }

    // Ensure user row exists in public.users (stores name, email, balance).
    // ignoreDuplicates keeps existing balance untouched for returning users.
    if (quem == null) {
      try {
        await supabaseC.from('users').upsert(
          {
            'id': userId,
            'email': user.email ?? '',
            'name': user.userMetadata?['full_name'] ??
                user.userMetadata?['name'] ??
                '',
            'url': user.userMetadata?['avatar_url'] ?? '',
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        );
      } catch (e) {
        debugPrint('LoginController: users upsert failed — $e');
      }
    }

    // Três destinos: quem não fez o onboarding vai para ele; quem fez mas
    // não concluiu o diagnóstico vai para o diagnóstico; o resto vai para casa.
    final fezOnboarding =
        profile != null && profile['onboarding_complete'] == true;
    final fezDiagnostico =
        profile != null && profile['diagnosis_complete'] == true;

    if (!fezOnboarding) {
      Get.offAllNamed(Routes.ONBOARDING);
    } else if (!fezDiagnostico) {
      Get.offAllNamed(Routes.DIAGNOSIS);
    } else {
      Get.offAll(const BottomNav());
    }
  }

  /// A linha do cliente em [tabela]; nula se ela não existe ou não deu para ler.
  Future<Map<String, dynamic>?> _linhaDe(
      String tabela, String colunas, String chave, String userId) async {
    try {
      return await supabaseC
          .from(tabela)
          .select(colunas)
          .eq(chave, userId)
          .maybeSingle();
    } catch (e) {
      debugPrint('LoginController: leitura de $tabela falhou — $e');
      return null;
    }
  }

  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)])
        .join();
  }

  String _sha256ofString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }
}
