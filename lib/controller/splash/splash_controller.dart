import 'dart:async';
import 'package:get/get.dart';
import 'package:spendify/controller/permanentes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/auto_settle_runner.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/recurrence_runner.dart';
import 'package:spendify/view/diagnostico/termo_do_piloto.dart';
import 'package:spendify/view/professional/professional_home.dart';
import 'package:spendify/widgets/bottom_navigation.dart';

/// Para onde vai quem já tem sessão.
enum _Destino { profissional, onboarding, diagnostico, casa }

class SplashController extends GetxController {
  Timer? _splashTimer;

  /// A vinheta dura dois segundos. O que a abertura precisa saber corre junto
  /// com ela, e não depois.
  final _vinheta = Completer<void>();

  @override
  void onInit() {
    super.onInit();
    _splashTimer = Timer(const Duration(seconds: 2), _vinheta.complete);
    _checkAuthentication();
  }

  @override
  void onClose() {
    _splashTimer?.cancel();
    super.onClose();
  }

  Future<void> _checkAuthentication() async {
    final session = supabaseC.auth.currentSession;
    final destino = session == null ? null : await _destinoDe(session.user.id);
    if (destino == _Destino.casa) _prepararACasa();
    await _vinheta.future;

    // A sessão pode ter sido recusada enquanto a vinheta passava.
    if (destino == null || supabaseC.auth.currentSession == null) {
      Get.offAllNamed(Routes.GETSTARTED);
      return;
    }
    await pedirTermoSePreciso();
    switch (destino) {
      case _Destino.profissional:
        Get.offAll(() => const ProfessionalHome());
      case _Destino.onboarding:
        Get.offAllNamed(Routes.ONBOARDING);
      case _Destino.diagnostico:
        Get.offAllNamed(Routes.DIAGNOSIS);
      case _Destino.casa:
        Get.offAll(const BottomNav());
    }
  }

  Future<_Destino> _destinoDe(String userId) async {
    late _Destino destino;
    final leitura =
        LeituraDeTela(() async => destino = await _perguntar(userId));
    try {
      await leitura.rodar();
      // A resposta guardada basta para quem já terminou o cadastro. Quem não
      // terminou pode ter feito isso em outro aparelho.
      if (destino == _Destino.onboarding || destino == _Destino.diagnostico) {
        destino = await _perguntar(userId);
      }
      return destino;
    } catch (_) {
      // Offline or table error — user is logged in so go home, not onboarding
      return _Destino.casa;
    } finally {
      leitura.encerrar();
    }
  }

  Future<_Destino> _perguntar(String userId) async {
    final (quem, profile) = await (
      supabaseC.from('users').select('role').eq('id', userId).maybeSingle(),
      supabaseC
          .from('user_profiles')
          .select('onboarding_complete, diagnosis_complete')
          .eq('user_id', userId)
          .maybeSingle(),
    ).wait;

    // Profissional não tem onboarding nem diagnóstico: ele não lança
    // dinheiro, revisa o de outros. Mandá-lo para o fluxo do cliente
    // faria o app pedir a renda dele.
    if (quem != null && quem['role'] == 'professional') {
      return _Destino.profissional;
    }

    // Três destinos: quem não fez o onboarding vai para ele; quem fez mas
    // não concluiu o diagnóstico vai para o diagnóstico; o resto vai para casa.
    if (profile == null || profile['onboarding_complete'] != true) {
      return _Destino.onboarding;
    }
    return profile['diagnosis_complete'] == true
        ? _Destino.casa
        : _Destino.diagnostico;
  }

  /// A casa abre já com o que dá para fazer enquanto a vinheta passa. O que não
  /// couber nela não segura a abertura: ao gravar, refaz quem o mostra.
  void _prepararACasa() {
    lerOInicio();
    unawaited(_porOMesEmDia());
  }

  Future<void> _porOMesEmDia() async {
    // Gera as contas fixas do mês, para o contador de "A confirmar" já aparecer
    // certo.
    await RecurrenceRunner.gerarDoMes();
    // E efetiva o que está marcado para se efetivar sozinho, antes de a home
    // somar o mês.
    await AutoSettleRunner.rodar();
  }
}
