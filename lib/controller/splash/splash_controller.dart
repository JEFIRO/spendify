import 'dart:async';
import 'package:get/get.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/recurrence_runner.dart';
import 'package:spendify/widgets/bottom_navigation.dart';

class SplashController extends GetxController {
  Timer? _splashTimer;

  @override
  void onInit() {
    super.onInit();
    _splashTimer = Timer(const Duration(seconds: 2), () => _checkAuthentication());
  }

  @override
  void onClose() {
    _splashTimer?.cancel();
    super.onClose();
  }

  Future<void> _checkAuthentication() async {
    final session = supabaseC.auth.currentSession;

    if (session != null) {
      try {
        final profile = await supabaseC
            .from('user_profiles')
            .select('onboarding_complete, diagnosis_complete')
            .eq('user_id', session.user.id)
            .maybeSingle();

        // Três destinos: quem não fez o onboarding vai para ele; quem fez mas
        // não concluiu o diagnóstico vai para o diagnóstico; o resto vai para casa.
        final fezOnboarding = profile != null && profile['onboarding_complete'] == true;
        final fezDiagnostico = profile != null && profile['diagnosis_complete'] == true;

        if (!fezOnboarding) {
          Get.offAllNamed(Routes.ONBOARDING);
        } else if (!fezDiagnostico) {
          Get.offAllNamed(Routes.DIAGNOSIS);
        } else {
          // Gera as contas fixas do mês antes de abrir a casa, para o
          // contador de "A confirmar" já aparecer certo.
          await RecurrenceRunner.gerarDoMes();
          Get.offAll(const BottomNav());
        }
      } catch (_) {
        // Offline or table error — user is logged in so go home, not onboarding
        Get.offAll(const BottomNav());
      }
    } else {
      Get.offAllNamed(Routes.GETSTARTED);
    }
  }
}
