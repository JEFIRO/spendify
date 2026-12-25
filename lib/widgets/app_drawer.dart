// A gaveta: tudo que antes estava espalhado entre a barra inferior e a lista
// do Perfil.
//
// Os atalhos vieram do Perfil porque lá eles só apareciam depois de abrir uma
// tela — um menu escondido dentro de outro. Aqui ficam a um gesto de qualquer
// lugar, agrupados pelo que cada um é: onde se está, o que se lança, o que se
// tem, e as ferramentas do mês.
//
// Nenhuma cor é fixa. A gaveta era #121212 num app claro; agora lê o
// `colorScheme`, e se um dia o tema escuro voltar ela acompanha sozinha.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/identidade.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/view/diagnostico/reportar_problema_screen.dart';
import 'package:spendify/view/finance/pending_screen.dart';
import 'package:spendify/widgets/app_navigation.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final claro = Theme.of(context).brightness == Brightness.light;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Fundo claro pede ícone escuro na barra de status — e o contrário.
      value: claro ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Drawer(
        backgroundColor: cores.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topRight: Radius.circular(AppDimens.radiusXXL),
            bottomRight: Radius.circular(AppDimens.radiusXXL),
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _CabecalhoDaGaveta(),
              // A lista rola: são dezessete destinos, e numa tela pequena com
              // fonte grande do sistema eles não cabem de uma vez.
              Expanded(
                child: ValueListenableBuilder<DestinoApp?>(
                  valueListenable: destinoAtual,
                  builder: (context, atual, _) {
                    return ListView(
                      padding: const EdgeInsets.only(bottom: AppDimens.spaceLG),
                      children: [
                        for (var g = 0; g < gruposDaGaveta.length; g++) ...[
                          if (g > 0)
                            Divider(
                              height: AppDimens.spaceXXL,
                              thickness: 1,
                              indent: AppDimens.spaceXL,
                              endIndent: AppDimens.spaceXL,
                              color: cores.outlineVariant,
                            ),
                          _RotuloDoGrupo(gruposDaGaveta[g].rotulo),
                          for (final destino in gruposDaGaveta[g].destinos)
                            _ItemDaGaveta(
                              destino: destino,
                              selecionado:
                                  destino == (atual ?? DestinoApp.inicio),
                            ),
                        ],
                        Divider(
                          height: AppDimens.spaceXXL,
                          thickness: 1,
                          indent: AppDimens.spaceXL,
                          endIndent: AppDimens.spaceXL,
                          color: cores.outlineVariant,
                        ),
                        const _ReportarProblema(),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nome do app e, quando há sessão, de quem está usando.
class _CabecalhoDaGaveta extends StatelessWidget {
  const _CabecalhoDaGaveta();

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final ctrl =
        Get.isRegistered<HomeController>() ? Get.find<HomeController>() : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimens.spaceXXL,
        AppDimens.spaceXXL,
        AppDimens.spaceXXL,
        AppDimens.spaceLG,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: AppDimens.iconBadgeSize,
            height: AppDimens.iconBadgeSize,
            decoration: BoxDecoration(
              color: AppColor.primary,
              borderRadius: BorderRadius.circular(AppDimens.radiusMD),
            ),
            child: const Center(
              child: PhosphorIcon(
                PhosphorIconsLight.wallet,
                color: Colors.white,
                size: AppDimens.iconMD,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(Identidade.nome, style: AppTypography.heading3(cores.onSurface)),
          if (ctrl != null)
            Obx(() {
              final nome = ctrl.userName.value.trim();
              final email = ctrl.userEmail.value.trim();
              final texto = nome.isNotEmpty
                  ? nome
                  : (email.isNotEmpty ? email : 'Sessão aberta');
              return Padding(
                padding: const EdgeInsets.only(top: AppDimens.spaceXXS),
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(cores.onSurfaceVariant),
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// O rótulo pequeno que nomeia um bloco de destinos.
class _RotuloDoGrupo extends StatelessWidget {
  final String texto;

  const _RotuloDoGrupo(this.texto);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimens.spaceXXL,
        AppDimens.spaceXS,
        AppDimens.spaceXXL,
        AppDimens.spaceSM,
      ),
      child: Text(
        texto,
        style: AppTypography.caption(Theme.of(context).colorScheme.onSurfaceVariant)
            .copyWith(fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _ItemDaGaveta extends StatelessWidget {
  final DestinoApp destino;
  final bool selecionado;

  const _ItemDaGaveta({required this.destino, required this.selecionado});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    // Selecionado fala na voz do roxo; o resto, na do texto. Nada de cinza
    // inventado: os dois saem do tema.
    final corDoTexto =
        selecionado ? cores.onPrimaryContainer : cores.onSurface;
    final corDoIcone =
        selecionado ? cores.onPrimaryContainer : cores.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.spaceMD,
        vertical: AppDimens.spaceXXS,
      ),
      child: Material(
        color: selecionado ? cores.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            aoTocarNoDestino(context, destino);
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                PhosphorIcon(destino.icone,
                    color: corDoIcone, size: AppDimens.iconLG),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    destino.rotulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: corDoTexto,
                      fontSize: 15,
                      fontWeight:
                          selecionado ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (destino == DestinoApp.aConfirmar) const _SeloDePendentes(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Não é um destino: abre por cima de onde o cliente está, para o relato levar
/// a tela em que o problema apareceu.
class _ReportarProblema extends StatelessWidget {
  const _ReportarProblema();

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.spaceMD),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        horizontalTitleGap: 14,
        minLeadingWidth: 0,
        leading: PhosphorIcon(PhosphorIconsLight.bug,
            color: cores.onSurfaceVariant, size: AppDimens.iconLG),
        title: Text('Reportar problema',
            style: TextStyle(color: cores.onSurface, fontSize: 15)),
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pop();
          Get.to(() => const ReportarProblemaScreen());
        },
      ),
    );
  }
}

/// Quantos lançamentos esperam confirmação. O Perfil dizia "Nada esperando"
/// num subtítulo; aqui o item só ganha número quando há algo a fazer — e
/// fica calado quando não há.
class _SeloDePendentes extends StatelessWidget {
  const _SeloDePendentes();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final n = pendingController().quantidade;
      if (n == 0) return const SizedBox.shrink();
      return Container(
        margin: const EdgeInsets.only(left: AppDimens.spaceSM),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: AppColor.warning,
          borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
        ),
        // Tinta escura sobre âmbar: branco sobre #FFB300 não passa de 2:1.
        child: Text(
          '$n',
          style: const TextStyle(
            color: AppColor.lightTextPrimary,
            fontSize: AppDimens.fontSM,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    });
  }
}
