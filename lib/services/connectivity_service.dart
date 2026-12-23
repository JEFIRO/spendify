import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/services/cache_de_leitura.dart';

class ConnectivityService extends GetxService {
  final isOnline = true.obs;
  StreamSubscription? _sub;
  Timer? _revalidacao;
  AppLifecycleListener? _ciclo;
  bool _avisando = false;

  /// Enquanto estiver fora do ar, pergunta de novo nesse intervalo.
  ///
  /// O evento do sistema só chega quando a rede muda de estado. Se o wi-fi
  /// nunca caiu — o que falhou foi uma consulta de DNS no arranque — esse
  /// evento não vem nunca, e sem isto o aviso ficava na tela o dia inteiro.
  static const _deQuantoEmQuanto = Duration(seconds: 8);

  @override
  void onInit() {
    super.onInit();
    _checkNow();
    _sub = Connectivity().onConnectivityChanged.listen((_) => _checkNow());
    // Voltar para o app é o momento em que o cliente mais repara no aviso.
    _ciclo = AppLifecycleListener(onResume: _checkNow);
  }

  @override
  void onClose() {
    _sub?.cancel();
    _revalidacao?.cancel();
    _ciclo?.dispose();
    super.onClose();
  }

  Future<void> _checkNow() async {
    final result = await Connectivity().checkConnectivity();
    if (result.contains(ConnectivityResult.none)) {
      _setOffline();
      return;
    }
    _setOnline(await _temSaida());
  }

  /// Uma consulta que falha não prova que não há internet.
  ///
  /// No arranque a rede do aparelho ainda está subindo, e o DNS costuma
  /// falhar na primeira tentativa. Declarar o cliente offline por causa
  /// disso foi o que pôs um aviso falso na frente da tela.
  Future<bool> _temSaida() async {
    for (final host in const ['google.com', 'cloudflare.com']) {
      try {
        final r = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 4));
        if (r.isNotEmpty) return true;
      } catch (_) {
        // Tenta o próximo.
      }
    }
    return false;
  }

  void _setOnline(bool online) {
    final estavaFora = !isOnline.value;
    isOnline.value = online;

    if (!online) {
      // O aviso aparece uma vez por queda, não a cada nova pergunta.
      if (!estavaFora) _showBanner();
      _avisando = true;
      _revalidacao ??= Timer.periodic(_deQuantoEmQuanto, (_) => _checkNow());
      return;
    }

    _revalidacao?.cancel();
    _revalidacao = null;
    if (estavaFora || _avisando) {
      _avisando = false;
      Get.closeCurrentSnackbar();
      _showReconnected();
      CacheDeLeitura.atual?.aRedeVoltou();
    }
  }

  void _setOffline() => _setOnline(false);

  static void _showBanner() {
    final isDark = Get.isDarkMode;
    final bg = isDark ? AppColor.darkCard : Colors.white;
    final textColor = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final mutedColor =
        isDark ? AppColor.textSecondary : const Color(0xFF71717A);

    Get.closeCurrentSnackbar();
    Get.snackbar(
      '',
      '',
      titleText: Row(
        children: [
          const PhosphorIcon(PhosphorIconsLight.wifiX,
              color: AppColor.expense, size: 16),
          const SizedBox(width: 8),
          Text(
            'Sem conexão com a internet',
            style: TextStyle(
                color: textColor, fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ],
      ),
      messageText: Text(
        'Verifique sua conexão e tente de novo.',
        style: TextStyle(color: mutedColor, fontSize: 12),
      ),
      backgroundColor: bg,
      colorText: textColor,
      snackPosition: SnackPosition.TOP,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      borderRadius: 14,
      boxShadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
      // Sai sozinho, mesmo com a queda durando: ele cobre o topo da tela, onde
      // ficam Salvar, voltar e a gaveta. Se algo não gravar por falta de rede,
      // quem avisa e oferece tentar de novo é a própria ação.
      duration: const Duration(seconds: 4),
      isDismissible: true,
      dismissDirection: DismissDirection.horizontal,
      icon: const SizedBox.shrink(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  static void _showReconnected() {
    final isDark = Get.isDarkMode;
    final bg = isDark ? AppColor.darkCard : Colors.white;
    final textColor = isDark ? AppColor.textPrimary : const Color(0xFF09090B);

    Get.snackbar(
      '',
      '',
      titleText: Row(
        children: [
          const PhosphorIcon(PhosphorIconsLight.wifiHigh,
              color: AppColor.income, size: 16),
          const SizedBox(width: 8),
          Text(
            'Conexão restabelecida',
            style: TextStyle(
                color: textColor, fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ],
      ),
      messageText: const SizedBox.shrink(),
      backgroundColor: bg,
      snackPosition: SnackPosition.TOP,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      borderRadius: 14,
      boxShadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
      duration: const Duration(seconds: 2),
      icon: const SizedBox.shrink(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  /// Call this before any Supabase operation to check if online.
  /// Returns true if online, shows banner + returns false if not.
  static bool requireInternet() {
    final svc = Get.find<ConnectivityService>();
    if (!svc.isOnline.value) {
      _showBanner();
      return false;
    }
    return true;
  }
}
