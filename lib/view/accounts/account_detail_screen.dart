// Os detalhes de uma conta no mês selecionado.
//
// A tela guarda só o id da conta: tudo que ela mostra é lido do controlador a
// cada build. Guardar o objeto faria a tela continuar exibindo o retrato
// anterior depois de uma edição ou de um ajuste de saldo.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/view/accounts/account_actions_sheet.dart';
import 'package:spendify/view/accounts/account_chart_sheet.dart';
import 'package:spendify/view/accounts/account_entries_sheet.dart';
import 'package:spendify/view/accounts/account_form_screen.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/monthly/month_picker_sheet.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/shared/na_frente.dart';

class ContaDetalhesScreen extends StatefulWidget {
  final String contaId;
  const ContaDetalhesScreen({super.key, required this.contaId});

  @override
  State<ContaDetalhesScreen> createState() => _ContaDetalhesScreenState();
}

class _ContaDetalhesScreenState extends State<ContaDetalhesScreen> {
  late final AccountsMonthController ctrl = AccountsMonthController.instancia;
  bool _movimentacaoAberta = true;

  @override
  Widget build(BuildContext context) => NaFrente(
        refazer: ctrl.refazer,
        child: _tela(context),
      );

  Widget _tela(BuildContext context) {
    return Obx(() {
      ctrl.geracao.value;
      final conta = ctrl.porId(widget.contaId);

      if (conta == null) {
        // A conta foi excluída ou arquivada enquanto a tela estava aberta.
        return Scaffold(
          backgroundColor: ContasTokens.fundo,
          appBar: AppBar(
            backgroundColor: ContasTokens.fundo,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: ContasTokens.texto),
              onPressed: () => Get.back<void>(),
            ),
          ),
          body: Center(
            child: Text('Esta conta não está mais na lista.',
                style: ContasTokens.rotuloTexto(ContasTokens.rotulo)),
          ),
        );
      }

      final resumo = ctrl.resumoDe(conta);
      ctrl.mes.mesSelecionado.value;

      return Scaffold(
        backgroundColor: ContasTokens.fundo,
        appBar: _barra(conta),
        floatingActionButton: FloatingActionButton(
          backgroundColor: ContasTokens.azul,
          foregroundColor: const Color(0xFF101010),
          elevation: 0,
          tooltip: 'Nova movimentação nesta conta',
          onPressed: () => abrirAcoesDaConta(context, conta),
          child: const Icon(Icons.add, size: 28),
        ),
        body: Column(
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
            Expanded(
              child: ListView(
                // A folga embaixo é a do FAB: sem ela a faixa de atalhos
                // termina debaixo do botão e não dá para tocar na última.
                padding: const EdgeInsets.fromLTRB(ContasTokens.padTela, 4,
                    ContasTokens.padTela, ContasTokens.folgaDoFab),
                children: [
                  _CartaoDaConta(conta: conta, resumo: resumo),
                  const SizedBox(height: 16),
                  _Movimentacao(
                    resumo: resumo,
                    aberta: _movimentacaoAberta,
                    onAlternar: () => setState(
                        () => _movimentacaoAberta = !_movimentacaoAberta),
                  ),
                  const SizedBox(height: 16),
                  _FaixaDeSaldos(resumo: resumo),
                  const SizedBox(height: 16),
                  _DadosAdicionais(conta: conta),
                  const SizedBox(height: 20),
                  _AtalhosDaConta(conta: conta),
                  const SizedBox(height: ContasTokens.folgaDoFab),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  PreferredSizeWidget _barra(Account conta) {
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
      title: Text(conta.categoria.nome,
          style: ContasTokens.tituloBarra(ContasTokens.texto)),
      actions: [
        IconButton(
          tooltip: 'Editar conta',
          icon: const Icon(Icons.edit_outlined,
              color: ContasTokens.texto, size: 21),
          onPressed: () => Get.to(() => ContaFormScreen(editando: conta)),
        ),
        IconButton(
          tooltip: 'Evolução do saldo no mês',
          icon: const Icon(Icons.show_chart,
              color: ContasTokens.texto, size: 22),
          onPressed: () => abrirGraficoDaConta(context, conta),
        ),
        PopupMenuButton<String>(
          tooltip: 'Mais opções',
          icon: const Icon(Icons.more_vert, color: ContasTokens.texto, size: 22),
          color: ContasTokens.popup,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
          ),
          onSelected: (v) => switch (v) {
            'movimentacoes' => abrirMovimentacoesDaConta(context, conta),
            'ajustar' => abrirAjusteDeSaldo(context, conta),
            'padrao' => ctrl.definirPadrao(conta),
            'arquivar' => confirmarArquivamento(context, conta),
            'excluir' => confirmarExclusao(context, conta),
            _ => null,
          },
          itemBuilder: (_) => [
            _item('movimentacoes', Icons.format_list_bulleted,
                'Movimentações do mês'),
            _item('ajustar', Icons.tune, 'Ajustar saldo'),
            if (!conta.padrao)
              _item('padrao', Icons.star_outline, 'Tornar conta padrão'),
            _item('arquivar', Icons.archive_outlined, 'Arquivar'),
            _item('excluir', Icons.delete_outline, 'Excluir'),
          ],
        ),
      ],
    );
  }

  PopupMenuItem<String> _item(String valor, IconData icone, String texto) =>
      PopupMenuItem<String>(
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
// Cartão de identidade da conta
// ─────────────────────────────────────────────────────────────────────────────

class _CartaoDaConta extends StatelessWidget {
  final Account conta;
  final AccountMonthSummary resumo;

  const _CartaoDaConta({required this.conta, required this.resumo});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ContasTokens.cardAlto,
        borderRadius: BorderRadius.circular(ContasTokens.raioCardAlto),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AvatarDaConta(
                conta: conta,
                tamanho: ContasTokens.avatarDetalhe,
                quadrado: true,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conta.nome,
                      style: ContasTokens.nomeGrande(ContasTokens.texto),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(conta.categoria.nome,
                        style: ContasTokens.rotuloTexto(ContasTokens.rotulo)),
                    if (conta.padrao) ...[
                      const SizedBox(height: 10),
                      const _ChipPadrao(),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: ContasTokens.linhaFina),
          LinhaDeValor(
            rotulo: 'Saldo Inicial',
            valor: Fmt.money(resumo.saldoInicial),
            corDoValor: ContasTokens.corDoValor(resumo.saldoInicial),
            padding: const EdgeInsets.only(top: 14),
          ),
        ],
      ),
    );
  }
}

class _ChipPadrao extends StatelessWidget {
  const _ChipPadrao();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ContasTokens.positivoSuave,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 14, color: ContasTokens.positivo),
          const SizedBox(width: 5),
          Text('Padrão',
              style: ContasTokens.rotuloPequeno(ContasTokens.positivo)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Movimentação
// ─────────────────────────────────────────────────────────────────────────────

class _Movimentacao extends StatelessWidget {
  final AccountMonthSummary resumo;
  final bool aberta;
  final VoidCallback onAlternar;

  const _Movimentacao({
    required this.resumo,
    required this.aberta,
    required this.onAlternar,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: TituloDeSecao(
            texto: 'MOVIMENTAÇÃO',
            aberta: aberta,
            onAlternar: onAlternar,
          ),
        ),
        AnimatedSize(
          duration: ContasTokens.troca,
          curve: ContasTokens.easeTroca,
          alignment: Alignment.topCenter,
          child: aberta
              ? Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: ContasTokens.card,
                    borderRadius:
                        BorderRadius.circular(ContasTokens.raioCard),
                  ),
                  child: Column(
                    children: [
                      _LinhaDeMovimento(
                        icone: Icons.arrow_downward,
                        cor: ContasTokens.positivo,
                        titulo: 'Receitas',
                        efetivado: resumo.receitasEfetivadas,
                        pendente: resumo.receitasPendentes,
                      ),
                      const Divider(height: 1, color: ContasTokens.linhaFina),
                      _LinhaDeMovimento(
                        icone: Icons.south_west,
                        cor: ContasTokens.positivo,
                        titulo: 'Transf. creditadas',
                        efetivado: resumo.transfCreditadasEfetivadas,
                        pendente: resumo.transfCreditadasPendentes,
                      ),
                      const Divider(height: 1, color: ContasTokens.linhaFina),
                      _LinhaDeMovimento(
                        icone: Icons.north_east,
                        cor: ContasTokens.negativo,
                        titulo: 'Transf. debitadas',
                        efetivado: resumo.transfDebitadasEfetivadas,
                        pendente: resumo.transfDebitadasPendentes,
                      ),
                      const Divider(height: 1, color: ContasTokens.linhaFina),
                      _LinhaDeMovimento(
                        icone: Icons.arrow_upward,
                        cor: ContasTokens.negativo,
                        titulo: 'Despesas',
                        efetivado: resumo.despesasEfetivadas,
                        pendente: resumo.despesasPendentes,
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _LinhaDeMovimento extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String titulo;
  final double efetivado;
  final double pendente;

  const _LinhaDeMovimento({
    required this.icone,
    required this.cor,
    required this.titulo,
    required this.efetivado,
    required this.pendente,
  });

  /// Zero fica branco. Pintar um zero de verde ou de coral sugere um
  /// movimento que não houve — e numa coluna de quatro linhas, três delas
  /// zeradas, é o que faz a tela parecer movimentada sem ter nada dentro.
  Color _corDe(double valor) => ContasTokens.corDoPapel(valor, cor);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$titulo. Efetivadas ${Fmt.money(efetivado)}. '
          'Pendentes ${Fmt.money(pendente)}.',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icone, size: 18, color: cor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo,
                        style: ContasTokens.rotuloTexto(ContasTokens.texto)),
                    const SizedBox(height: 3),
                    Text('Efetivadas',
                        style:
                            ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                    Text('Pendentes',
                        style:
                            ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // O espaço do título, para os dois valores casarem com
                  // "Efetivadas" e "Pendentes" linha a linha.
                  const SizedBox(height: 21),
                  Text(Fmt.money(efetivado),
                      style: ContasTokens.valorPequeno(_corDe(efetivado))),
                  Text(
                    Fmt.money(pendente),
                    style: ContasTokens.rotuloPequeno(
                        _corDe(pendente).withValues(alpha: 0.72)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Faixa de saldos
// ─────────────────────────────────────────────────────────────────────────────

class _FaixaDeSaldos extends StatelessWidget {
  final AccountMonthSummary resumo;
  const _FaixaDeSaldos({required this.resumo});

  @override
  Widget build(BuildContext context) {
    final saldo = resumo.saldoFinal;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: ContasTokens.faixaDoSaldo(saldo),
        borderRadius: BorderRadius.circular(ContasTokens.raioCardAlto),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Saldo final',
              style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: ContasTokens.troca,
            switchInCurve: ContasTokens.easeTroca,
            child: Text(
              Fmt.money(saldo),
              key: ValueKey(saldo),
              style: ContasTokens.valorGrande(ContasTokens.corDoValor(saldo)),
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: ContasTokens.linhaFina),
          LinhaDeValor(
            rotulo: 'Saldo previsto',
            valor: Fmt.money(resumo.saldoPrevisto),
            corDoValor: ContasTokens.corDoValor(resumo.saldoPrevisto),
          ),
          LinhaDeValor(
            rotulo: 'Saldo sem o inicial',
            valor: Fmt.money(resumo.saldoSemInicial),
            corDoValor: ContasTokens.corDoValor(resumo.saldoSemInicial),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Dados adicionais
// ─────────────────────────────────────────────────────────────────────────────

class _DadosAdicionais extends StatelessWidget {
  final Account conta;
  const _DadosAdicionais({required this.conta});

  @override
  Widget build(BuildContext context) {
    final texto = conta.dadosAdicionais?.trim();
    final vazio = texto == null || texto.isEmpty;

    return Container(
      padding: const EdgeInsets.all(ContasTokens.padCard),
      decoration: BoxDecoration(
        color: ContasTokens.card,
        borderRadius: BorderRadius.circular(ContasTokens.raioCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 20, color: ContasTokens.rotulo),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dados adicionais',
                    style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                const SizedBox(height: 3),
                Text(
                  vazio ? 'Nenhum' : texto,
                  style: ContasTokens.rotuloTexto(
                      vazio ? ContasTokens.apagado : ContasTokens.texto),
                ),
                if (conta.numero != null && conta.numero!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Número: ${conta.numero}',
                      style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                ],
                if (conta.chequeEspecial != 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Cheque especial: ${Fmt.money(conta.chequeEspecial)}',
                    style: ContasTokens.rotuloPequeno(ContasTokens.rotulo),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Atalhos
// ─────────────────────────────────────────────────────────────────────────────

class _AtalhosDaConta extends StatelessWidget {
  final Account conta;
  const _AtalhosDaConta({required this.conta});

  @override
  Widget build(BuildContext context) {
    final atalhos = atalhosDaConta(context, conta);

    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: atalhos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final a = atalhos[i];
          return Material(
            color: ContasTokens.card,
            borderRadius: BorderRadius.circular(ContasTokens.raioCard),
            child: InkWell(
              onTap: a.onTap,
              borderRadius: BorderRadius.circular(ContasTokens.raioCard),
              child: Container(
                width: 112,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(a.icone, size: 22, color: a.cor),
                    Text(
                      a.rotulo,
                      style: ContasTokens.rotuloPequeno(ContasTokens.texto),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
