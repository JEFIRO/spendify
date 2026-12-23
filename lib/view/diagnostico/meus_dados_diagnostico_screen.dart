import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/data/repositories/diagnostico_repository.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// As categorias de docs/AUDITORIA_TELEMETRIA.md, nas palavras do cliente.
/// A chave é o tipo gravado no banco.
const categoriasColetadas = <String, String>{
  'sessao_inicio': 'Aberturas do app',
  'sessao_fim': 'Fechamentos do app',
  'encerramento_anormal': 'Vezes em que o app fechou sozinho',
  'tela': 'Telas abertas e tempo de carga',
  'acao': 'Ações e se deram certo',
  'requisicao': 'Pedidos ao servidor e tempo',
  'erro': 'Erros do app',
  'travamento': 'Travadas longas',
  'importacao': 'Importações, só a contagem',
  'exportacao': 'Exportações de PDF',
  'permissao': 'Permissões dadas ou negadas',
  'sincronizacao': 'Envios refeitos por falta de rede',
  'alerta': 'Avisos mostrados',
  'plano': 'Seu plano',
  'relato': 'Avisos de que você relatou um problema',
};

class MeusDadosDiagnosticoScreen extends StatefulWidget {
  const MeusDadosDiagnosticoScreen({
    super.key,
    this.repositorio = const DiagnosticoRepository(),
  });

  final DiagnosticoRepository repositorio;

  @override
  State<MeusDadosDiagnosticoScreen> createState() =>
      _MeusDadosDiagnosticoScreenState();
}

class _MeusDadosDiagnosticoScreenState
    extends State<MeusDadosDiagnosticoScreen> {
  late Future<ResumoDoDiagnostico> _resumo = widget.repositorio.resumo();
  bool _ocupado = false;

  static final _dia = DateFormat('dd/MM/yyyy');

  Future<void> _fazer(Future<void> Function() tarefa, String falha) async {
    setState(() => _ocupado = true);
    try {
      await tarefa();
    } catch (_) {
      CustomToast.errorToast(falha, 'Confira a conexão e tente de novo.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _exportar() => audited('exportar_diagnostico', () async {
        final pasta = await getTemporaryDirectory();
        final arquivo = File('${pasta.path}/meus-dados-de-diagnostico.json');
        final saida = arquivo.openWrite()..write('{"eventos":[');
        var primeiro = true;
        await for (final pagina in widget.repositorio.eventos()) {
          for (final e in pagina) {
            saida.write('${primeiro ? '' : ','}\n${jsonEncode(e)}');
            primeiro = false;
          }
        }
        final relatos = await widget.repositorio.relatos();
        saida.write('],\n"relatos":${jsonEncode(relatos)}}');
        await saida.close();
        await Share.shareXFiles(
            [XFile(arquivo.path, mimeType: 'application/json')]);
      });

  Future<void> _apagar() async {
    final certeza = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar dados de diagnóstico?'),
        content: const Text(
            'Apaga os eventos e os problemas que você relatou, no servidor e '
            'neste aparelho. Não dá para desfazer. Suas contas e lançamentos '
            'não mudam.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apagar',
                  style: TextStyle(color: AppColor.expense))),
        ],
      ),
    );
    if (certeza != true || !mounted) return;
    await _fazer(
        () => audited('apagar_diagnostico', () async {
              await AuditLogger.apagarNoAparelho();
              await widget.repositorio.apagar();
              _resumo = widget.repositorio.resumo();
              CustomToast.successToast(
                  'Apagado', 'Seus dados de diagnóstico foram excluídos.');
            }),
        'Não deu para apagar');
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final ligado =
        AuditLogger.consentimento?.estado == Participacao.aceita;
    final corpo = AppTypography.body(cores.onSurfaceVariant);

    return Scaffold(
      backgroundColor: cores.surface,
      appBar: AppBar(
        backgroundColor: cores.surface,
        scrolledUnderElevation: 0,
        title: Text('Meus dados de diagnóstico',
            style: AppTypography.heading3(cores.onSurface)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL, AppDimens.spaceSM,
            AppDimens.spaceXL, AppDimens.spaceHuge),
        children: [
          Text(
              ligado
                  ? 'O compartilhamento está ligado.'
                  : 'O compartilhamento está desligado: nada novo é enviado.',
              style: corpo),
          const SizedBox(height: AppDimens.spaceXXL),
          FutureBuilder<ResumoDoDiagnostico>(
            future: _resumo,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(AppDimens.spaceXXL),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final r = s.data;
              final periodo = r?.primeiro == null || r?.ultimo == null
                  ? null
                  : 'De ${_dia.format(r!.primeiro!)} a '
                      '${_dia.format(r.ultimo!)}.';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      r == null
                          ? 'Não deu para consultar o que foi enviado'
                          : r.total == 0
                              ? 'Nada foi enviado'
                              : '${r.total} registros enviados',
                      style: AppTypography.heading3(cores.onSurface)),
                  if (periodo != null) Text(periodo, style: corpo),
                  if (r != null && r.relatos > 0)
                    Text(
                        r.relatos == 1
                            ? 'Um problema relatado.'
                            : '${r.relatos} problemas relatados.',
                        style: corpo),
                  const SizedBox(height: AppDimens.spaceXXL),
                  Text('O que é coletado quando está ligado',
                      style: AppTypography.bodySemiBold(cores.onSurface)),
                  const SizedBox(height: AppDimens.spaceSM),
                  for (final c in categoriasColetadas.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: AppDimens.spaceSM),
                      child: Row(
                        children: [
                          Expanded(
                              child: Text(c.value,
                                  style: AppTypography.body(cores.onSurface))),
                          const SizedBox(width: AppDimens.spaceLG),
                          if (r != null)
                            Text('${r.porTipo[c.key] ?? 0}', style: corpo),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppDimens.spaceXXL),
          FilledButton(
            onPressed: _ocupado
                ? null
                : () => _fazer(_exportar, 'Não deu para exportar'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppDimens.buttonHeight)),
            child: const Text('Exportar'),
          ),
          const SizedBox(height: AppDimens.spaceSM),
          OutlinedButton(
            onPressed: _ocupado ? null : _apagar,
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColor.expense,
                minimumSize: const Size.fromHeight(AppDimens.buttonHeight)),
            child: const Text('Apagar meus dados de diagnóstico'),
          ),
          const SizedBox(height: AppDimens.spaceSM),
          TextButton(
            onPressed: () => Get.to(() => const PoliticaPrivacidadeScreen()),
            child: const Text('Ler a política de privacidade'),
          ),
        ],
      ),
    );
  }
}
