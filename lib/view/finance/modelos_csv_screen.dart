// Os formatos de planilha que a pessoa guardou, e os que já vêm no app.

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/finance/csv_import_screen.dart';
import 'package:spendify/view/finance/csv_pecas.dart';
import 'package:spendify/view/finance/modelo_csv_screen.dart';

/// Um modelo é meio kB; mais que isto não é um modelo.
const _maiorModelo = 200 * 1024;

class ModelosCsvScreen extends StatefulWidget {
  /// Aberta pela importação: "Usar" volta para ela com o id do modelo.
  final bool paraUsar;
  const ModelosCsvScreen({super.key, this.paraUsar = false});

  @override
  State<ModelosCsvScreen> createState() => _ModelosCsvScreenState();
}

class _ModelosCsvScreenState extends State<ModelosCsvScreen> {
  final ctrl = modelosCsv();
  var _contas = const <AccountModel>[];
  var _cartoes = const <CardModel>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.carregar());
    _carregarContas();
  }

  /// Só o nome e o desenho da conta padrão; sem eles a lista funciona igual.
  Future<void> _carregarContas() async {
    try {
      final fin = FinanceRepository();
      final (contas, cartoes) =
          await (fin.accountsWithBalance(), fin.cards()).wait;
      if (!mounted) return;
      setState(() {
        _contas = contas;
        _cartoes = cartoes;
      });
    } catch (e) {
      debugPrint('ModelosCsvScreen._carregarContas: $e');
    }
  }

  void _avisar(String texto, {VoidCallback? desfazer}) =>
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(texto),
          action: desfazer == null
              ? null
              : SnackBarAction(label: 'Desfazer', onPressed: desfazer),
        ));

  void _usar(String id) {
    if (widget.paraUsar) {
      Get.back(result: id);
    } else {
      Get.to(() => CsvImportScreen(modelo: id));
    }
  }

  Future<void> _abrir({ModeloCsv? modelo}) async {
    // O arquivo aberto na importação já serve de exemplo.
    final bytes = widget.paraUsar && Get.isRegistered<CsvImportController>()
        ? Get.find<CsvImportController>().bytes
        : null;
    final salvou = await Get.to<bool>(() => ModeloCsvScreen(
          modelo: modelo,
          bytes: modelo == null ? bytes : null,
        ));
    if (salvou == true && mounted) _avisar('Modelo salvo');
  }

  Future<void> _renomear(ModeloCsv m) => pedirNomeDoModelo(
        context,
        titulo: 'Renomear modelo',
        sugestao: m.nome,
        salvar: (nome) => ctrl.salvar(m.copyWith(nome: nome)),
      );

  Future<void> _excluir(ModeloCsv m) async {
    await ctrl.excluir(m);
    if (!mounted) return;
    _avisar('Modelo excluído', desfazer: () => ctrl.recuperar(m));
  }

  Future<void> _duplicar(Future<ModeloCsv> copia) async {
    final m = await copia;
    if (mounted) _avisar('Criei "${m.nome}"');
  }

  Future<void> _padrao(ModeloCsv m) async {
    await ctrl.definirPadrao(m, padrao: !m.padraoDaConta);
    if (!mounted) return;
    _avisar(m.padraoDaConta
        ? 'Não é mais o padrão'
        : 'Agora é o padrão de ${_destino(m)}');
  }

  Future<void> _exportar(ModeloCsv m) async {
    try {
      await audited('exportar_modelo_csv', () async {
        final pasta = await getTemporaryDirectory();
        final arquivo = File('${pasta.path}/modelo-de-planilha.json');
        await arquivo.writeAsString(m.paraArquivo());
        await Share.shareXFiles(
            [XFile(arquivo.path, mimeType: 'application/json')]);
      });
    } catch (e) {
      debugPrint('ModelosCsvScreen._exportar: $e');
      if (mounted) _avisar('Não deu para exportar. Tente de novo.');
    }
  }

  Future<void> _importar() async {
    try {
      final arquivo = await FilePicker.pickFile(
        dialogTitle: 'Escolha o modelo',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (arquivo == null) return;
      final bytes = await arquivo.readAsBytes();
      if (bytes.length > _maiorModelo) {
        throw const ModeloInvalido('Este arquivo não é um modelo de planilha.');
      }
      final m = await ctrl
          // Letra quebrada não derruba: o próprio modelo diz se serve.
          .importar(utf8.decode(bytes, allowMalformed: true));
      if (mounted) _avisar('Modelo "${m.nome}" importado');
    } on ModeloInvalido catch (e) {
      if (mounted) _avisar(e.mensagem);
    } catch (e) {
      debugPrint('ModelosCsvScreen._importar: $e');
      if (mounted) _avisar('Não consegui abrir este arquivo.');
    }
  }

  AccountModel? _conta(ModeloCsv m) =>
      _contas.firstWhereOrNull((c) => c.id == m.contaId);
  CardModel? _cartao(ModeloCsv m) =>
      _cartoes.firstWhereOrNull((c) => c.id == m.cartaoId);
  String? _destino(ModeloCsv m) => _conta(m)?.name ?? _cartao(m)?.name;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Meus modelos', style: AppTypography.heading3(cs.onSurface)),
        actions: [
          IconButton(
            tooltip: 'Novo modelo',
            onPressed: _abrir,
            icon: const PhosphorIcon(PhosphorIconsLight.plus),
          ),
          menuCsv(context, dica: 'Mais opções', opcoes: [
            (
              'Importar modelo (.json)',
              PhosphorIconsLight.downloadSimple,
              _importar
            ),
          ]),
        ],
      ),
      body: Obx(() {
        final meus = ctrl.modelos;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              AppDimens.spaceXL, AppDimens.spaceSM, AppDimens.spaceXL, 96),
          children: [
            _Secao('Meus modelos', cs),
            AnimatedSize(
              duration: duracaoCurta(context),
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ctrl.carregando.value)
                    const Padding(
                      padding: EdgeInsets.all(AppDimens.spaceXXL),
                      child: Center(
                          child: CircularProgressIndicator(
                              semanticsLabel: 'Carregando')),
                    )
                  else if (meus.isEmpty)
                    CartaoCsv(
                      child: Text(
                        'Quando importar uma planilha, você pode salvar o '
                        'formato aqui.',
                        style: AppTypography.body(cs.onSurfaceVariant),
                      ),
                    ),
                  for (final m in meus) _meu(m),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            _Secao('Modelos prontos', cs),
            for (final p in modelosProntos)
              _Item(
                desenho: DesenhoDoModelo(bancoId: p.bancoId),
                nome: p.nome,
                detalhe: 'Já vem no app',
                aoTocar: () => _usar(p.id),
                opcoes: [
                  ('Usar', PhosphorIconsLight.fileArrowUp, () => _usar(p.id)),
                  (
                    'Duplicar para personalizar',
                    PhosphorIconsLight.copy,
                    () => _duplicar(ctrl.duplicarPronto(p))
                  ),
                ],
              ),
          ],
        );
      }),
    );
  }

  Widget _meu(ModeloCsv m) {
    final destino = _destino(m);
    return _Item(
      desenho: DesenhoDoModelo(
        bancoId: destino == null ? prontoDaCopia(m)?.bancoId : null,
        conta: _conta(m),
        cartao: _cartao(m),
      ),
      nome: m.nome,
      detalhe: [
        if (destino != null) m.padraoDaConta ? '$destino (padrão)' : destino,
        m.usadoEm == null
            ? 'ainda não usado'
            : 'usado em ${Fmt.dayMonthYear(m.usadoEm!.toLocal())}',
        if (m.usos > 0) quantos(m.usos, 'importação', 'importações'),
      ].join(' · '),
      aoTocar: () => _usar(m.id),
      opcoes: [
        ('Usar', PhosphorIconsLight.fileArrowUp, () => _usar(m.id)),
        ('Editar', PhosphorIconsLight.pencilSimple, () => _abrir(modelo: m)),
        ('Renomear', PhosphorIconsLight.textT, () => _renomear(m)),
        ('Duplicar', PhosphorIconsLight.copy, () => _duplicar(ctrl.duplicar(m))),
        if (destino != null)
          (
            m.padraoDaConta
                ? 'Deixar de ser o padrão'
                : 'Definir como padrão de $destino',
            PhosphorIconsLight.star,
            () => _padrao(m)
          ),
        (
          'Exportar (.json)',
          PhosphorIconsLight.shareNetwork,
          () => _exportar(m)
        ),
        ('Excluir', PhosphorIconsLight.trash, () => _excluir(m)),
      ],
    );
  }
}

class _Secao extends StatelessWidget {
  final String titulo;
  final ColorScheme cs;
  const _Secao(this.titulo, this.cs);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.spaceSM),
        child: Semantics(
          header: true,
          child: Text(titulo,
              style: AppTypography.captionSemiBold(cs.onSurfaceVariant)),
        ),
      );
}

class _Item extends StatelessWidget {
  final Widget desenho;
  final String nome;
  final String detalhe;
  final VoidCallback aoTocar;
  final List<OpcaoDoMenuCsv> opcoes;
  const _Item({
    required this.desenho,
    required this.nome,
    required this.detalhe,
    required this.aoTocar,
    required this.opcoes,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.spaceSM),
      child: CartaoCsv(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: AppDimens.spaceLG),
          leading: ExcludeSemantics(child: desenho),
          title: Text(nome, style: AppTypography.bodySemiBold(cs.onSurface)),
          subtitle:
              Text(detalhe, style: AppTypography.caption(cs.onSurfaceVariant)),
          trailing:
              menuCsv(context, dica: 'Opções de $nome', opcoes: opcoes),
          onTap: aoTocar,
        ),
      ),
    );
  }
}
