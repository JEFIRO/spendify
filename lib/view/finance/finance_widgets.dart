// Peças compartilhadas pelas telas financeiras (contas, cartões, faturas).
//
// Existe para que conta e cartão tenham o mesmo campo, o mesmo card e o
// mesmo formulário em folha — e não três variações que vão divergindo.

import 'package:flutter/material.dart';
import 'package:spendify/config/app_color.dart';

class FinCores {
  final bool isDark;
  const FinCores(this.isDark);

  Color get fundo => isDark ? AppColor.darkBg : AppColor.lightBg;
  Color get card => isDark ? AppColor.darkCard : AppColor.lightCard;
  Color get elevado => isDark ? AppColor.darkElevated : Colors.white;
  Color get borda => isDark ? AppColor.darkBorder : AppColor.lightBorder;
  Color get texto => isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
  Color get apagado =>
      isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
}

class FinCampo extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? prefixo;
  final TextInputType tipo;
  final FinCores cores;

  const FinCampo({
    super.key,
    required this.controller,
    required this.label,
    required this.cores,
    this.prefixo,
    this.tipo = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder borda(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );

    return TextField(
      controller: controller,
      keyboardType: tipo,
      style: TextStyle(
        color: cores.texto,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefixo,
        labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
        prefixStyle: TextStyle(
          color: cores.texto,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        filled: true,
        fillColor: cores.card,
        border: borda(cores.borda),
        enabledBorder: borda(cores.borda),
        focusedBorder: borda(AppColor.primary, 1.6),
      ),
    );
  }
}

/// Folha de formulário com título, campos e um botão de confirmar.
Future<void> abrirFolha(
  BuildContext context, {
  required String titulo,
  required FinCores cores,
  required List<Widget> campos,
  required String rotuloBotao,
  required VoidCallback onConfirmar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cores.elevado,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 20,
        bottom: MediaQuery.of(ctx).viewInsets.bottom + 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: cores.texto,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 18),
          ...campos,
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                onConfirmar();
                Navigator.of(ctx).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.primary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                rotuloBotao,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Aceita "3.500,00" e "3500.00" — o teclado do cliente não é previsível.
double parseValorBr(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return 0;
  final ultimaVirgula = s.lastIndexOf(',');
  final ultimoPonto = s.lastIndexOf('.');
  if (ultimaVirgula > ultimoPonto) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (ultimoPonto > ultimaVirgula) {
    s = s.replaceAll(',', '');
  }
  return double.tryParse(s) ?? 0;
}

class FinCartaoVazio extends StatelessWidget {
  final String emoji;
  final String texto;
  final FinCores cores;
  const FinCartaoVazio({
    super.key,
    required this.emoji,
    required this.texto,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 38)),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}
