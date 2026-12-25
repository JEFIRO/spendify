// Importar extrato em planilha.
//
// O caminho comum são três toques: escolher, conferir, importar. O app entende o
// arquivo sozinho; ajustes e modelos ficam recolhidos, para quando não entender.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';
import 'package:spendify/model/csv/natureza_csv.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/finance/csv_pecas.dart';
import 'package:spendify/view/finance/importacoes_screen.dart';
import 'package:spendify/view/finance/modelos_csv_screen.dart';
import 'package:spendify/view/finance/pending_screen.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/widgets/app_navigation.dart';

const _margem = AppDimens.spaceXL;

class CsvImportScreen extends StatefulWidget {
  /// O modelo a usar no próximo arquivo, quando se chega por "Meus modelos".
  final String? modelo;
  const CsvImportScreen({super.key, this.modelo});

  @override
  State<CsvImportScreen> createState() => _CsvImportScreenState();
}

class _CsvImportScreenState extends State<CsvImportScreen> {
  final _jaExistia = Get.isRegistered<CsvImportController>();
  late final ctrl = Get.put(CsvImportController());

  @override
  void initState() {
    super.initState();
    // Aberta pela gaveta, o GetX não a descarta: sem isto, a segunda visita
    // mostraria o resultado e as contas da primeira.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_jaExistia) {
        if (ctrl.etapa.value == EtapaDaImportacao.pronta) ctrl.recomecar();
        ctrl.carregar();
      }
      if (widget.modelo case final id?) ctrl.usarModelo(id);
    });
  }

  Future<void> _meusModelos() async {
    final id = await Get.to<String>(() => const ModelosCsvScreen(paraUsar: true));
    if (id != null) await ctrl.usarModelo(id);
  }

  Future<void> _salvarComoModelo() async {
    final barra = ScaffoldMessenger.of(context);
    final salvou = await pedirNomeDoModelo(
      context,
      titulo: 'Salvar como modelo',
      sugestao: ctrl.nomeSugerido,
      salvar: ctrl.guardarModelo,
    );
    if (salvou) {
      barra
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Modelo salvo')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Importar planilha',
            style: AppTypography.heading3(cs.onSurface)),
        actions: [
          Obx(() => menuCsv(context, dica: 'Mais opções', opcoes: [
                (
                  'Salvar como modelo',
                  PhosphorIconsLight.floppyDisk,
                  ctrl.leitura.value?.entendida ?? false
                      ? _salvarComoModelo
                      : null
                ),
                (
                  'Meus modelos',
                  PhosphorIconsLight.stack,
                  _meusModelos,
                ),
                (
                  'Histórico de importações',
                  PhosphorIconsLight.clockCounterClockwise,
                  () => Get.to(() => const ImportacoesScreen()),
                ),
              ])),
        ],
      ),
      bottomNavigationBar: _Importar(ctrl: ctrl),
      body: Obx(() {
        final etapa = ctrl.etapa.value;
        final corpo = switch (etapa) {
          EtapaDaImportacao.inicio => ctrl.carregando.value &&
                  ctrl.contas.isEmpty &&
                  ctrl.cartoes.isEmpty
              ? const Esqueleto.tela(bloco: 200, linhas: 2)
              : _Convite(ctrl: ctrl),
          EtapaDaImportacao.lendo when ctrl.leitura.value == null =>
            _Lendo(ctrl: ctrl),
          EtapaDaImportacao.pronta => _Pronta(ctrl: ctrl),
          _ => _Previa(ctrl: ctrl, meusModelos: _meusModelos),
        };
        return AnimatedSwitcher(
          duration: duracaoCurta(context),
          child: KeyedSubtree(key: ValueKey(corpo.runtimeType), child: corpo),
        );
      }),
    );
  }
}

/// O botão de baixo. Dentro da gaveta ele dá lugar ao botão do menu, que mora no
/// mesmo canto.
class _Importar extends StatelessWidget {
  final CsvImportController ctrl;
  const _Importar({required this.ctrl});

  @override
  Widget build(BuildContext context) => Obx(() => _conteudo(context));

  Widget _conteudo(BuildContext context) {
    final etapa = ctrl.etapa.value;
    final leitura = ctrl.leitura.value;
    if (leitura == null || etapa == EtapaDaImportacao.pronta) {
      return const SizedBox.shrink();
    }
    final cs = Theme.of(context).colorScheme;
    final quantas = ctrl.resumo.value.marcadas;
    final gravando = etapa == EtapaDaImportacao.gravando;
    final impedimento = ctrl.impedimento;
    final comMenu = context
            .findAncestorWidgetOfExactType<DestinoHospedado>()
            ?.gaveta !=
        null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            comMenu ? 80 : _margem, AppDimens.spaceSM, _margem, AppDimens.spaceLG),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ctrl.erro.value ?? impedimento case final texto?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimens.spaceSM),
                child: Semantics(
                  liveRegion: true,
                  child: AvisoCsv(texto,
                      icone: PhosphorIconsLight.warningCircle, erro: true),
                ),
              ),
            ElevatedButton(
              onPressed: quantas == 0 ||
                      impedimento != null ||
                      etapa != EtapaDaImportacao.previa
                  ? null
                  : ctrl.importar,
              child: gravando
                  ? SizedBox.square(
                      dimension: AppDimens.iconMD,
                      child: CircularProgressIndicator(
                          color: cs.onSurfaceVariant,
                          strokeWidth: 2,
                          semanticsLabel: 'Importando'))
                  : Text(!leitura.entendida
                      ? 'Importar'
                      : quantas == 0
                          ? 'Nada novo para importar'
                          : 'Importar ${Fmt.integer(quantas)}'),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── começo

class _Convite extends StatelessWidget {
  final CsvImportController ctrl;
  const _Convite({required this.ctrl});

  @override
  Widget build(BuildContext context) => Obx(() {
        final cs = Theme.of(context).colorScheme;
        final modelo = modelosCsv().porId(ctrl.modeloPedido.value)?.nome ??
            modeloPronto(ctrl.modeloPedido.value)?.nome;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              _margem, AppDimens.spaceSM, _margem, 96),
          children: [
            if (ctrl.limiteAtingido) const _Limite(),
            const SizedBox(height: AppDimens.spaceXXXL),
            const ExcludeSemantics(
              child: Text('📄',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppDimens.iconHero)),
            ),
            const SizedBox(height: AppDimens.spaceLG),
            Text('Traga o extrato do banco',
                textAlign: TextAlign.center,
                style: AppTypography.heading2(cs.onSurface)),
            const SizedBox(height: AppDimens.spaceSM),
            Text(
              'Baixe o extrato em CSV no app do seu banco e escolha aqui. '
              'Eu leio as colunas, mostro o que entendi, e nada entra no seu '
              'saldo antes de você confirmar.',
              textAlign: TextAlign.center,
              style: AppTypography.body(cs.onSurfaceVariant),
            ),
            if (modelo != null)
              Padding(
                padding: const EdgeInsets.only(top: AppDimens.spaceLG),
                child: Text('Vai usar o modelo: $modelo',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySemiBold(cs.onSurface)),
              ),
            const SizedBox(height: AppDimens.spaceXXL),
            if (ctrl.erro.value case final erro?) ...[
              CartaoCsv(
                child: Semantics(
                  liveRegion: true,
                  child: AvisoCsv(erro,
                      icone: PhosphorIconsLight.warningCircle, erro: true),
                ),
              ),
              const SizedBox(height: AppDimens.spaceLG),
            ],
            ElevatedButton(
              onPressed: ctrl.limiteAtingido
                  ? null
                  : () async {
                      // O que falhou pode ter sido a leitura das contas.
                      if (ctrl.erro.value != null) await ctrl.carregar();
                      await ctrl.escolherArquivo();
                    },
              child: const Text('Escolher arquivo'),
            ),
          ],
        );
      });
}

class _Limite extends StatelessWidget {
  const _Limite();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final limite = planoAtual().limiteCsvMes ?? 1;
    return Container(
      padding: const EdgeInsets.all(AppDimens.spaceLG),
      decoration: BoxDecoration(
        color: AppColor.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppDimens.radiusLG),
        border: Border.all(color: AppColor.warning.withValues(alpha: 0.35)),
      ),
      child: Text(
        limite == 1
            ? 'Você já importou uma planilha este mês. No seu plano é uma por '
                'mês; a próxima libera no dia 1º.'
            : 'Você já importou $limite planilhas este mês, o limite do seu '
                'plano. A próxima libera no dia 1º.',
        style: AppTypography.body(cs.onSurface),
      ),
    );
  }
}

class _Lendo extends StatelessWidget {
  final CsvImportController ctrl;
  const _Lendo({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppDimens.spaceXXXL),
        child: Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text('Lendo a planilha…',
                  style: AppTypography.heading3(cs.onSurface)),
            ),
            const SizedBox(height: AppDimens.spaceXL),
            Obx(() => _Barra(ctrl.progresso.value)),
            const SizedBox(height: AppDimens.spaceXL),
            TextButton(
              onPressed: ctrl.cancelarLeitura,
              child: Text('Cancelar',
                  style: AppTypography.bodySemiBold(corDoLink(cs))),
            ),
          ],
        ),
      ),
    );
  }
}

class _Barra extends StatelessWidget {
  final double parte;
  const _Barra(this.parte);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: parte),
        duration: duracaoCurta(context),
        builder: (_, v, __) => LinearProgressIndicator(
          // Antes da primeira notícia não há o que medir.
          value: v == 0 ? null : v,
          minHeight: 6,
          borderRadius: BorderRadius.circular(AppDimens.radiusXS),
          semanticsLabel: 'Lendo a planilha',
        ),
      );
}

// ───────────────────────────────────────────────────────────── prévia

enum _Filtro { todas, jaExistem, conferir }

class _Previa extends StatefulWidget {
  final CsvImportController ctrl;
  final VoidCallback meusModelos;
  const _Previa({required this.ctrl, required this.meusModelos});

  @override
  State<_Previa> createState() => _PreviaState();
}

class _PreviaState extends State<_Previa> {
  final _filtro = _Filtro.todas.obs;

  CsvImportController get ctrl => widget.ctrl;

  bool _passa(LinhaCsv l) => switch (_filtro.value) {
        _Filtro.todas => true,
        _Filtro.jaExistem => ctrl.estado(l) == EstadoDaLinha.jaExiste,
        _Filtro.conferir => l.suspeita != null ||
            l.pagamentoDeFatura ||
            ctrl.estado(l) == EstadoDaLinha.mesFechado,
      };

  @override
  Widget build(BuildContext context) => Obx(() {
        final cs = Theme.of(context).colorScheme;
        final leitura = ctrl.leitura.value;
        if (leitura == null) return const SizedBox.shrink();
        final etapa = ctrl.etapa.value;
        // Ouvido aqui: marcar uma linha muda o resumo, e as linhas com ele.
        final resumo = ctrl.resumo.value;
        final linhas = _filtro.value == _Filtro.todas
            ? leitura.linhas
            : leitura.linhas.where(_passa).toList();
        final conferir = leitura.linhas
            .where((l) =>
                l.suspeita != null ||
                l.pagamentoDeFatura ||
                ctrl.estado(l) == EstadoDaLinha.mesFechado)
            .length;

        return Stack(
          children: [
            AbsorbPointer(
              absorbing: etapa != EtapaDaImportacao.previa,
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        _margem, AppDimens.spaceSM, _margem, 0),
                    sliver: SliverList.list(children: [
                      _Arquivo(ctrl: ctrl),
                      const SizedBox(height: AppDimens.spaceSM),
                      _Origem(ctrl: ctrl, meusModelos: widget.meusModelos),
                      const SizedBox(height: AppDimens.spaceLG),
                      if (leitura.entendida) ...[
                        _Resumo(ctrl: ctrl, leitura: leitura),
                        const SizedBox(height: AppDimens.spaceLG),
                      ],
                      _Ajustes(ctrl: ctrl, leitura: leitura),
                      const SizedBox(height: AppDimens.spaceLG),
                      if (resumo.jaExistem > 0 || conferir > 0)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppDimens.spaceSM),
                          child: Wrap(
                            spacing: AppDimens.spaceSM,
                            children: [
                              for (final (f, rotulo) in [
                                (_Filtro.todas, 'Todas'),
                                if (resumo.jaExistem > 0)
                                  (
                                    _Filtro.jaExistem,
                                    'Já existem (${Fmt.integer(resumo.jaExistem)})'
                                  ),
                                if (conferir > 0)
                                  (
                                    _Filtro.conferir,
                                    'Para olhar (${Fmt.integer(conferir)})'
                                  ),
                              ])
                                ChoiceChip(
                                  label: Text(rotulo,
                                      style: AppTypography.caption(
                                          _filtro.value == f
                                              ? cs.onPrimaryContainer
                                              : cs.onSurface)),
                                  selectedColor: cs.primaryContainer,
                                  checkmarkColor: cs.onPrimaryContainer,
                                  selected: _filtro.value == f,
                                  onSelected: (_) => _filtro.value = f,
                                ),
                            ],
                          ),
                        ),
                    ]),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        _margem, 0, _margem, AppDimens.spaceXXL),
                    sliver: SliverList.builder(
                      itemCount: linhas.length,
                      itemBuilder: (_, i) => Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppDimens.spaceSM),
                        child: _Linha(ctrl: ctrl, l: linhas[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (etapa == EtapaDaImportacao.lendo)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Material(
                  color: cs.surfaceContainerHigh,
                  child: Row(
                    children: [
                      const SizedBox(width: AppDimens.spaceLG),
                      Expanded(child: _Barra(ctrl.progresso.value)),
                      TextButton(
                        onPressed: ctrl.cancelarLeitura,
                        child: Text('Cancelar',
                            style: AppTypography.captionSemiBold(tintaLegivel(
                                cs.primary, cs.surfaceContainerHigh))),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      });
}

class _Arquivo extends StatelessWidget {
  final CsvImportController ctrl;
  const _Arquivo({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            ctrl.nomeArquivo.value ?? '',
            style: AppTypography.bodySemiBold(cs.onSurface),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: ctrl.escolherArquivo,
          child: Text('Outro arquivo',
              style: AppTypography.captionSemiBold(corDoLink(cs))),
        ),
      ],
    );
  }
}

/// Quem o app acha que escreveu o arquivo, e para onde ele vai.
class _Origem extends StatelessWidget {
  final CsvImportController ctrl;
  final VoidCallback meusModelos;
  const _Origem({required this.ctrl, required this.meusModelos});

  Future<void> _trocar(BuildContext context) async {
    final meus = modelosCsv().modelos;
    final l = ctrl.leitura.value;
    final id = await escolherNaFolha<String>(
      context,
      titulo: 'Ler como',
      atual: ctrl.ajustado
          ? null
          : l?.origem == OrigemDoModelo.generico
              ? lerSemModelo
              : l?.modeloId,
      opcoes: [
        (null, lerSemModelo, 'Leitura automática', null),
        for (final (i, m) in meus.indexed)
          (i == 0 ? 'Meus modelos' : null, m.id, m.nome, null),
        for (final (i, p) in modelosProntos.indexed)
          (
            i == 0 ? 'Modelos prontos' : null,
            p.id,
            p.nome,
            DesenhoDoModelo(bancoId: p.bancoId)
          ),
      ],
    );
    if (id != null) await ctrl.trocarModelo(id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final link = AppTypography.captionSemiBold(corDoLink(cs));
    return CartaoCsv(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: DesenhoDoModelo(
                  bancoId: ctrl.bancoDoModelo,
                  conta: ctrl.conta,
                  cartao: ctrl.cartao,
                ),
              ),
              const SizedBox(width: AppDimens.spaceMD),
              Expanded(
                child: Text('Modelo: ${ctrl.nomeDoModelo}',
                    style: AppTypography.bodySemiBold(cs.onSurface)),
              ),
            ],
          ),
          Wrap(
            children: [
              TextButton(
                  onPressed: () => _trocar(context),
                  child: Text('Trocar', style: link)),
              TextButton(
                  onPressed: meusModelos, child: Text('Gerenciar', style: link)),
            ],
          ),
          if (ctrl.contas.isNotEmpty || ctrl.cartoes.isNotEmpty)
            SeletorDeDestino(
              contas: ctrl.contas,
              cartoes: ctrl.cartoes,
              valor: ctrl.destino.value,
              aoEscolher: ctrl.escolherDestino,
            )
          else
            const AvisoCsv('Você ainda não tem conta cadastrada. Os lançamentos '
                'vão esperar até você dizer de onde saem.'),
        ],
      ),
    );
  }
}

class _Resumo extends StatelessWidget {
  final CsvImportController ctrl;
  final LeituraCsv leitura;
  const _Resumo({required this.ctrl, required this.leitura});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = ctrl.resumo.value;
    final contagens = {
      for (final m in MotivoCsv.values)
        if (leitura.quantas(m) > 0) m: leitura.quantas(m),
    };
    final altos = leitura.linhas
        .where((l) => l.suspeita == SuspeitaCsv.valorAlto && ctrl.marcada(l))
        .length;
    final futuros = r.suspeitas - altos;

    return CartaoCsv(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(quantos(r.marcadas, 'lançamento para importar',
              'lançamentos para importar'),
              style: AppTypography.heading3(cs.onSurface)),
          if (r.de != null)
            Text(
              r.de == r.ate
                  ? 'De ${Fmt.date(r.de!)}'
                  : 'De ${Fmt.date(r.de!)} a ${Fmt.date(r.ate!)}',
              style: AppTypography.body(cs.onSurfaceVariant),
            ),
          const SizedBox(height: AppDimens.spaceMD),
          Wrap(
            spacing: AppDimens.spaceXXXL,
            runSpacing: AppDimens.spaceSM,
            children: [
              for (final (rotulo, valor, cor) in [
                ('Receitas', r.receitas, corDaEntrada(cs)),
                ('Despesas', r.despesas, corDaSaida(cs)),
              ])
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rotulo,
                          style: AppTypography.caption(cs.onSurfaceVariant)),
                      Text(Fmt.money(valor),
                          style: AppTypography.amountMedium(cor)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppDimens.spaceSM),
          Text(
            leitura.formato.efetivada
                ? 'Entram já contando no saldo.'
                : 'Vão para "A confirmar". Nada entra no saldo antes de você '
                    'conferir.',
            style: AppTypography.caption(cs.onSurfaceVariant),
          ),
          if (r.transferencias > 0)
            AvisoCsv(
              '${quantos(r.transferencias, 'transferência', 'transferências')} '
              'entre contas suas: não ${r.transferencias == 1 ? 'conta' : 'contam'} '
              'como receita nem despesa.',
              icone: PhosphorIconsLight.arrowsLeftRight,
            ),
          if (r.pagamentosDeFatura > 0)
            const AvisoCsv(
              'Tem pagamento de fatura aqui. Se você já o registrou em "Pagar '
              'fatura", desmarque a linha para não sair duas vezes.',
              icone: PhosphorIconsLight.creditCard,
            ),
          if (r.jaExistem > 0)
            AvisoCsv(
              '${quantos(r.jaExistem, 'já existe e ficou desmarcado', 'já existem e ficaram desmarcados')}. '
              'Marque a linha se quiser importar mesmo assim.',
              icone: PhosphorIconsLight.copy,
            ),
          if (r.emMesFechado > 0)
            AvisoCsv(
              '${quantos(r.emMesFechado, 'está', 'estão')} num mês já enviado '
              'para revisão e não ${r.emMesFechado == 1 ? 'entra' : 'entram'}.',
              icone: PhosphorIconsLight.lock,
            ),
          if (altos > 0)
            AvisoCsv(
                '${quantos(altos, 'valor bem maior', 'valores bem maiores')} '
                'que o resto do arquivo. Vale uma olhada.',
                icone: PhosphorIconsLight.eye),
          if (futuros > 0)
            AvisoCsv(
                '${quantos(futuros, 'lançamento', 'lançamentos')} com data que '
                'ainda não chegou.',
                icone: PhosphorIconsLight.calendarBlank),
          if (leitura.tudoPositivo)
            const AvisoCsv(
                'Só encontrei dinheiro entrando. Se estes são gastos, ligue '
                '"Inverter entradas e saídas" em "Ajustar leitura".'),
          if (contagens.isNotEmpty) ...[
            AvisoCsv(
              '${quantos(leitura.ignoradas.length, 'linha ficou', 'linhas ficaram')} '
              'de fora: '
              '${[for (final MapEntry(:key, :value) in contagens.entries) '${Fmt.integer(value)} ${key.rotulo}'].join(', ')}.',
              icone: PhosphorIconsLight.prohibit,
            ),
            TextButton(
              onPressed: () => _verIgnoradas(context),
              child: Text('Ver linhas de fora',
                  style: AppTypography.captionSemiBold(corDoLink(cs))),
            ),
          ],
          TextButton(
            onPressed: () => Get.to(() => const PendingScreen()),
            child: Text('Ver o que já está esperando',
                style: AppTypography.captionSemiBold(corDoLink(cs))),
          ),
        ],
      ),
    );
  }

  void _verIgnoradas(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cs.surfaceContainerHigh,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.7,
          child: ListView.builder(
            padding: const EdgeInsets.all(AppDimens.spaceXXL),
            itemCount: leitura.ignoradas.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppDimens.spaceMD),
                  child: Text('Linhas de fora',
                      style: AppTypography.heading3(cs.onSurface)),
                );
              }
              final x = leitura.ignoradas[i - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppDimens.spaceMD),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Linha ${x.numero}: ${x.motivo.rotulo}',
                        style: AppTypography.bodySemiBold(cs.onSurface)),
                    Text(x.texto,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(cs.onSurfaceVariant)),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Ajustes extends StatelessWidget {
  final CsvImportController ctrl;
  final LeituraCsv leitura;
  const _Ajustes({required this.ctrl, required this.leitura});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Recolhida(
      // Sem entender as colunas não há prévia: a seção já nasce aberta.
      key: ValueKey('ajustes-${ctrl.nomeArquivo.value}'),
      titulo: 'Ajustar leitura',
      aberta: !leitura.entendida,
      children: [
        Text('O que é cada coluna',
            style: AppTypography.bodySemiBold(cs.onSurface)),
        const SizedBox(height: AppDimens.spaceSM),
        TabelaDeColunas(
          titulos: [
            for (var i = 0; i < leitura.colunas; i++) leitura.titulo(i),
          ],
          amostra: leitura.amostra,
          colunas: leitura.formato.colunas,
          aoEscolher: ctrl.escolherColuna,
        ),
        const SizedBox(height: AppDimens.spaceMD),
        LinhaAoVivo(leitura),
        OpcoesDeFormato(
          formato: ctrl.formatoAtual,
          usado: leitura.formato,
          aoMudar: ctrl.ajustar,
        ),
        if (ctrl.ajustado)
          TextButton(
            onPressed: ctrl.desfazerAjustes,
            child: Text('Voltar à leitura automática',
                style: AppTypography.captionSemiBold(corDoLink(cs))),
          ),
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  final CsvImportController ctrl;
  final LinhaCsv l;
  const _Linha({required this.ctrl, required this.l});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final estado = ctrl.estado(l);
    final marcada = ctrl.marcada(l);
    final natureza = ctrl.natureza(l);
    final transferencia = natureza == NaturezaCsv.transferencia;
    final travada = estado == EstadoDaLinha.mesFechado;
    final cor = transferencia
        ? cs.onSurface
        : l.valor > 0
            ? corDaEntrada(cs)
            : corDaSaida(cs);
    final nota = switch (estado) {
      EstadoDaLinha.jaExiste => 'Já existe',
      EstadoDaLinha.mesFechado => 'Mês enviado',
      EstadoDaLinha.nova => switch (l.suspeita) {
          SuspeitaCsv.valorAlto => 'Valor alto',
          SuspeitaCsv.dataFutura => 'Data futura',
          null => null,
        },
    };

    return CartaoCsv(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: InkWell(
                onTap: travada ? null : () => ctrl.marcar(l, !marcada),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      vertical: AppDimens.spaceSM),
                  child: Row(
                    children: [
                      Checkbox(
                        value: marcada,
                        onChanged:
                            travada ? null : (v) => ctrl.marcar(l, v ?? false),
                      ),
                      Expanded(
                        child: AnimatedOpacity(
                          duration: duracaoCurta(context),
                          opacity: marcada ? 1 : 0.65,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l.descricao,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(cs.onSurface)),
                              // Lado a lado quando cabe; com letra grande, o
                              // valor desce.
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: AppDimens.spaceSM,
                                  children: [
                                    Text(
                                      [
                                        Fmt.dayMonthYear(l.data),
                                        natureza.rotulo,
                                        if (nota != null) nota,
                                      ].join(' · '),
                                      style: AppTypography.caption(
                                          cs.onSurfaceVariant),
                                    ),
                                    Text(valorComSinal(l.valor),
                                        style: AppTypography.amountSmall(cor)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (ctrl.podeSerTransferencia(l) && !travada)
            menuCsv(context, dica: 'Mudar o tipo de ${l.descricao}', opcoes: [
              if (transferencia)
                (
                  l.valor > 0 ? 'Contar como receita' : 'Contar como despesa',
                  PhosphorIconsLight.wallet,
                  () => ctrl.contarComo(l, transferencia: false),
                )
              else
                (
                  'É transferência entre contas minhas',
                  PhosphorIconsLight.arrowsLeftRight,
                  () => ctrl.contarComo(l, transferencia: true),
                ),
            ])
          else
            const SizedBox(width: AppDimens.spaceMD),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── resultado

class _Pronta extends StatelessWidget {
  final CsvImportController ctrl;
  const _Pronta({required this.ctrl});

  @override
  Widget build(BuildContext context) => Obx(() {
        final cs = Theme.of(context).colorScheme;
        final r = ctrl.resultado.value;
        if (r == null) return const SizedBox.shrink();
        final desfazendo = ctrl.desfazendo.value != null;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              _margem, AppDimens.spaceXXXL, _margem, 96),
          children: [
            ExcludeSemantics(
              child: PhosphorIcon(
                  r.importadas > 0
                      ? PhosphorIconsLight.checkCircle
                      : PhosphorIconsLight.copy,
                  size: 56,
                  color: r.importadas > 0
                      ? corDaEntrada(cs)
                      : cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppDimens.spaceLG),
            Semantics(
              liveRegion: true,
              child: Text(
                r.importadas == 0
                    ? 'Tudo nesta planilha já existia'
                    : quantos(r.importadas, 'lançamento importado',
                        'lançamentos importados'),
                textAlign: TextAlign.center,
                style: AppTypography.heading2(cs.onSurface),
              ),
            ),
            if (r.importadas > 0 && r.repetidas > 0)
              Text(
                quantos(r.repetidas, 'ignorado por já existir',
                    'ignorados por já existirem'),
                textAlign: TextAlign.center,
                style: AppTypography.body(cs.onSurfaceVariant),
              ),
            const SizedBox(height: AppDimens.spaceSM),
            if (r.importadas > 0)
              Text(
                r.esperando
                    ? 'Estão em "A confirmar". Nada entrou no saldo ainda.'
                    : 'Já estão contando no saldo.',
                textAlign: TextAlign.center,
                style: AppTypography.body(cs.onSurfaceVariant),
              ),
            const SizedBox(height: AppDimens.spaceXXL),
            if (r.importadas > 0 && r.esperando)
              ElevatedButton(
                onPressed: desfazendo
                    ? null
                    : () => Get.to(() => PendingScreen(lote: r.lote)),
                child: const Text('Conferir agora'),
              ),
            const SizedBox(height: AppDimens.spaceSM),
            TextButton(
              onPressed: desfazendo ? null : ctrl.recomecar,
              child: Text('Importar outra planilha',
                  style: AppTypography.bodySemiBold(corDoLink(cs))),
            ),
            if (r.importadas > 0)
              TextButton(
                onPressed: desfazendo
                    ? null
                    : () => desfazerImportacao(context, ctrl, r.lote,
                        quantas: r.importadas),
                child: desfazendo
                    ? const SizedBox.square(
                        dimension: AppDimens.iconMD,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, semanticsLabel: 'Desfazendo'))
                    : Text('Desfazer importação',
                        style: AppTypography.bodySemiBold(corDaSaida(cs))),
              ),
            AnimatedSize(
              duration: duracaoCurta(context),
              child: ctrl.podeGuardarModelo
                  ? Padding(
                      padding: const EdgeInsets.only(top: AppDimens.spaceLG),
                      child: _GuardarModelo(ctrl: ctrl),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        );
      });
}

class _GuardarModelo extends StatelessWidget {
  final CsvImportController ctrl;
  const _GuardarModelo({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final link = AppTypography.bodySemiBold(corDoLink(cs));
    final deOrigem = ctrl.modeloAjustado;
    final nome = ctrl.nomeSugerido;
    Future<void> guardar(Future<String?> Function() como) async {
      final barra = ScaffoldMessenger.of(context);
      final problema = await como();
      barra
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(problema ?? 'Modelo salvo')));
    }

    return CartaoCsv(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Salvar este formato para as próximas vezes?',
              style: AppTypography.bodySemiBold(cs.onSurface)),
          const SizedBox(height: AppDimens.spaceXS),
          Text(
            deOrigem == null
                ? 'Com o nome "$nome". Na próxima, o app já sabe ler.'
                : 'Os ajustes passam a valer no modelo "${deOrigem.nome}".',
            style: AppTypography.caption(cs.onSurfaceVariant),
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: () => guardar(deOrigem == null
                    ? () => ctrl.guardarModelo(nome)
                    : ctrl.atualizarModelo),
                child: Text('Salvar', style: link),
              ),
              TextButton(
                onPressed: () => pedirNomeDoModelo(context,
                    titulo: 'Salvar como modelo',
                    sugestao: nome,
                    salvar: ctrl.guardarModelo),
                child: Text(
                    deOrigem == null ? 'Mudar o nome' : 'Salvar como outro',
                    style: link),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Confirma, tira o lote inteiro e avisa.
Future<void> desfazerImportacao(
    BuildContext context, CsvImportController ctrl, String lote,
    {required int quantas}) async {
  final barra = ScaffoldMessenger.of(context);
  final sim = await confirmarCsv(
    context,
    titulo: 'Desfazer esta importação?',
    texto: '${quantas == 1 ? 'O lançamento que ela trouxe sai' : 'Os ${Fmt.integer(quantas)} lançamentos que ela trouxe saem'} '
        'do app, inclusive o que você já confirmou ou editou. Para ter de '
        'volta, é só importar a planilha de novo.',
    acao: 'Desfazer importação',
  );
  if (!sim) return;
  final problema = await ctrl.desfazer(lote);
  barra
    ..clearSnackBars()
    ..showSnackBar(
        SnackBar(content: Text(problema ?? 'Importação desfeita')));
}
