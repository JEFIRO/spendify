// Peças compartilhadas pelas telas financeiras (contas, cartões, faturas).
//
// Existe para que conta e cartão tenham o mesmo campo, o mesmo card e o
// mesmo formulário em folha — e não três variações que vão divergindo.
//
// Toda medida aqui vem de AppDimens e todo texto de AppTypography: a escala
// é a lei registrada em DESIGN.md. Valor numérico cru neste arquivo é desvio.

import 'package:flutter/material.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';

class FinCores {
  final bool isDark;
  const FinCores(this.isDark);

  Color get fundo => isDark ? AppColor.darkBg : AppColor.lightBg;
  Color get card => isDark ? AppColor.darkCard : AppColor.lightCard;
  Color get elevado => isDark ? AppColor.darkElevated : AppColor.lightSurface;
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

  /// Quantas linhas o campo mostra. Mais de uma vira campo de texto corrido,
  /// para anotação e para o que o profissional pede ao cliente — ali ele
  /// escreve frases, não um valor.
  final int linhas;

  const FinCampo({
    super.key,
    required this.controller,
    required this.label,
    required this.cores,
    this.prefixo,
    this.tipo = TextInputType.text,
    this.linhas = 1,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder borda(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusMD),
          borderSide: BorderSide(color: c, width: w),
        );

    // Campo com prefixo é campo de dinheiro: algarismo tabular, para a coluna
    // de reais não tremer a cada dígito digitado.
    final estiloValor = prefixo != null
        ? AppTypography.amountSmall(cores.texto)
        : AppTypography.bodyLarge(cores.texto);

    return TextField(
      controller: controller,
      keyboardType: linhas > 1 ? TextInputType.multiline : tipo,
      maxLines: linhas,
      style: estiloValor,
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: linhas > 1,
        prefixText: prefixo,
        labelStyle: AppTypography.caption(cores.apagado),
        prefixStyle: AppTypography.amountSmall(cores.texto),
        filled: true,
        fillColor: cores.card,
        border: borda(cores.borda),
        enabledBorder: borda(cores.borda),
        focusedBorder: borda(AppColor.primary, 2),
        contentPadding: AppDimens.inputPadding,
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

  /// O que falta preencher, ou nulo quando está tudo certo. Com algo faltando
  /// a folha fica aberta e mostra o recado.
  String? Function()? validar,
}) {
  final falta = ValueNotifier<String?>(null);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cores.elevado,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppDimens.radiusXXL),
      ),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        left: AppDimens.spaceXXL,
        right: AppDimens.spaceXXL,
        top: AppDimens.spaceXL,
        bottom: MediaQuery.of(ctx).viewInsets.bottom + AppDimens.spaceXXL,
      ),
      // Rola, e nunca passa de 85% da tela.
      //
      // Sem isso, com o teclado aberto a Column crescia para fora da área
      // visível e levava o botão de confirmar junto: o cliente tocava onde
      // o botão deveria estar, a folha fechava e nada acontecia — sem erro,
      // porque nada chegava a ser chamado. Aconteceu de verdade, testando
      // o registro de parcela de dívida no aparelho.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.heading2(cores.texto)),
              const SizedBox(height: AppDimens.spaceLG),
              ...campos,
              const SizedBox(height: AppDimens.spaceXL),
              ValueListenableBuilder<String?>(
                valueListenable: falta,
                builder: (_, texto, __) => texto == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppDimens.spaceMD),
                        child: Text(
                          texto,
                          style: AppTypography.bodyLarge(AppColor.expense),
                        ),
                      ),
              ),
              // Sem style local: forma, altura, raio e rótulo vêm do
              // elevatedButtonTheme, que já é o botão primário do sistema.
              ElevatedButton(
                onPressed: () {
                  // O segundo toque chega com a folha já saindo.
                  if (ModalRoute.isCurrentOf(ctx) == false) return;
                  falta.value = validar?.call();
                  if (falta.value != null) return;
                  onConfirmar();
                  Navigator.of(ctx).pop();
                },
                child: Text(rotuloBotao),
              ),
            ],
          ),
        ),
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
          Text(
            emoji,
            style: const TextStyle(fontSize: AppDimens.iconXXL),
          ),
          const SizedBox(height: AppDimens.spaceMD),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: AppTypography.body(cores.apagado),
          ),
        ],
      ),
    );
  }
}

/// Cartão de vazio que ainda assim recarrega quando se puxa.
///
/// Existe porque a versão ingênua — `if (lista.isEmpty) return
/// FinCartaoVazio(...)` antes do RefreshIndicator — cria uma tela que não tem
/// como sair do vazio: puxar não faz nada, porque o RefreshIndicator ficou no
/// outro ramo do if, e um Container não rola. Justamente a tela que precisa
/// recarregar é a que não recarrega, porque o cliente a abre esperando algo
/// que ainda não chegou.
///
/// O ListView com AlwaysScrollableScrollPhysics é o que permite o gesto numa
/// tela que não tem conteúdo suficiente para rolar.
class FinVazioPuxavel extends StatelessWidget {
  final String emoji;
  final String texto;
  final FinCores cores;
  final Future<void> Function() aoPuxar;

  const FinVazioPuxavel({
    super.key,
    required this.emoji,
    required this.texto,
    required this.cores,
    required this.aoPuxar,
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: aoPuxar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.18),
            FinCartaoVazio(emoji: emoji, texto: texto, cores: cores),
          ],
        ),
      );
}
