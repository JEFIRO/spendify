import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/view/diagnostico/meus_dados_diagnostico_screen.dart';
import 'package:spendify/view/diagnostico/termo_do_piloto.dart';

/// O bloco "Diagnóstico do piloto" de Privacidade e dados.
class DiagnosticoNaPrivacidade extends StatefulWidget {
  const DiagnosticoNaPrivacidade({super.key});

  @override
  State<DiagnosticoNaPrivacidade> createState() =>
      _DiagnosticoNaPrivacidadeState();
}

class _DiagnosticoNaPrivacidadeState extends State<DiagnosticoNaPrivacidade> {
  Future<void> _mudar(bool ligar) async {
    if (ligar) {
      // Ligar é aceitar, e não se aceita o que não se leu.
      await Get.to<void>(() => const TermoDoPilotoScreen());
      if (mounted) setState(() {});
      return;
    }
    // O estado muda antes de a limpeza terminar: o botão responde na hora.
    final limpeza = AuditLogger.recusarTermo();
    setState(() {});
    await limpeza;
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final resposta = AuditLogger.consentimento;
    // Os mesmos estilos das outras linhas de Privacidade e dados.
    final titulo = TextStyle(
        color: cores.onSurface, fontSize: 14, fontWeight: FontWeight.w500);
    final legenda = TextStyle(color: cores.onSurfaceVariant, fontSize: 12);
    const margem = EdgeInsets.symmetric(horizontal: AppDimens.spaceXL);

    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: margem,
            value: resposta?.estado == Participacao.aceita,
            onChanged: resposta == null ? null : _mudar,
            title: Text('Compartilhar dados de diagnóstico do piloto',
                style: titulo),
            subtitle: Text(
                'Telas, tempos e erros, sem valores nem descrições. '
                'Desligar para a coleta na hora.',
                style: legenda),
          ),
          ListTile(
            contentPadding: margem,
            title: Text('Meus dados de diagnóstico', style: titulo),
            subtitle: Text('Ver, exportar ou apagar o que foi enviado.',
                style: legenda),
            trailing: Icon(PhosphorIconsLight.caretRight,
                size: AppDimens.iconSM, color: cores.onSurfaceVariant),
            onTap: () async {
              await Get.to<void>(() => const MeusDadosDiagnosticoScreen());
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }
}
