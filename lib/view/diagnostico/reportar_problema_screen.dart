import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/relato.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// As categorias do banco (0039) e como o cliente as lê.
const categoriasDeRelato = <String, String>{
  'erro': 'Deu erro',
  'travou': 'Travou ou fechou',
  'lento': 'Está lento',
  'visual': 'Aparência',
  'outro': 'Outro',
};

/// "Reportar problema": o cliente escreve, revisa exatamente o que vai sair e
/// só então envia. Nada é anexado sozinho.
class ReportarProblemaScreen extends StatefulWidget {
  const ReportarProblemaScreen({super.key, this.escolherImagem});

  /// Só o teste troca: o padrão abre o seletor do sistema.
  final Future<Uint8List?> Function()? escolherImagem;

  @override
  State<ReportarProblemaScreen> createState() => _ReportarProblemaScreenState();
}

class _ReportarProblemaScreenState extends State<ReportarProblemaScreen> {
  final _descricao = TextEditingController();
  String _categoria = 'erro';
  Uint8List? _imagem;
  Map<String, Object?>? _emRevisao;
  bool _ocupado = false;

  @override
  void dispose() {
    _descricao.dispose();
    super.dispose();
  }

  static Future<Uint8List?> _doSeletor() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    return f == null ? null : await f.readAsBytes();
  }

  Future<void> _anexar() async {
    try {
      final original = await (widget.escolherImagem ?? _doSeletor)();
      if (original == null) return;
      final limpa = await _semMetadados(original);
      if (mounted) setState(() => _imagem = limpa);
    } catch (_) {
      CustomToast.errorToast('Não deu para anexar', 'Escolha outra imagem.');
    }
  }

  /// Redesenha a imagem em vez de copiá-la: o lugar e o aparelho gravados na
  /// foto original não vão junto.
  static Future<Uint8List> _semMetadados(Uint8List original) async {
    for (final largura in [1080, 720, 480]) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(original);
      final codec = await ui.instantiateImageCodecWithSize(buffer,
          getTargetSize: (l, a) => l <= largura
              ? ui.TargetImageSize(width: l, height: a)
              : ui.TargetImageSize(width: largura));
      final imagem = (await codec.getNextFrame()).image;
      final png = await imagem.toByteData(format: ui.ImageByteFormat.png);
      imagem.dispose();
      codec.dispose();
      if (png != null && png.lengthInBytes <= 2 * 1024 * 1024) {
        return png.buffer.asUint8List();
      }
    }
    throw const FormatException('imagem grande demais');
  }

  void _revisar() {
    if (_descricao.text.trim().length < 10) {
      CustomToast.errorToast(
          'Conte um pouco mais', 'Escreva ao menos uma frase.');
      return;
    }
    FocusScope.of(context).unfocus();
    final trilha = AuditLogger.trilha;
    // A tela do problema é a que estava aberta antes desta.
    final tela = trilha.lastWhere((p) => p['tipo'] == 'tela',
        orElse: () => const {'tela': 'desconhecida'})['tela'];
    setState(() => _emRevisao = CaixaDeRelatos.montar(
          categoria: _categoria,
          descricao: _descricao.text,
          contexto: {...AuditLogger.contexto, 'tela': tela},
          trilha: trilha,
          imagem: _imagem,
        ));
  }

  Future<void> _enviar() async {
    final caixa = AuditLogger.relatos;
    if (caixa == null) {
      CustomToast.errorToast('Não deu para enviar', 'Entre na sua conta antes.');
      return;
    }
    setState(() => _ocupado = true);
    try {
      final relato = _emRevisao!;
      final restam = await audited('reportar_problema', () async {
        // No disco antes da rede: sem conexão o relato não se perde.
        await caixa.guardar(relato);
        return caixa.enviarPendentes(jaTemRede: true);
      });
      AuditLogger.registrar('relato', dados: {'relato_id': relato['id']});
      if (!mounted) return;
      Navigator.of(context).pop();
      if (restam == 0) {
        CustomToast.successToast('Enviado', 'Obrigado por contar.');
      } else {
        CustomToast.successToast(
            'Guardado no aparelho', 'Será enviado quando houver conexão.');
      }
    } catch (_) {
      if (mounted) setState(() => _ocupado = false);
      CustomToast.errorToast('Não deu para guardar', 'Tente de novo.');
    }
  }

  Future<void> _exportarLog() async {
    try {
      final log = await AuditLogger.logLocal();
      if (log.isEmpty) {
        CustomToast.errorToast('Nada para exportar',
            'O log está vazio. Com o diagnóstico desligado ele não é gravado.');
        return;
      }
      final pasta = await getTemporaryDirectory();
      final arquivo = File('${pasta.path}/log-do-app.txt');
      await arquivo.writeAsString(log);
      await Share.shareXFiles([XFile(arquivo.path, mimeType: 'text/plain')]);
    } catch (_) {
      CustomToast.errorToast('Não deu para exportar', 'Tente de novo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final revisando = _emRevisao != null;
    return PopScope(
      canPop: !revisando,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) setState(() => _emRevisao = null);
      },
      child: Scaffold(
        backgroundColor: cores.surface,
        appBar: AppBar(
          backgroundColor: cores.surface,
          scrolledUnderElevation: 0,
          title: Text(revisando ? 'Revise antes de enviar' : 'Reportar problema',
              style: AppTypography.heading3(cores.onSurface)),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                AppDimens.spaceSM, AppDimens.spaceXL, AppDimens.spaceXXXL),
            children: revisando ? _revisao(cores) : _formulario(cores),
          ),
        ),
      ),
    );
  }

  List<Widget> _formulario(ColorScheme cores) => [
        Text('O que aconteceu?',
            style: AppTypography.bodySemiBold(cores.onSurface)),
        const SizedBox(height: AppDimens.spaceSM),
        Wrap(
          spacing: AppDimens.spaceSM,
          children: [
            for (final c in categoriasDeRelato.entries)
              ChoiceChip(
                label: Text(c.value),
                selected: _categoria == c.key,
                onSelected: (_) => setState(() => _categoria = c.key),
              ),
          ],
        ),
        const SizedBox(height: AppDimens.spaceXL),
        TextField(
          controller: _descricao,
          maxLines: 5,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          style: AppTypography.body(cores.onSurface),
          decoration: InputDecoration(
            labelText: 'Descrição',
            alignLabelWithHint: true,
            helperText: 'Evite nomes, valores e números de conta.',
            helperMaxLines: 2,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppDimens.radiusMD)),
          ),
        ),
        const SizedBox(height: AppDimens.spaceLG),
        if (_imagem == null)
          OutlinedButton(
            onPressed: _anexar,
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppDimens.buttonHeight)),
            child: const Text('Anexar imagem (opcional)'),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDimens.radiusMD),
            child: Image.memory(_imagem!, height: 200, fit: BoxFit.contain),
          ),
          Text(
              'Confira se a imagem não mostra saldo, nomes ou números que você '
              'não quer enviar.',
              style: AppTypography.caption(cores.onSurfaceVariant)),
          TextButton(
            onPressed: () => setState(() => _imagem = null),
            child: const Text('Remover imagem'),
          ),
        ],
        const SizedBox(height: AppDimens.spaceXL),
        FilledButton(
          onPressed: _revisar,
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AppDimens.buttonHeight)),
          child: const Text('Revisar'),
        ),
        const SizedBox(height: AppDimens.spaceSM),
        TextButton(
          onPressed: _exportarLog,
          child: const Text('Exportar log'),
        ),
      ];

  static const _rotulos = {
    'tela': 'Tela',
    'versao': 'Versão do app',
    'build': 'Build',
    'modelo': 'Aparelho',
    'sistema': 'Sistema',
    'rede': 'Conexão',
    'fuso': 'Fuso (minutos)',
    'sessao': 'Código da sessão',
    'instalacao': 'Código da instalação',
  };

  List<Widget> _revisao(ColorScheme cores) {
    final r = _emRevisao!;
    final corpo = AppTypography.body(cores.onSurfaceVariant);
    final forte = AppTypography.bodySemiBold(cores.onSurface);
    final trilha = r['trilha']! as List;
    return [
      Text('Só isto será enviado, além do código da sua conta.', style: corpo),
      const SizedBox(height: AppDimens.spaceXL),
      Text(categoriasDeRelato[r['categoria']]!, style: forte),
      const SizedBox(height: AppDimens.spaceXS),
      SelectableText('${r['descricao']}',
          style: AppTypography.body(cores.onSurface)),
      if (_imagem != null) ...[
        const SizedBox(height: AppDimens.spaceLG),
        Image.memory(_imagem!, height: 240, fit: BoxFit.contain),
      ],
      const SizedBox(height: AppDimens.spaceXL),
      Text('Aparelho', style: forte),
      const SizedBox(height: AppDimens.spaceXS),
      for (final c in _rotulos.entries)
        if (r[c.key] != null) Text('${c.value}: ${r[c.key]}', style: corpo),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Últimos passos no app (${trilha.length})', style: forte),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in trilha)
            Text(jsonEncode(p),
                style: AppTypography.caption(cores.onSurfaceVariant)),
        ],
      ),
      const SizedBox(height: AppDimens.spaceXL),
      FilledButton(
        onPressed: _ocupado ? null : _enviar,
        style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppDimens.buttonHeight)),
        child: Text(_ocupado ? 'Enviando…' : 'Enviar'),
      ),
      const SizedBox(height: AppDimens.spaceSM),
      TextButton(
        onPressed:
            _ocupado ? null : () => setState(() => _emRevisao = null),
        child: const Text('Voltar e editar'),
      ),
    ];
  }
}
