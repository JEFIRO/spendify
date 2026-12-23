// A lista "Contas".
//
// O mês vem do SelectedMonthController — o mesmo da tela inicial. Cada card
// mostra o mês daquela conta calculado por `computeAccountMonth`, e o
// subtítulo da barra é a soma desses mesmos saldos. Nenhum número é somado
// aqui dentro.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/view/accounts/account_detail_screen.dart';
import 'package:spendify/view/accounts/account_entries_sheet.dart';
import 'package:spendify/view/accounts/account_form_screen.dart';
import 'package:spendify/view/accounts/accounts_breakdown_sheet.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/monthly/month_picker_sheet.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/na_frente.dart';

class ContasScreen extends StatefulWidget {
  const ContasScreen({super.key});

  @override
  State<ContasScreen> createState() => _ContasScreenState();
}

class _ContasScreenState extends State<ContasScreen> {
  late final AccountsMonthController ctrl = AccountsMonthController.instancia;
  final TextEditingController _busca = TextEditingController();
  bool _buscando = false;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  List<Account> get _visiveis {
    final termo = _busca.text.trim().toLowerCase();
    if (!_buscando || termo.isEmpty) return ctrl.contas;
    return ctrl.contas
        .where((c) =>
            c.nome.toLowerCase().contains(termo) ||
            c.categoria.nome.toLowerCase().contains(termo))
        .toList();
  }

  @override
  Widget build(BuildContext context) => NaFrente(
        refazer: ctrl.refazer,
        child: _tela(context),
      );

  Widget _tela(BuildContext context) {
    return Scaffold(
      backgroundColor: ContasTokens.fundo,
      appBar: _barra(),
      floatingActionButton: FloatingActionButton(
        backgroundColor: ContasTokens.azul,
        foregroundColor: const Color(0xFF101010),
        elevation: 0,
        tooltip: 'Nova conta',
        onPressed: () => Get.to(() => const ContaFormScreen()),
        child: const Icon(Icons.add, size: 28),
      ),
      body: Obx(() {
        // Lidos para o Obx reagir à troca de mês e a cada recarga.
        final geracao = ctrl.geracao.value;
        ctrl.mes.mesSelecionado.value;

        return Column(
          children: [
            Obx(
              () => BarraDeMes(
                nomeDoMes: MonthlyFmt.nomeDoMes(ctrl.mes.mesPedido.value),
                podeVoltar: ctrl.mes.podeVoltar,
                podeAvancar: ctrl.mes.podeAvancar,
                onVoltar: ctrl.mes.voltarUmMes,
                onAvancar: ctrl.mes.avancarUmMes,
                onAbrirSeletor: () => abrirSeletorDeMes(context, ctrl.mes),
              ),
            ),
            Expanded(child: _corpo(geracao)),
          ],
        );
      }),
    );
  }

  PreferredSizeWidget _barra() {
    return AppBar(
      backgroundColor: ContasTokens.fundo,
      surfaceTintColor: ContasTokens.fundo,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: ContasTokens.texto),
        tooltip: 'Voltar',
        onPressed: () => Get.back<void>(),
      ),
      titleSpacing: 0,
      title: _buscando
          ? TextField(
              controller: _busca,
              autofocus: true,
              style: ContasTokens.rotuloTexto(ContasTokens.texto),
              cursorColor: ContasTokens.azul,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                hintText: 'Buscar conta',
                hintStyle: ContasTokens.rotuloTexto(ContasTokens.apagado),
              ),
            )
          : Obx(() {
              ctrl.geracao.value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Contas', style: ContasTokens.tituloBarra(ContasTokens.texto)),
                  const SizedBox(height: 1),
                  Text(
                    // Zero, enquanto não se sabe, seria mentira.
                    ctrl.esperando ? '' : Fmt.money(ctrl.somaDosSaldosFinais),
                    style: ContasTokens.subtituloBarra(ContasTokens.rotulo),
                  ),
                ],
              );
            }),
      actions: [
        IconButton(
          tooltip: _buscando ? 'Fechar busca' : 'Buscar conta',
          icon: Icon(_buscando ? Icons.close : Icons.search,
              color: ContasTokens.texto, size: 22),
          onPressed: () => setState(() {
            _buscando = !_buscando;
            if (!_buscando) _busca.clear();
          }),
        ),
        IconButton(
          tooltip: 'Detalhamento das contas',
          icon: const Icon(Icons.receipt_long, color: ContasTokens.texto, size: 22),
          onPressed: () => abrirDetalhamentoDasContas(context),
        ),
        PopupMenuButton<String>(
          tooltip: 'Mais opções',
          icon: const Icon(Icons.more_vert, color: ContasTokens.texto, size: 22),
          color: ContasTokens.popup,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
          ),
          onSelected: (v) {
            if (v == 'ordem') _abrirConfigurarOrdem();
            if (v == 'atualizar') ctrl.atualizar();
          },
          itemBuilder: (_) => [
            _itemDeMenu('ordem', Icons.tune, 'Configurar ordem'),
            _itemDeMenu('atualizar', Icons.refresh, 'Atualizar'),
          ],
        ),
      ],
    );
  }

  Widget _corpo(int geracao) {
    if (ctrl.esperando) {
      return const Esqueleto.tela(
        linhas: 5,
        altura: 128,
        escuro: true,
        margem: EdgeInsets.fromLTRB(
            ContasTokens.padTela, 4, ContasTokens.padTela, 0),
      );
    }

    final contas = _visiveis;

    if (contas.isEmpty) {
      return _Vazio(
        buscando: _buscando && _busca.text.trim().isNotEmpty,
        onCriar: () => Get.to(() => const ContaFormScreen()),
      );
    }

    // Calculados aqui, dentro do Obx: a lista monta os itens depois que ele
    // parou de escutar, e um lançamento novo não mudaria o saldo na tela.
    final resumos = [for (final c in contas) ctrl.resumoDe(c)];

    return RefreshIndicator(
      color: ContasTokens.azul,
      backgroundColor: ContasTokens.card,
      onRefresh: ctrl.atualizar,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
            ContasTokens.padTela, 4, ContasTokens.padTela, ContasTokens.folgaDoFab),
        itemCount: contas.length + 1,
        itemBuilder: (_, i) {
          if (i == contas.length) {
            return _BotaoConfigurarOrdem(onTap: _abrirConfigurarOrdem);
          }
          final conta = contas[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CardDeConta(
              key: ValueKey('${conta.id}-$geracao'),
              conta: conta,
              resumo: resumos[i],
              onAbrir: () => Get.to(() => ContaDetalhesScreen(contaId: conta.id!)),
              onMovimentacoes: () =>
                  abrirMovimentacoesDaConta(context, conta),
              onEditar: () => Get.to(() => ContaFormScreen(editando: conta)),
              onAjustarSaldo: () => abrirAjusteDeSaldo(context, conta),
              onArquivar: () => confirmarArquivamento(context, conta),
              onExcluir: () => confirmarExclusao(context, conta),
            ),
          );
        },
      ),
    );
  }

  void _abrirConfigurarOrdem() => abrirConfigurarOrdem(context);
}

PopupMenuItem<String> _itemDeMenu(String valor, IconData icone, String texto) {
  return PopupMenuItem<String>(
    value: valor,
    child: Row(
      children: [
        Icon(icone, size: 19, color: ContasTokens.rotulo),
        const SizedBox(width: 12),
        Text(texto, style: ContasTokens.rotuloTexto(ContasTokens.texto)),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Card de conta
// ─────────────────────────────────────────────────────────────────────────────

class _CardDeConta extends StatelessWidget {
  final Account conta;
  final AccountMonthSummary resumo;
  final VoidCallback onAbrir;
  final VoidCallback onMovimentacoes;
  final VoidCallback onEditar;
  final VoidCallback onAjustarSaldo;
  final VoidCallback onArquivar;
  final VoidCallback onExcluir;

  const _CardDeConta({
    super.key,
    required this.conta,
    required this.resumo,
    required this.onAbrir,
    required this.onMovimentacoes,
    required this.onEditar,
    required this.onAjustarSaldo,
    required this.onArquivar,
    required this.onExcluir,
  });

  @override
  Widget build(BuildContext context) {
    final saldo = resumo.saldoFinal;
    final previsto = resumo.saldoPrevisto;
    // "Previsto" só aparece quando ele diz algo diferente do saldo final.
    final mostrarPrevisto = (previsto - saldo).abs() >= 0.005;

    return Material(
      color: ContasTokens.card,
      borderRadius: BorderRadius.circular(ContasTokens.raioCard),
      child: InkWell(
        onTap: onAbrir,
        borderRadius: BorderRadius.circular(ContasTokens.raioCard),
        child: Padding(
          padding: const EdgeInsets.all(ContasTokens.padCard),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatarComSelo(),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        conta.nome,
                        style: ContasTokens.nomeDaConta(ContasTokens.texto),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        conta.categoria.nome,
                        style: ContasTokens.rotuloPequeno(ContasTokens.rotulo),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Movimentações da conta no mês',
                        onPressed: onMovimentacoes,
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        icon: const Icon(Icons.format_list_bulleted,
                            size: 20, color: ContasTokens.rotulo),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Mais opções da conta',
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_vert,
                            size: 20, color: ContasTokens.rotulo),
                        color: ContasTokens.popup,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(ContasTokens.raioPopup),
                        ),
                        onSelected: (v) => switch (v) {
                          'editar' => onEditar(),
                          'ajustar' => onAjustarSaldo(),
                          'arquivar' => onArquivar(),
                          'excluir' => onExcluir(),
                          _ => null,
                        },
                        itemBuilder: (_) => [
                          _itemDeMenu('editar', Icons.edit_outlined, 'Editar'),
                          _itemDeMenu('ajustar', Icons.tune, 'Ajustar saldo'),
                          _itemDeMenu(
                              'arquivar', Icons.archive_outlined, 'Arquivar'),
                          _itemDeMenu(
                              'excluir', Icons.delete_outline, 'Excluir'),
                        ],
                      ),
                    ],
                  ),
                  AnimatedSwitcher(
                    duration: ContasTokens.troca,
                    switchInCurve: ContasTokens.easeTroca,
                    child: Column(
                      key: ValueKey('$saldo|$previsto'),
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Fmt.money(saldo),
                          style: ContasTokens.valor(
                            saldo < 0 ? ContasTokens.negativo : ContasTokens.texto,
                          ),
                        ),
                        if (mostrarPrevisto) ...[
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Previsto',
                                style: ContasTokens.rotuloPequeno(
                                    ContasTokens.rotulo),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                Fmt.money(previsto),
                                style: ContasTokens.valorPequeno(
                                    ContasTokens.corDoValor(previsto)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatarComSelo() {
    final avatar = AvatarDaConta(conta: conta);
    if (!conta.padrao) return avatar;

    // Selo de conta padrão: estrela clara em disco verde escuro, encostado na
    // borda do avatar.
    return SizedBox(
      width: ContasTokens.avatarLista,
      height: ContasTokens.avatarLista,
      child: Stack(
        children: [
          avatar,
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: ContasTokens.seloPadrao,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.star_rounded,
                  size: 13, color: ContasTokens.positivo),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Rodapé e vazio
// ─────────────────────────────────────────────────────────────────────────────

class _BotaoConfigurarOrdem extends StatelessWidget {
  final VoidCallback onTap;
  const _BotaoConfigurarOrdem({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Center(
        child: TextButton.icon(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: ContasTokens.rotulo,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          icon: const Icon(Icons.settings_outlined, size: 18),
          label: Text(
            'Configurar ordem',
            style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
          ),
        ),
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  final bool buscando;
  final VoidCallback onCriar;

  const _Vazio({required this.buscando, required this.onCriar});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: ContasTokens.azulSuave,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(PhosphorIconsLight.bank,
                size: 32, color: ContasTokens.azul),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          buscando ? 'Nenhuma conta com esse nome' : 'Nenhuma conta ainda',
          textAlign: TextAlign.center,
          style: ContasTokens.nomeDaConta(ContasTokens.texto),
        ),
        const SizedBox(height: 8),
        Text(
          buscando
              ? 'Tente outro trecho do nome, ou cadastre a conta que falta.'
              : 'Cadastre onde o seu dinheiro fica — a conta do banco, a '
                  'carteira, a reserva. O saldo de cada mês vem das '
                  'movimentações, não digitado.',
          textAlign: TextAlign.center,
          style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
        ),
        const SizedBox(height: 24),
        Center(
          child: FilledButton.icon(
            onPressed: onCriar,
            style: FilledButton.styleFrom(
              backgroundColor: ContasTokens.azul,
              foregroundColor: const Color(0xFF101010),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.add, size: 20),
            label: Text('Nova Conta',
                style: ContasTokens.botao(const Color(0xFF101010))),
          ),
        ),
      ],
    );
  }
}
