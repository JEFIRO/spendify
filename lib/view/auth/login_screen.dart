import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:spendify/config/identidade.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/auth_controller/login_controller.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(LoginController());
    final email = TextEditingController();
    final senha = TextEditingController();
    final mostrarSenha = false.obs;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Spacer(flex: 2),

                // Logo
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 130,
                      height: 130,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColor.primary.withValues(alpha: 0.10),
                      ),
                    ),
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColor.primary.withValues(alpha: 0.16),
                      ),
                    ),
                    Image.asset(
                      'assets/app_logo.png',
                      width: 100,
                      height: 100,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                Text(
                  'Bem-vindo ao ${Identidade.nome}',
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Entre para organizar suas finanças',
                  style: TextStyle(color: textMuted, fontSize: 15),
                ),

                const Spacer(flex: 2),

                // E-mail e senha.
                //
                // Vem antes do Google de propósito: quem usa este caminho são
                // as contas criadas por quem administra — o profissional, que
                // não tem um Google do app. Quem é cliente reconhece o botão
                // colorido de longe e desce direto até ele.
                _Campo(
                  controller: email,
                  label: 'E-mail',
                  tipo: TextInputType.emailAddress,
                  cardBg: cardBg,
                  border: border,
                  textPrimary: textPrimary,
                  textMuted: textMuted,
                ),
                const SizedBox(height: 10),
                Obx(() => _Campo(
                      controller: senha,
                      label: 'Senha',
                      oculto: !mostrarSenha.value,
                      cardBg: cardBg,
                      border: border,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      sufixo: GestureDetector(
                        onTap: () => mostrarSenha.toggle(),
                        child: Icon(
                          mostrarSenha.value
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                          color: textMuted,
                        ),
                      ),
                    )),
                const SizedBox(height: 12),
                Obx(() => SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: controller.isPasswordLoading.isTrue
                            ? null
                            : () => controller.signInWithEmail(
                                email.text, senha.text),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColor.primary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: controller.isPasswordLoading.isTrue
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Entrar',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                      ),
                    )),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: Divider(color: border)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('ou',
                          style: TextStyle(color: textMuted, fontSize: 13)),
                    ),
                    Expanded(child: Divider(color: border)),
                  ],
                ),
                const SizedBox(height: 18),

                // Google button
                Obx(() => _SocialButton(
                        onTap: controller.isGoogleLoading.isFalse &&
                                controller.isAppleLoading.isFalse
                            ? controller.signInWithGoogle
                            : null,
                        isLoading: controller.isGoogleLoading.isTrue,
                        label: 'Continuar com Google',
                        icon: _GoogleIcon(),
                        cardBg: cardBg,
                        border: border,
                        textPrimary: textPrimary,
                      )),
                const SizedBox(height: 12),

                // Apple button (iOS only)
                if (Platform.isIOS)
                  Obx(() => _SocialButton(
                        onTap: controller.isGoogleLoading.isFalse &&
                                controller.isAppleLoading.isFalse
                            ? controller.signInWithApple
                            : null,
                        isLoading: controller.isAppleLoading.isTrue,
                        label: 'Continuar com Apple',
                        icon: Icon(
                          Icons.apple,
                          color: textPrimary,
                          size: 22,
                        ),
                        cardBg: cardBg,
                        border: border,
                        textPrimary: textPrimary,
                      )),

                const Spacer(flex: 1),

                Text(
                  'Ao entrar, você concorda com os Termos e a Política de Privacidade.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textMuted, fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool isLoading;
  final String label;
  final Widget icon;
  final Color cardBg;
  final Color border;
  final Color textPrimary;

  const _SocialButton({
    required this.onTap,
    required this.isLoading,
    required this.label,
    required this.icon,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: onTap == null ? 0.5 : 1.0,
        child: Container(
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: isLoading
              ? const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: AppColor.primary,
                      strokeWidth: 2,
                    ),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(width: 22, height: 22, child: icon),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _GoogleIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cutoutColor = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    return CustomPaint(painter: _GooglePainter(cutoutColor: cutoutColor));
  }
}

class _GooglePainter extends CustomPainter {
  final Color cutoutColor;
  const _GooglePainter({required this.cutoutColor});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s / 2;
    final cy = s / 2;
    final r = s / 2;

    final bluePaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.18
      ..strokeCap = StrokeCap.butt;

    final redPaint = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.18
      ..strokeCap = StrokeCap.butt;

    final yellowPaint = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.18
      ..strokeCap = StrokeCap.butt;

    final greenPaint = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.18
      ..strokeCap = StrokeCap.butt;

    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.72);

    canvas.drawArc(rect, -0.52, 1.57, false, bluePaint);
    canvas.drawArc(rect, 1.05, 1.57, false, greenPaint);
    canvas.drawArc(rect, 2.62, 1.57, false, yellowPaint);
    canvas.drawArc(rect, 4.19, 1.57, false, redPaint);

    // Inner cutout circle
    canvas.drawCircle(
      Offset(cx, cy),
      r * 0.42,
      Paint()
        ..color = cutoutColor
        ..style = PaintingStyle.fill,
    );

    // Horizontal bar (right side of G)
    canvas.drawRect(
      Rect.fromLTWH(
          cx, cy - s * 0.09, r * 0.72 - r * 0.42 + s * 0.18 / 2, s * 0.18),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_GooglePainter oldDelegate) =>
      oldDelegate.cutoutColor != cutoutColor;
}


/// Campo de texto da tela de entrada, no mesmo tom dos botões sociais.
class _Campo extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool oculto;
  final TextInputType tipo;
  final Widget? sufixo;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textMuted;

  const _Campo({
    required this.controller,
    required this.label,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
    this.oculto = false,
    this.tipo = TextInputType.text,
    this.sufixo,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder borda(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );

    return TextField(
      controller: controller,
      obscureText: oculto,
      keyboardType: tipo,
      autocorrect: false,
      enableSuggestions: false,
      style: TextStyle(color: textPrimary, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: textMuted, fontSize: 14),
        filled: true,
        fillColor: cardBg,
        suffixIcon: sufixo == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 14),
                child: sufixo,
              ),
        suffixIconConstraints:
            const BoxConstraints(minWidth: 0, minHeight: 0),
        border: borda(border),
        enabledBorder: borda(border),
        focusedBorder: borda(AppColor.primary, 2),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}
