import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/view/shared/esqueleto.dart';

/// Preferências de notificação — os sete alertas da seção 6 do PRD.
///
/// Todos nascem ligados, e isso é uma escolha: o produto existe para que a
/// família não perca vencimento nem fechamento. Quem não quiser desliga, e o
/// desligamento é por alerta, não um interruptor geral — "não quero lembrete
/// diário" não é a mesma coisa que "não me avise que a fatura venceu".
class NotificationPrefsScreen extends StatelessWidget {
  const NotificationPrefsScreen({super.key});

  /// Para cada alerta, o que ele faz na vida da pessoa. Sem isto a tela vira
  /// sete interruptores com rótulos que só quem escreveu o código entende.
  static const _explicacao = <String, String>{
    'lembrete_registro':
        'Um toque por dia para você não deixar os lançamentos acumularem.',
    'vencimento_contas': 'Avisa alguns dias antes de cada conta ou fatura vencer.',
    'fechamento_fatura':
        'Avisa quando a fatura do cartão fecha, antes de novas compras caírem na seguinte.',
    'encerramento_mes': 'Lembra de encerrar o mês para mandar conferir.',
    'pedido_complemento':
        'Avisa quando seu profissional devolve o mês pedindo complementação.',
    'reuniao': 'Lembra da reunião mensal marcada.',
    'relatorio_liberado': 'Avisa quando o relatório do mês é aprovado e liberado.',
  };

  static const _icone = <String, PhosphorIconData>{
    'lembrete_registro': PhosphorIconsLight.pencilSimple,
    'vencimento_contas': PhosphorIconsLight.calendarX,
    'fechamento_fatura': PhosphorIconsLight.creditCard,
    'encerramento_mes': PhosphorIconsLight.checkCircle,
    'pedido_complemento': PhosphorIconsLight.chatCircleDots,
    'reuniao': PhosphorIconsLight.videoCamera,
    'relatorio_liberado': PhosphorIconsLight.fileText,
  };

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
        title: Text('Avisos',
            style: TextStyle(
                color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(linhas: 7, altura: 64);
        }

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 6, bottom: 40),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                child: Text(
                  'Escolha o que o app pode te avisar. Isso não muda nada do '
                  'que ele registra — só o que ele te interrompe para contar.',
                  style: TextStyle(
                      color: textMuted, fontSize: 13, height: 1.45),
                ),
              ),
              for (final campo in PrivacyController.alertas.keys)
                _Alerta(
                  ctrl: ctrl,
                  campo: campo,
                  titulo: PrivacyController.alertas[campo]!,
                  explicacao: _explicacao[campo] ?? '',
                  icone: _icone[campo] ?? PhosphorIconsLight.bell,
                  textPrimary: textPrimary,
                  textMuted: textMuted,
                  divColor: divColor,
                ),
            ],
          ),
        );
      }),
    );
  }
}

class _Alerta extends StatelessWidget {
  final PrivacyController ctrl;
  final String campo, titulo, explicacao;
  final PhosphorIconData icone;
  final Color textPrimary, textMuted, divColor;

  const _Alerta({
    required this.ctrl,
    required this.campo,
    required this.titulo,
    required this.explicacao,
    required this.icone,
    required this.textPrimary,
    required this.textMuted,
    required this.divColor,
  });

  @override
  Widget build(BuildContext context) => Obx(() {
        final ligado = ctrl.ligado(campo);
        return Container(
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divColor))),
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icone,
                    size: 20,
                    color: ligado ? AppColor.primary : textMuted),
              ),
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
                    Text(explicacao,
                        style: TextStyle(
                            color: textMuted, fontSize: 12, height: 1.4)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: ligado,
                // O trilho é roxo, o botão é branco. Eu tinha pintado os dois
                // de roxo e, ligado, o controle virava uma pílula sólida sem
                // indicador nenhum — só dava para saber o estado comparando
                // com as outras linhas. Só apareceu no aparelho.
                activeThumbColor: Colors.white,
                activeTrackColor: AppColor.primary,
                onChanged: (v) => ctrl.alternar(campo, v),
              ),
            ],
          ),
        );
      });
}
