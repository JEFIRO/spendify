// Diálogos e folhas do módulo "Contas": arquivar, excluir, ajustar saldo e
// configurar a ordem.
//
// Ficam fora das telas porque três delas abrem os mesmos diálogos — a lista, o
// card e a tela de detalhes. Uma cópia só, um texto só.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/money_field.dart';

/// A moldura das folhas do módulo: cantos 28, alça no topo, fundo elevado.
///
/// [esquema] é das telas claras (Cartões): sem ele, valem as cores do módulo.
Future<T?> abrirFolhaDoModulo<T>(
  BuildContext context, {
  required Widget Function(BuildContext) conteudo,
  double alturaInicial = 0.85,
  bool rolavel = true,
  ColorScheme? esquema,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: esquema?.surfaceContainer ?? ContasTokens.folha,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => rolavel
        ? DraggableScrollableSheet(
            initialChildSize: alturaInicial,
            minChildSize: 0.4,
            maxChildSize: 0.95,
            expand: false,
            builder: (c, _) => conteudo(c),
          )
        : conteudo(ctx),
  );
}

/// A alça de arrastar, no topo da folha.
class AlcaDaFolha extends StatelessWidget {
  final ColorScheme? esquema;
  const AlcaDaFolha({super.key, this.esquema});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        decoration: BoxDecoration(
          color: esquema?.outlineVariant ?? const Color(0xFF3A3A3A),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Diálogo escuro padrão do módulo.
Future<bool> perguntar(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String rotuloConfirmar,
  Color corConfirmar = ContasTokens.azul,
  ColorScheme? esquema,
}) async {
  final corDoTexto = esquema?.onSurface ?? ContasTokens.texto;
  final corDoRotulo = esquema?.onSurfaceVariant ?? ContasTokens.rotulo;
  final resposta = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: esquema?.surfaceContainerLow ?? ContasTokens.popup,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
      ),
      title: Text(titulo, style: ContasTokens.nomeDaConta(corDoTexto)),
      content: Text(texto, style: ContasTokens.rotuloTexto(corDoRotulo)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancelar', style: ContasTokens.botao(corDoRotulo)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(rotuloConfirmar,
              style: ContasTokens.botao(corConfirmar)),
        ),
      ],
    ),
  );
  return resposta ?? false;
}

/// Informação simples, um botão só.
Future<void> explicar(
  BuildContext context, {
  required String titulo,
  required String texto,
  ColorScheme? esquema,
}) {
  final corDoTexto = esquema?.onSurface ?? ContasTokens.texto;
  final corDoRotulo = esquema?.onSurfaceVariant ?? ContasTokens.rotulo;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: esquema?.surfaceContainerLow ?? ContasTokens.popup,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
      ),
      title: Text(titulo, style: ContasTokens.nomeDaConta(corDoTexto)),
      content: Text(texto, style: ContasTokens.rotuloTexto(corDoRotulo)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Entendi',
              style: ContasTokens.botao(esquema?.primary ?? ContasTokens.azul)),
        ),
      ],
    ),
  );
}

// ── Arquivar ─────────────────────────────────────────────────────────────────

Future<void> confirmarArquivamento(BuildContext context, Account conta) async {
  final ok = await perguntar(
    context,
    titulo: 'Arquivar ${conta.nome}?',
    texto: 'A conta sai da lista, mas as movimentações dela continuam no '
        'histórico e nos meses já fechados. Nada é apagado, e dá para '
        'desarquivar depois.',
    rotuloConfirmar: 'Arquivar',
  );
  if (ok) unawaited(AccountsMonthController.instancia.arquivar(conta));
}

// ── Excluir ──────────────────────────────────────────────────────────────────

Future<void> confirmarExclusao(BuildContext context, Account conta) async {
  final ok = await perguntar(
    context,
    titulo: 'Excluir ${conta.nome}?',
    texto: 'As movimentações NÃO são apagadas: elas ficam no histórico, mas '
        'sem conta de origem — e param de contar no saldo de qualquer conta. '
        'Isso não pode ser desfeito.\n\n'
        'Para tirar a conta da lista sem mexer nos saldos, use Arquivar.',
    rotuloConfirmar: 'Excluir',
    corConfirmar: ContasTokens.negativo,
  );
  if (!ok) return;
  unawaited(AccountsMonthController.instancia.excluir(conta));
  // A tela de detalhes não sobrevive à conta que ela mostra.
  if (Get.currentRoute.contains('ContaDetalhesScreen')) Get.back<void>();
}

// ── Ajustar saldo ────────────────────────────────────────────────────────────

/// O usuário diz quanto a conta tem hoje; a diferença vai para o saldo
/// inicial. Nenhuma movimentação é inventada para fechar a conta — é a única
/// forma de corrigir sem sujar o extrato.
Future<void> abrirAjusteDeSaldo(BuildContext context, Account conta) async {
  final ctrl = AccountsMonthController.instancia;
  final resumo = ctrl.resumoDe(conta);
  final campo = TextEditingController(text: textoDeMoeda(resumo.saldoFinal));

  final confirmou = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ContasTokens.popup,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
      ),
      title: Text('Ajustar saldo',
          style: ContasTokens.nomeDaConta(ContasTokens.texto)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quanto ${conta.nome} tem de verdade ao fim deste mês? A '
            'diferença entra no Saldo Inicial da conta — o extrato não ganha '
            'movimentação nenhuma.',
            style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: ContasTokens.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: CampoDeMoeda(
              controller: campo,
              semanticaLabel: 'Saldo real da conta',
              estilo: ContasTokens.valor(ContasTokens.texto),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Calculado agora: ${Fmt.money(resumo.saldoFinal)}',
            style: ContasTokens.rotuloPequeno(ContasTokens.apagado),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancelar', style: ContasTokens.botao(ContasTokens.rotulo)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text('Ajustar', style: ContasTokens.botao(ContasTokens.azul)),
        ),
      ],
    ),
  );

  if (confirmou == true) {
    unawaited(ctrl.ajustarSaldo(conta, valorDeMoeda(campo.text)));
  }
  campo.dispose();
}

// ── Configurar ordem ─────────────────────────────────────────────────────────

/// A ordem arrastada aqui vale para o app inteiro: a lista, o seletor de conta
/// dos lançamentos e o detalhamento leem todos o mesmo `sort_order`.
Future<void> abrirConfigurarOrdem(BuildContext context) {
  // A folha nasce do tamanho do que ela carrega. Com três contas, uma folha
  // de 70% da tela abriria com um vão vazio entre a última linha e o botão.
  final contas = AccountsMonthController.instancia.contas.length;
  final tela = MediaQuery.sizeOf(context).height;
  final preciso = 196 + contas * 72 + 132;
  final altura = (preciso / tela).clamp(0.4, 0.85);

  return abrirFolhaDoModulo<void>(
    context,
    alturaInicial: altura,
    conteudo: (ctx) => FolhaDeOrdem<Account>(
      itens: AccountsMonthController.instancia.contas,
      chaveDe: (c) => c.id ?? c.nome,
      nomeDe: (c) => c.nome,
      detalheDe: (c) => c.categoria.nome,
      retratoDe: (c) => AvatarDaConta(conta: c, tamanho: 36),
      aoSalvar: AccountsMonthController.instancia.reordenar,
    ),
  );
}

/// A lista de arrastar. Contas e Cartões usam a mesma.
class FolhaDeOrdem<T> extends StatefulWidget {
  final List<T> itens;
  final String Function(T) chaveDe;
  final String Function(T) nomeDe;
  final String Function(T) detalheDe;
  final Widget Function(T) retratoDe;
  final void Function(List<T>) aoSalvar;
  final ColorScheme? esquema;

  const FolhaDeOrdem({
    super.key,
    required this.itens,
    required this.chaveDe,
    required this.nomeDe,
    required this.detalheDe,
    required this.retratoDe,
    required this.aoSalvar,
    this.esquema,
  });

  @override
  State<FolhaDeOrdem<T>> createState() => _FolhaDeOrdemState<T>();
}

class _FolhaDeOrdemState<T> extends State<FolhaDeOrdem<T>> {
  late final List<T> _ordem = List<T>.from(widget.itens);

  @override
  Widget build(BuildContext context) {
    final cs = widget.esquema;
    final corDoTexto = cs?.onSurface ?? ContasTokens.texto;
    final corDoRotulo = cs?.onSurfaceVariant ?? ContasTokens.rotulo;
    final corDaAcao = cs?.primary ?? ContasTokens.azul;
    final corSobreAcao = cs?.onPrimary ?? const Color(0xFF101010);

    return Column(
      children: [
        AlcaDaFolha(esquema: cs),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Configurar ordem',
                  style: ContasTokens.nomeGrande(corDoTexto)),
              const SizedBox(height: 6),
              Text(
                'Arraste para reordenar. A ordem vale em todo o app.',
                style: ContasTokens.rotuloTexto(corDoRotulo),
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: _ordem.length,
            onReorder: (de, para) => setState(() {
              final destino = para > de ? para - 1 : para;
              final item = _ordem.removeAt(de);
              _ordem.insert(destino, item);
            }),
            proxyDecorator: (child, _, animacao) => Material(
              color: Colors.transparent,
              child: child,
            ),
            itemBuilder: (_, i) {
              final c = _ordem[i];
              return Container(
                key: ValueKey(widget.chaveDe(c)),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: cs?.surfaceContainerLow ?? ContasTokens.card,
                  borderRadius: BorderRadius.circular(ContasTokens.raioCard),
                ),
                child: Row(
                  children: [
                    widget.retratoDe(c),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.nomeDe(c),
                              style: ContasTokens.rotuloTexto(corDoTexto)),
                          Text(widget.detalheDe(c),
                              style: ContasTokens.rotuloPequeno(corDoRotulo)),
                        ],
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle,
                            color: corDoRotulo, size: 22),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: corDaAcao,
                  foregroundColor: corSobreAcao,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                onPressed: () {
                  widget.aoSalvar(_ordem);
                  Navigator.of(context).pop();
                },
                child: Text('Salvar ordem',
                    style: ContasTokens.botao(corSobreAcao)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
