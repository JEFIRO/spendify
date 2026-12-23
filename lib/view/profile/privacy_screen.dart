import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/services/sair_da_conta.dart';
import 'package:spendify/view/diagnostico/diagnostico_na_privacidade.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// Privacidade e dados — a seção 10 do PRD, em uma tela.
///
/// A ordem dos blocos é deliberada: primeiro o que o cliente concedeu, depois
/// o que ele pode levar embora, e por último o que apaga tudo. Colocar a
/// exclusão no fim não é esconder — é a ordem em que a pessoa pensa. Quem
/// chega aqui querendo sair encontra; quem chega conferindo o que aceitou não
/// topa com um botão vermelho de cara.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(PrivacyController());
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Privacidade e dados',
            style: TextStyle(
                color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 110, linhas: 4, altura: 84);
        }

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              _Secao('O que você aceitou', textMuted),
              _Consentimento(
                ctrl: ctrl,
                tipo: 'privacidade',
                titulo: 'Política de privacidade',
                descricao:
                    'Como seus dados são guardados, por quanto tempo e quem pode vê-los.',
                aoLer: () => Get.to(() => const PoliticaPrivacidadeScreen()),
                textPrimary: textPrimary,
                textMuted: textMuted,
                divColor: divColor,
              ),
              _Consentimento(
                ctrl: ctrl,
                tipo: 'uso_profissional',
                titulo: 'Acompanhamento profissional',
                descricao:
                    'Autoriza o profissional vinculado a ver suas movimentações para revisar o mês.',
                textPrimary: textPrimary,
                textMuted: textMuted,
                divColor: divColor,
              ),
              _Consentimento(
                ctrl: ctrl,
                tipo: 'audio',
                titulo: 'Registro por áudio',
                descricao:
                    'O serviço de voz do celular transforma sua fala em texto e pode enviar o áudio pela internet para isso. O app não guarda o áudio.',
                textPrimary: textPrimary,
                textMuted: textMuted,
                divColor: divColor,
              ),

              const SizedBox(height: 28),
              _Secao('Diagnóstico do piloto', textMuted),
              const DiagnosticoNaPrivacidade(),

              const SizedBox(height: 28),
              _Secao('Seus dados', textMuted),
              _Linha(
                icon: PhosphorIconsLight.downloadSimple,
                label: 'Exportar meus dados',
                subtitle:
                    'Tudo o que o app tem sobre você, em JSON e em planilha. O '
                    'diagnóstico tem uma exportação própria, acima.',
                textPrimary: textPrimary,
                textMuted: textMuted,
                divColor: divColor,
                trailing: ctrl.exportando.value
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(PhosphorIconsLight.caretRight,
                        size: 16, color: textMuted),
                onTap: ctrl.exportando.value ? null : ctrl.exportarMeusDados,
              ),

              const SizedBox(height: 28),
              _Secao('Encerrar', textMuted),
              _Linha(
                icon: PhosphorIconsLight.trash,
                label: 'Excluir conta e dados',
                subtitle: 'Apaga tudo. Não tem como desfazer.',
                textPrimary: AppColor.expense,
                textMuted: textMuted,
                divColor: divColor,
                iconColor: AppColor.expense,
                trailing: Icon(PhosphorIconsLight.caretRight,
                    size: 16, color: textMuted),
                onTap: () => _confirmarExclusao(context, ctrl, isDark),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Text(
                  'Antes de excluir, vale exportar seus dados: depois da '
                  'exclusão não há cópia para recuperar.',
                  style: TextStyle(
                      color: textMuted, fontSize: 12, height: 1.45),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Future<void> _confirmarExclusao(
      BuildContext context, PrivacyController ctrl, bool isDark) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoDeExclusao(isDark: isDark),
    );
    if (ok != true) return;

    final r = await ctrl.excluirConta();
    if (r == null) return;

    // Só trocar de tela deixava o aparelho logado numa conta que não existe
    // mais: ao reabrir, o app entrava nela.
    await sairDaConta();
    CustomToast.successToast('Conta excluída', 'Seus dados foram apagados.');
  }
}

/// A confirmação pede para digitar EXCLUIR.
///
/// Um "tem certeza?" com dois botões é descartado no reflexo; digitar uma
/// palavra obriga a ler. Para uma ação sem volta, o atrito é a função.
///
/// O campo de texto é do diálogo, e não de quem o abre: `showDialog` responde
/// antes de a caixa terminar de sair da tela, e descartar o campo ali o tirava
/// de um widget ainda visível.
class _DialogoDeExclusao extends StatefulWidget {
  final bool isDark;
  const _DialogoDeExclusao({required this.isDark});

  @override
  State<_DialogoDeExclusao> createState() => _DialogoDeExclusaoState();
}

class _DialogoDeExclusaoState extends State<_DialogoDeExclusao> {
  final _campo = TextEditingController();

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: widget.isDark ? AppColor.darkCard : Colors.white,
      title: const Text('Excluir conta e dados'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'Isso apaga suas movimentações, contas, cartões, dívidas e '
              'fechamentos. Não há como desfazer, e o suporte não consegue '
              'recuperar.'),
          const SizedBox(height: 16),
          const Text('Para confirmar, escreva EXCLUIR:'),
          const SizedBox(height: 8),
          TextField(
            controller: _campo,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                border: OutlineInputBorder(), isDense: true),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _campo,
          builder: (_, valor, __) {
            final pode = valor.text.trim().toUpperCase() == 'EXCLUIR';
            return TextButton(
              onPressed: pode ? () => Navigator.pop(context, true) : null,
              child: Text('Excluir',
                  style: TextStyle(color: pode ? AppColor.expense : null)),
            );
          },
        ),
      ],
    );
  }
}

class _Secao extends StatelessWidget {
  final String texto;
  final Color cor;
  const _Secao(this.texto, this.cor);

  @override
  Widget build(BuildContext context) => Padding(
        // Mais espaço acima que abaixo: o título pertence ao que vem depois.
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Text(texto.toUpperCase(),
            style: TextStyle(
                color: cor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6)),
      );
}

class _Consentimento extends StatelessWidget {
  final PrivacyController ctrl;
  final String tipo, titulo, descricao;
  final Color textPrimary, textMuted, divColor;

  /// Abre o texto completo. Onde existe, "Ler" aparece ao lado de "Aceitar" —
  /// e continua visível depois do aceite, porque consultar o que se aceitou
  /// não pode depender de ainda não ter aceitado.
  final VoidCallback? aoLer;

  const _Consentimento({
    required this.ctrl,
    required this.tipo,
    required this.titulo,
    required this.descricao,
    required this.textPrimary,
    required this.textMuted,
    required this.divColor,
    this.aoLer,
  });

  @override
  Widget build(BuildContext context) => Obx(() {
        final aceito = ctrl.aceitou(tipo);
        return Container(
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divColor))),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                  aceito
                      ? PhosphorIconsFill.checkCircle
                      : PhosphorIconsLight.circle,
                  size: 20,
                  color: aceito ? AppColor.income : textMuted),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo,
                        style: TextStyle(
                            color: textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500)),
                    const SizedBox(height: 3),
                    Text(descricao,
                        style: TextStyle(
                            color: textMuted, fontSize: 12, height: 1.4)),
                    if (!aceito || aoLer != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (!aceito)
                            TextButton(
                              onPressed: () => ctrl.aceitar(tipo),
                              style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  backgroundColor:
                                      AppColor.primary.withValues(alpha: 0.12)),
                              child: Text('Aceitar',
                                  style: TextStyle(
                                      color: AppColor.primary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ),
                          if (aoLer != null) ...[
                            if (!aceito) const SizedBox(width: 8),
                            TextButton(
                              onPressed: aoLer,
                              style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap),
                              child: Text('Ler a política',
                                  style: TextStyle(
                                      color: textMuted,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      });
}

class _Linha extends StatelessWidget {
  final PhosphorIconData icon;
  final String label;
  final String subtitle;
  final Widget trailing;
  final Color textPrimary, textMuted, divColor;
  final Color? iconColor;
  final VoidCallback? onTap;

  const _Linha({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.trailing,
    required this.textPrimary,
    required this.textMuted,
    required this.divColor,
    this.iconColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divColor))),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor ?? textMuted),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            color: textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(color: textMuted, fontSize: 12)),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      );
}
