// O menu do item (more_vert) e os sheets que ele abre.
//
// O checkbox "Efetivada" daqui chama a MESMA função da seção 2 que o ícone
// de status da lista e o switch dos detalhes: um só caminho para efetivar,
// com o mesmo diálogo quando o vencimento é de outro mês.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/series_edit.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/view/wallet/new_entry_sheets.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:uuid/uuid.dart';

const _cinza = Color(0xFFB0B0B0);

final _repo = TransactionRepository();

/// Abre o menu junto do botão que o chamou.
Future<void> abrirMenuDoLancamento(
  BuildContext context, {
  required Offset onde,
  required TransactionModel t,
  required TransactionType tipo,

  /// A lixeira da tela de detalhes chama o mesmo caminho de exclusão, sem
  /// passar pelo menu: a pergunta de escopo das fixas é a mesma.
  bool soExcluir = false,
}) async {
  if (soExcluir) {
    await _excluir(context, t, tipo);
    return;
  }
  final cs = Theme.of(context).colorScheme;
  final efetivada = t.confirmationStatus == 'confirmed';
  final tela = MediaQuery.of(context).size;

  final escolha = await showMenu<String>(
    context: context,
    color: cs.surfaceContainerLow,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    position: RelativeRect.fromLTRB(onde.dx, onde.dy, tela.width - onde.dx, 0),
    items: [
      _item(cs, 'editar', PhosphorIconsLight.pencilSimple, 'Editar'),
      _item(cs, 'excluir', PhosphorIconsLight.trash, 'Excluir'),
      _item(cs, 'valor', PhosphorIconsLight.currencyCircleDollar, 'Alterar valor'),
      _item(cs, 'duplicar', PhosphorIconsLight.copy, 'Duplicar',
          sufixo: Icon(PhosphorIconsLight.caretRight,
              color: cs.onSurfaceVariant, size: 16)),
      _item(cs, 'parcial', PhosphorIconsLight.chartPieSlice,
          tipo.ehReceita ? 'Recebimento parcial' : 'Pagamento parcial'),
      _item(cs, 'reembolso', PhosphorIconsLight.arrowUDownLeft,
          'Transformar em reembolso'),
      PopupMenuItem<String>(
        value: 'efetivada',
        child: Row(
          children: [
            Icon(PhosphorIconsLight.checkCircle, color: cs.onSurfaceVariant, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Efetivada',
                  style: TextStyle(color: cs.onSurface, fontSize: 15)),
            ),
            // Só mostra o estado: quem muda é o toque no próprio item, para
            // não haver dois alvos fazendo a mesma coisa.
            Icon(
              efetivada ? Icons.check_box : Icons.check_box_outline_blank,
              color: efetivada ? (tipo.ehReceita ? cs.receita : cs.despesa) : cs.onSurfaceVariant,
              size: 20,
            ),
          ],
        ),
      ),
    ],
  );

  if (escolha == null || !context.mounted) return;

  switch (escolha) {
    case 'editar':
      await abrirEdicao(context, t, tipo);
    case 'excluir':
      await _excluir(context, t, tipo);
    case 'valor':
      await _alterarValor(context, t, tipo);
    case 'duplicar':
      await _duplicar(context, t, tipo);
    case 'parcial':
      await _parcial(context, t, tipo);
    case 'reembolso':
      _reembolso(context, t, tipo);
    case 'efetivada':
      if (efetivada) {
        await voltarParaPendente(context, t: t, tipo: tipo);
      } else {
        await efetivar(context, t: t, tipo: tipo);
      }
  }
}

/// Abre a tela de lançamento preenchida com `t`, para corrigi-la.
///
/// É a mesma tela do lançamento novo: o cliente corrige onde criou, com os
/// mesmos campos no mesmo lugar. Devolve true se algo foi gravado.
Future<bool> abrirEdicao(
    BuildContext context, TransactionModel t, TransactionType tipo) async {
  final salvou = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      settings: const RouteSettings(name: '/NewEntryScreen'),
      builder: (_) => NewEntryScreen(tipo: tipo, editando: t),
      fullscreenDialog: true,
    ),
  );
  return salvou == true;
}

PopupMenuItem<String> _item(ColorScheme cs, String valor, IconData icone, String rotulo,
        {Widget? sufixo}) =>
    PopupMenuItem<String>(
      value: valor,
      child: Row(
        children: [
          Icon(icone, color: cs.onSurfaceVariant, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(rotulo,
                style: TextStyle(color: cs.onSurface, fontSize: 15)),
          ),
          if (sufixo != null) sufixo,
        ],
      ),
    );

// ── Excluir ────────────────────────────────────────────────────────────────

Future<void> _excluir(
    BuildContext context, TransactionModel t, TransactionType tipo) async {
  var alvos = [t];

  if (t.ehFixa) {
    final escolha = await escolherNaSerie(context, t, tipo,
        titulo: 'Excluir ${tipo.artigoSubstantivo}');
    if (escolha == null) return;
    final (escopo, serie) = escolha;
    alvos = switch (escopo) {
      AlcanceDaEdicao.soEsta => [t],
      AlcanceDaEdicao.estaEAsProximas => [
          for (final o in serie)
            if (!o.date.isBefore(t.date)) o
        ],
      AlcanceDaEdicao.todas => serie,
    };
  } else {
    final ok = await _confirmar(
      context,
      titulo: 'Excluir ${tipo.artigoSubstantivo}?',
      texto: 'Ela sai da lista e do saldo.',
      acao: 'Excluir',
    );
    if (ok != true) return;
  }
  if (!context.mounted) return;

  mudarNaHora(
    context,
    'excluir',
    [for (final o in alvos) LinhaMudada(antes: o.toLinha())],
    feito: '${tipo.substantivo} excluída',
    falhou: 'Não deu para excluir.',
    cor: tipo.destaque,
  );
}

// ── Alterar valor ──────────────────────────────────────────────────────────

Future<void> _alterarValor(
    BuildContext context, TransactionModel t, TransactionType tipo) async {
  final novo = await abrirCalculadora(context,
      inicial: t.amount, destaque: tipo.destaque);
  if (novo == null || novo <= 0 || !context.mounted) return;

  var alvos = [t];
  if (t.ehFixa) {
    final escolha = await escolherNaSerie(context, t, tipo,
        titulo: 'Alterar valor', semTodas: true);
    if (escolha == null || !context.mounted) return;
    final (escopo, serie) = escolha;
    alvos = [
      t,
      ...ocorrenciasAlcancadas(alcance: escopo, serie: serie, atual: t),
    ];
  }

  mudarNaHora(
    context,
    'corrigir',
    [
      for (final o in alvos)
        LinhaMudada(
          antes: o.toLinha(),
          depois: corrigida(o.toLinha(), {'amount': novo}),
        ),
    ],
    feito: 'Valor alterado',
    falhou: 'Não deu para alterar o valor.',
    cor: tipo.destaque,
  );
}

// ── Duplicar ───────────────────────────────────────────────────────────────

Future<void> _duplicar(
    BuildContext context, TransactionModel t, TransactionType tipo) async {
  final quando = await abrirSheet<DateTime>(
    context,
    titulo: 'Duplicar para',
    construir: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _opcao(ctx, 'Hoje', () => DateTime.now()),
        _opcao(ctx, 'Próximo mês', () {
          final h = DateTime.now();
          return DateTime(h.year, h.month + 1, t.date.day);
        }),
        ListTile(
          leading: const Icon(PhosphorIconsLight.calendarBlank, color: _cinza),
          title: const Text('Escolher data',
              style: TextStyle(color: Colors.white)),
          onTap: () async {
            final d = await showDatePicker(
              context: ctx,
              initialDate: DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
              builder: (c, filho) => Theme(
                data: ThemeData.dark().copyWith(
                  colorScheme: ColorScheme.dark(primary: tipo.destaque),
                ),
                child: filho!,
              ),
            );
            if (ctx.mounted) Navigator.of(ctx).pop(d);
          },
        ),
      ],
    ),
  );
  if (quando == null || !context.mounted) return;

  final copia = TransactionModel(
    id: const Uuid().v4(),
    userId: t.userId,
    amount: t.amount,
    description: t.description,
    type: t.type,
    category: t.category,
    subcategory: t.subcategory,
    tags: t.tags,
    notes: t.notes,
    date: quando,
    dueDate: quando,
    accountId: t.accountId,
    cardId: t.cardId,
    paymentMethod: t.cardId == null ? null : 'credit',
    // A cópia nasce pendente: duplicar é agendar de novo, não dar por
    // feito o que ainda não aconteceu.
    confirmationStatus: 'pending',
    source: 'manual',
  );
  mudarNaHora(
    context,
    'duplicar',
    [LinhaMudada(depois: copia.toLinha())],
    feito: '${tipo.substantivo} duplicada para '
        '${DateFormat('dd/MM/yyyy').format(quando)}',
    falhou: 'Não deu para duplicar.',
    cor: tipo.destaque,
  );
}

Widget _opcao(BuildContext ctx, String rotulo, DateTime Function() quando) =>
    ListTile(
      leading: const Icon(PhosphorIconsLight.copy, color: _cinza),
      title: Text(rotulo, style: const TextStyle(color: Colors.white)),
      onTap: () => Navigator.of(ctx).pop(quando()),
    );

// ── Recebimento parcial ────────────────────────────────────────────────────

Future<void> _parcial(
    BuildContext context, TransactionModel t, TransactionType tipo) async {
  final recebido =
      await abrirCalculadora(context, inicial: 0, destaque: tipo.destaque);
  if (recebido == null || recebido <= 0 || !context.mounted) return;

  if (recebido >= t.amount) {
    _avisar(context,
        'Esse valor cobre tudo. Use "Efetivada" para dar por ${tipo.ehReceita ? 'recebida' : 'paga'}.');
    return;
  }

  final hoje = DateTime.now();
  // A parte que entrou nasce efetivada hoje; o resto continua esperando,
  // com o mesmo vencimento. Duas linhas, porque são dois fatos.
  final parte = TransactionModel(
    id: const Uuid().v4(),
    userId: t.userId,
    amount: recebido,
    description: '${t.description} (parcial)',
    type: t.type,
    category: t.category,
    subcategory: t.subcategory,
    tags: t.tags,
    notes: t.notes,
    date: hoje,
    dueDate: t.dueDate ?? t.date,
    settledDate: hoje,
    accountId: t.accountId,
    cardId: t.cardId,
    paymentMethod: t.cardId == null ? null : 'credit',
    confirmationStatus: 'confirmed',
    source: 'manual',
  );
  mudarNaHora(
    context,
    'corrigir',
    [
      LinhaMudada(depois: parte.toLinha()),
      LinhaMudada(
        antes: t.toLinha(),
        depois: corrigida(t.toLinha(), {'amount': t.amount - recebido}),
      ),
    ],
    feito: 'Parcial registrada. O restante segue pendente.',
    falhou: 'Não deu para registrar a parcial.',
    cor: tipo.destaque,
  );
}

// ── Reembolso ──────────────────────────────────────────────────────────────

/// Reembolso é devolução, não ganho: a linha continua no saldo e sai das
/// estatísticas. Vale na hora, e o "Desfazer" devolve.
void _reembolso(
    BuildContext context, TransactionModel t, TransactionType tipo) {
  final virar = !t.isRefund;
  mudarNaHora(
    context,
    'corrigir',
    [
      LinhaMudada(
        antes: t.toLinha(),
        depois: corrigida(t.toLinha(), {
          'is_refund': virar,
          if (virar) 'count_in_stats': false,
        }),
      ),
    ],
    feito: virar
        ? 'Virou reembolso: segue no saldo e sai das estatísticas'
        : 'Reembolso desfeito',
    falhou: 'Não deu para marcar.',
    cor: tipo.destaque,
  );
}

// ── Peças ──────────────────────────────────────────────────────────────────

/// Pergunta até onde vai a mudança e já busca a série enquanto o cliente
/// escolhe: quando ele tocar, as outras ocorrências estão na mão.
Future<(AlcanceDaEdicao, List<TransactionModel>)?> escolherNaSerie(
  BuildContext context,
  TransactionModel t,
  TransactionType tipo, {
  required String titulo,
  bool semTodas = false,
}) async {
  final serie = _repo.daSerie(t.recurrenceId!)..ignore();
  final escopo =
      await escolherAlcance(context, tipo, titulo: titulo, semTodas: semTodas);
  if (escopo == null) return null;
  if (!escopo.vaiAlemDesta) return (escopo, const <TransactionModel>[]);
  try {
    return (escopo, await serie);
  } catch (e) {
    debugPrint('série: $e');
    if (context.mounted) {
      _avisar(context, 'Não deu para ler as outras. Confira a conexão.');
    }
    return null;
  }
}

Future<AlcanceDaEdicao?> escolherAlcance(
  BuildContext context,
  TransactionType tipo, {
  required String titulo,
  bool semTodas = false,
}) =>
    abrirSheet<AlcanceDaEdicao>(
      context,
      titulo: titulo,
      construir: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Esta é uma conta fixa. Até onde a mudança vale?',
              style: TextStyle(color: _cinza, fontSize: 14),
            ),
          ),
          for (final e in AlcanceDaEdicao.values)
            if (!(semTodas && e == AlcanceDaEdicao.todas))
              ListTile(
                title:
                    Text(e.rotulo, style: const TextStyle(color: Colors.white)),
                onTap: () => Navigator.of(ctx).pop(e),
              ),
        ],
      ),
    );

Future<bool?> _confirmar(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String acao,
}) {
  final cs = Theme.of(context).colorScheme;
  return showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo,
                  style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 20,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Text(texto,
                  style: TextStyle(
                      color: cs.onSurfaceVariant, fontSize: 15, height: 1.45)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.despesa,
                      foregroundColor: cs.surface,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                    ),
                    child: Text(acao),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
}

void _avisar(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(texto),
      behavior: SnackBarBehavior.floating,
    ));
}
