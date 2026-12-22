// A gaveta que recebeu os destinos da barra inferior.
//
// São os mesmos quatro de antes, com os mesmos ícones e as mesmas telas: só
// mudou onde eles moram. O item da tela aberta fica roxo — a mesma cor que
// marcava a aba ativa.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/identidade.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/wallet/entry_list_screen.dart';

/// Um destino da gaveta: o que a barra inferior tinha.
class DestinoDaGaveta {
  final PhosphorIconData icone;
  final String rotulo;

  const DestinoDaGaveta({required this.icone, required this.rotulo});
}

const List<DestinoDaGaveta> destinosDoApp = [
  DestinoDaGaveta(icone: PhosphorIconsLight.house, rotulo: 'Início'),
  DestinoDaGaveta(icone: PhosphorIconsLight.chartBar, rotulo: 'Relatórios'),
  DestinoDaGaveta(icone: PhosphorIconsLight.wallet, rotulo: 'Metas'),
  DestinoDaGaveta(icone: PhosphorIconsLight.user, rotulo: 'Perfil'),
];

class AppDrawer extends StatelessWidget {
  final int atual;
  final ValueChanged<int> aoEscolher;

  const AppDrawer({super.key, required this.atual, required this.aoEscolher});

  static const Color _fundo = Color(0xFF121212);

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: _fundo,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _CabecalhoDaGaveta(),
            const SizedBox(height: 8),
            for (var i = 0; i < destinosDoApp.length; i++)
              _ItemDaGaveta(
                destino: destinosDoApp[i],
                selecionado: i == atual,
                aoTocar: () {
                  HapticFeedback.selectionClick();
                  // Fecha primeiro: a troca de tela acontece com a gaveta já
                  // saindo, e não por baixo dela.
                  Navigator.of(context).pop();
                  aoEscolher(i);
                },
              ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: Color(0x14FFFFFF)),
            const SizedBox(height: 8),
            // As duas listas não são abas: abrem por cima da tela atual e
            // voltam para ela. Por isso ficam abaixo do traço, separadas
            // dos destinos.
            _ItemDaGaveta(
              destino: const DestinoDaGaveta(
                  icone: PhosphorIconsLight.trendUp, rotulo: 'Receitas'),
              selecionado: false,
              aoTocar: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop();
                Get.to(
                    () => const EntryListScreen(tipo: TransactionType.income));
              },
            ),
            _ItemDaGaveta(
              destino: const DestinoDaGaveta(
                  icone: PhosphorIconsLight.trendDown, rotulo: 'Despesas'),
              selecionado: false,
              aoTocar: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop();
                Get.to(
                    () => const EntryListScreen(tipo: TransactionType.expense));
              },
            ),
          ],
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
    final ctrl =
        Get.isRegistered<HomeController>() ? Get.find<HomeController>() : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: AppDimens.iconBadgeSize,
            height: AppDimens.iconBadgeSize,
            decoration: BoxDecoration(
              color: AppColor.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: PhosphorIcon(
                PhosphorIconsLight.wallet,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(Identidade.nome,
              style: AppTypography.heading3(AppColor.textPrimary)),
          if (ctrl != null)
            Obx(() {
              final nome = ctrl.userName.value.trim();
              final email = ctrl.userEmail.value.trim();
              final texto = nome.isNotEmpty
                  ? nome
                  : (email.isNotEmpty ? email : 'Sessão aberta');
              return Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(AppColor.textSecondary),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ItemDaGaveta extends StatelessWidget {
  final DestinoDaGaveta destino;
  final bool selecionado;
  final VoidCallback aoTocar;

  const _ItemDaGaveta({
    required this.destino,
    required this.selecionado,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cor = selecionado ? AppColor.primary : AppColor.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: selecionado ? AppColor.primaryExtraSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                PhosphorIcon(destino.icone, color: cor, size: AppDimens.iconLG),
                const SizedBox(width: 14),
                Text(
                  destino.rotulo,
                  style: TextStyle(
                    color: selecionado ? AppColor.textPrimary : cor,
                    fontSize: 15,
                    fontWeight: selecionado ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
