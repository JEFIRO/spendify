// A lista "Cartões": o resumo do mês e um card por cartão.
//
// A tela não soma nada. Fatura, status e limite saem de card_invoice.dart pelo
// CardsController, o mesmo caminho dos detalhes e do card da tela inicial.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/cards/card_detail_screen.dart';
import 'package:spendify/view/cards/card_form_screen.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';
import 'package:spendify/view/cards/pay_invoice_sheet.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/na_frente.dart';

class CardsScreen extends StatefulWidget {
  const CardsScreen({super.key});

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  late final CardsController ctrl = CardsController.instancia;
  final TextEditingController _busca = TextEditingController();
  bool _buscando = false;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  String get _termo => _buscando ? _busca.text.trim().toLowerCase() : '';

  List<CardModel> get _visiveis => ctrl.cartoes
      .where((c) =>
          _termo.isEmpty ||
          c.name.toLowerCase().contains(_termo) ||
          (c.last4 ?? '').contains(_termo))
      .toList();

  void _novo() => Get.to(() => const CardFormScreen());

  @override
  Widget build(BuildContext context) => NaFrente(
        refazer: CardsController.instancia.refazer,
        child: _tela(context),
      );

  Widget _tela(BuildContext context) {
    return Scaffold(
      appBar: _barra(),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Novo cartão',
        shape: const CircleBorder(),
        onPressed: _novo,
        child: const Icon(Icons.add, size: 28),
      ),
      body: Obx(() {
        // Lido para o Obx reagir a cada recarga; o mês é lido pelo seletor.
        final geracao = ctrl.geracao.value;
        return Column(
          children: [
            SeletorDeMesDoApp(mes: ctrl.mes),
            Expanded(child: _corpo(geracao)),
          ],
        );
      }),
    );
  }

  PreferredSizeWidget _barra() {
    final cs = Theme.of(context).colorScheme;
    return AppBar(
      titleSpacing: 0,
      // Duas linhas crescem com a fonte do sistema, e a barra cresce junto.
      toolbarHeight:
          MediaQuery.textScalerOf(context).scale(44).clamp(56, 96).toDouble(),
      leading: IconButton(
        tooltip: 'Voltar',
        icon: Icon(Icons.arrow_back, color: cs.onSurface),
        onPressed: () => Get.back<void>(),
      ),
      title: _buscando
          ? TextField(
              controller: _busca,
              autofocus: true,
              style:
                  ContasTokens.rotuloTexto(cs.onSurface).copyWith(fontSize: 16),
              cursorColor: cs.primary,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Buscar por nome ou final',
                hintStyle: ContasTokens.rotuloTexto(cs.onSurfaceVariant)
                    .copyWith(fontSize: 16),
              ),
            )
          : Obx(() {
              ctrl.geracao.value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Cartões',
                      style: ContasTokens.tituloBarra(cs.onSurface)),
                  const SizedBox(height: 1),
                  Text(
                    Fmt.money(ctrl.resumoDe(ctrl.cartoes).faturas),
                    style: ContasTokens.subtituloBarra(cs.onSurfaceVariant),
                  ),
                ],
              );
            }),
      actions: [
        IconButton(
          tooltip: _buscando ? 'Fechar busca' : 'Buscar cartão',
          icon: Icon(
              _buscando
                  ? PhosphorIconsLight.x
                  : PhosphorIconsLight.magnifyingGlass,
              color: cs.onSurface,
              size: 22),
          onPressed: () => setState(() {
            _buscando = !_buscando;
            if (!_buscando) _busca.clear();
          }),
        ),
        MenuDoCard(tamanho: 22, acoes: [
          AcaoDoCard(
            rotulo: 'Configurar ordem',
            icone: PhosphorIconsLight.listNumbers,
            aoEscolher: () => abrirOrdemDosCartoes(context),
          ),
          AcaoDoCard(
            rotulo: 'Arquivados',
            icone: PhosphorIconsLight.archive,
            aoEscolher: () => abrirArquivados(context),
          ),
        ]),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _corpo(int geracao) {
    if (ctrl.nadaCarregado) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (ctrl.falhou.value && !ctrl.carregando.value)
            CardDoModulo(
              filho: ErroDoCard(
                mensagem: 'Não foi possível carregar os cartões. Confira a '
                    'conexão.',
                aoTentarDeNovo: ctrl.carregar,
              ),
            )
          else
            const EsqueletoDoCard(
                linhas: 3, alturaDoBloco: 132, alturaDaLinha: 168),
        ],
      );
    }

    if (ctrl.cartoes.isEmpty) return _Vazio(aoAdicionar: _novo);

    final visiveis = _visiveis;
    return RefreshIndicator(
      onRefresh: ctrl.atualizar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 104),
        children: [
          if (ctrl.falhou.value) ...[
            ErroDoCard(
              mensagem: 'Estes números podem estar desatualizados.',
              aoTentarDeNovo: ctrl.carregar,
            ),
            const SizedBox(height: 8),
          ],
          if (_termo.isEmpty) ...[
            _Resumo(resumo: ctrl.resumoDe(ctrl.cartoes), geracao: geracao),
            const SizedBox(height: ResumoTokens.vaoEntreCards),
          ],
          if (visiveis.isEmpty)
            const VazioDoCard(
              icone: PhosphorIconsLight.magnifyingGlass,
              mensagem: 'Nenhum cartão com esse nome ou final.',
            ),
          for (final c in visiveis)
            Padding(
              key: ValueKey(c.id),
              padding:
                  const EdgeInsets.only(bottom: ResumoTokens.vaoEntreCards),
              child: _CardDoCartao(
                cartao: c,
                fatura: ctrl.faturaDe(c),
                limite: ctrl.limiteDe(c),
                hoje: ctrl.hoje,
                geracao: geracao,
              ),
            ),
          if (_termo.isEmpty && ctrl.cartoes.length > 1)
            Center(
              child: TextButton.icon(
                onPressed: () => abrirOrdemDosCartoes(context),
                icon: const Icon(PhosphorIconsLight.listNumbers, size: 20),
                label: const Text('Configurar ordem'),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Faturas do mês" e "Limite disponível", com a barra do que já foi usado.
class _Resumo extends StatelessWidget {
  final ResumoDosCartoes resumo;
  final int geracao;
  const _Resumo({required this.resumo, required this.geracao});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget numero(String rotulo, double v, {bool forte = false}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rotulo, style: ContasTokens.rotuloTexto(cs.onSurfaceVariant)),
            const SizedBox(height: 2),
            QuantiaAnimada(
              texto: Fmt.money(v),
              geracao: geracao,
              alinhamento: Alignment.centerLeft,
              estilo: forte
                  ? ContasTokens.valorGrande(cs.onSurface)
                  : ContasTokens.valor(v < 0
                      ? tintaLegivel(cs.error, cs.surfaceContainerLow)
                      : cs.onSurface),
            ),
          ],
        );

    return CardDoModulo(
      filho: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          numero('Faturas do mês', resumo.faturas, forte: true),
          if (resumo.temLimite) ...[
            const SizedBox(height: 16),
            numero('Limite disponível', resumo.disponivel),
            const SizedBox(height: 10),
            LimitBar(fracao: resumo.fracao),
          ],
        ],
      ),
    );
  }
}

class _CardDoCartao extends StatelessWidget {
  final CardModel cartao;
  final FaturaDoCartao fatura;
  final LimiteDoCartao limite;
  final DateTime hoje;
  final int geracao;

  const _CardDoCartao({
    required this.cartao,
    required this.fatura,
    required this.limite,
    required this.hoje,
    required this.geracao,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = fatura;

    final textoDoUso = Text(textoDoLimite(limite),
        style: ContasTokens.valorPequeno(cs.onSurfaceVariant));
    final pagar = f.podePagar
        ? FilledButton(
            style: estiloDaPilula(cs),
            onPressed: () => abrirPagamentoDaFatura(context, f),
            child: const Text('Pagar'),
          )
        : null;

    return CardDoModulo(
      aoTocar: () => Get.to(() => CartaoDetalhesScreen(cartaoId: cartao.id!)),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      filho: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CardVisual(cartao: cartao),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cartao.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ContasTokens.nomeDaConta(cs.onSurface),
                    ),
                    const SizedBox(height: 3),
                    QuantiaAnimada(
                      texto: Fmt.money(f.total),
                      geracao: geracao,
                      alinhamento: Alignment.centerLeft,
                      estilo: ContasTokens.valor(corDoValorDaFatura(f, cs))
                          .copyWith(fontSize: 18),
                    ),
                  ],
                ),
              ),
              Transform.translate(
                // O ícone alinha com a margem do card; a área de toque, não.
                offset: const Offset(12, 0),
                child: MenuDoCard(acoes: [
                  AcaoDoCard(
                    rotulo: 'Editar',
                    icone: PhosphorIconsLight.pencilSimple,
                    aoEscolher: () =>
                        Get.to(() => CardFormScreen(editando: cartao)),
                  ),
                  AcaoDoCard(
                    rotulo: 'Arquivar',
                    icone: PhosphorIconsLight.archive,
                    aoEscolher: () =>
                        confirmarArquivamentoDoCartao(context, cartao),
                  ),
                  AcaoDoCard(
                    rotulo: 'Excluir',
                    icone: PhosphorIconsLight.trash,
                    aoEscolher: () =>
                        confirmarExclusaoDoCartao(context, cartao),
                  ),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InvoiceStatusChip(status: f.status),
              Text(textoDoVencimento(f, hoje),
                  style: ContasTokens.valorPequeno(cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 14),
          if (limite.informado) ...[
            LimitBar(fracao: limite.fracao, altura: 4),
            const SizedBox(height: 8),
          ],
          if (pagar == null)
            textoDoUso
          else if (fonteGrande(context))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [textoDoUso, const SizedBox(height: 10), pagar],
            )
          else
            Row(
              children: [
                Expanded(child: textoDoUso),
                const SizedBox(width: 12),
                pagar,
              ],
            ),
        ],
      ),
    );
  }
}

/// Nenhum cartão ainda: o desenho de um, o que ele faz pelo cliente e o botão.
class _Vazio extends StatelessWidget {
  final VoidCallback aoAdicionar;
  const _Vazio({required this.aoAdicionar});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget contorno(double giro, Color cor, {Widget? dentro}) =>
        Transform.rotate(
          angle: giro,
          child: Container(
            width: 148,
            height: 94,
            decoration: BoxDecoration(
              color: cor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: dentro,
          ),
        );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 16, 32, 104),
        child: Column(
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    contorno(-0.16, cs.surfaceContainerHigh),
                    contorno(
                      0.05,
                      cs.primaryContainer,
                      dentro: Icon(PhosphorIconsLight.creditCard,
                          size: 40, color: cs.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('Nenhum cartão por aqui',
                textAlign: TextAlign.center,
                style: ContasTokens.tituloBarra(cs.onSurface)),
            const SizedBox(height: 8),
            Text(
              'Cadastre um cartão para ver cada compra na fatura certa, quanto '
              'do limite já foi e quando ela vence.',
              textAlign: TextAlign.center,
              style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: estiloDaPilula(cs),
              onPressed: aoAdicionar,
              child: const Text('Adicionar cartão'),
            ),
          ],
        ),
      ),
    );
  }
}
