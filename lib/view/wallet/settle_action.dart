// Efetivar, com o diálogo quando é preciso, e desfazer.
//
// Um lugar só. O ícone de status da lista, o checkbox "Efetivada" do menu e
// o switch "Pendente" dos detalhes chamam esta função — se a regra mudar,
// muda nos três ao mesmo tempo. A decisão em si é de settlement.dart; aqui
// ficam a conversa com o cliente e o aviso de que deu certo.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:spendify/data/repositories/settlement_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/settlement.dart';

const _fundoDoDialogo = Color(0xFF1E1E1E);
const _cinzaTexto = Color(0xFFB0B0B0);

final _repo = SettlementRepository();

/// Efetiva `t`. Devolve a linha que passou a valer, ou null se o cliente
/// desistiu ou algo falhou — a tela só recarrega quando volta algo.
Future<TransactionModel?> efetivar(
  BuildContext context, {
  required TransactionModel t,
  required TransactionType tipo,
}) async {
  // A mesma exigência da tela "A confirmar". Sem ela, a despesa entrava no mês
  // sem sair de conta nenhuma e o saldo deixava de bater.
  if (!t.temDestino) {
    _avisar(
      context,
      tipo.ehReceita
          ? 'Falta a conta. Toque em Editar e escolha onde isso entra.'
          : 'Falta a conta. Toque em Editar e escolha de onde isso sai.',
    );
    return null;
  }

  final plano = decidirEfetivacao(
    vencimento: t.dueDate ?? t.date,
    hoje: DateTime.now(),
    ehFixa: t.ehFixa,
  );

  final modo = switch (plano) {
    EfetivarDireto(:final modo) => modo,
    PerguntarOndeContabilizar() => await _perguntar(context, plano, tipo),
  };
  if (modo == null) return null;

  try {
    final nova = await _repo.efetivar(t.id!, modo);
    await HapticFeedback.lightImpact();
    if (context.mounted) _avisarEfetivada(context, nova, tipo);
    return nova;
  } catch (e) {
    debugPrint('efetivar: $e');
    if (context.mounted) {
      _avisar(context, 'Não deu para efetivar. Tente de novo.');
    }
    return null;
  }
}

/// Volta uma efetivada para pendente, com confirmação.
Future<TransactionModel?> voltarParaPendente(
  BuildContext context, {
  required TransactionModel t,
  required TransactionType tipo,
}) async {
  final confirmou = await showDialog<bool>(
    context: context,
    builder: (ctx) => _Dialogo(
      titulo: 'Voltar para pendente?',
      texto: 'O valor sai do saldo da conta e ${tipo.artigoSubstantivo} volta '
          'a contar como ${tipo.ehReceita ? 'prevista' : 'previsto'}.',
      acoes: [
        _BotaoTexto('Cancelar', () => Navigator.of(ctx).pop(false)),
        _BotaoPilula('Voltar para pendente', tipo.destaque,
            () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  if (confirmou != true) return null;

  try {
    final volta = await _repo.desfazer(t.id!);
    await HapticFeedback.lightImpact();
    return volta;
  } catch (e) {
    debugPrint('voltarParaPendente: $e');
    if (context.mounted) {
      _avisar(context, 'Não deu para desfazer. Tente de novo.');
    }
    return null;
  }
}

/// O diálogo da seção 2(b): onde essa efetivação vai contar.
Future<ModoDeEfetivacao?> _perguntar(
  BuildContext context,
  PerguntarOndeContabilizar p,
  TransactionType tipo,
) {
  final nomeDoMes = DateFormat.MMMM('pt_BR').format(p.mesSelecionado);
  // O mês entra como nome próprio no botão: "Contabilizar em Fevereiro".
  final mes = '${nomeDoMes[0].toUpperCase()}${nomeDoMes.substring(1)}';
  final fixo = p.ehFixa
      ? ' Como essa é uma transação fixa, se você preferir contabilizar este '
          'mês, ela será excluída apenas no mês do vencimento e uma transação '
          'será lançada este mês representando essa efetivação.'
      : '';

  return showDialog<ModoDeEfetivacao>(
    context: context,
    // Tocar fora fecha sem efetivar: a saída silenciosa não pode mexer no
    // dinheiro de ninguém.
    barrierDismissible: true,
    builder: (ctx) => _Dialogo(
      titulo: 'Contabilizar no mês da efetivação?',
      texto: 'Essa transação vence em outro mês. Para contabilizar no mês de '
          'vencimento, a data da efetivação deve ser no mesmo mês.$fixo',
      acoes: [
        _BotaoTexto(
          'Contabilizar no vencimento',
          () => Navigator.of(ctx).pop(ModoDeEfetivacao.vencimento),
          cor: tipo.destaque,
        ),
        _BotaoPilula(
          'Contabilizar em $mes',
          tipo.destaque,
          () => Navigator.of(ctx).pop(p.modoDoMesCorrente),
        ),
      ],
    ),
  );
}

void _avisarEfetivada(
    BuildContext context, TransactionModel nova, TransactionType tipo) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(SnackBar(
    content: Text('${tipo.substantivo} efetivada'),
    duration: const Duration(seconds: 5),
    behavior: SnackBarBehavior.floating,
    action: SnackBarAction(
      label: 'Desfazer',
      textColor: tipo.destaque,
      onPressed: () async {
        try {
          await _repo.desfazer(nova.id!);
          _aoDesfazer?.call();
        } catch (e) {
          debugPrint('desfazer: $e');
        }
      },
    ),
  ));
}

/// Quem está na tela diz o que fazer depois do "Desfazer". É um ponteiro só
/// porque só existe uma tela por vez mostrando a SnackBar.
VoidCallback? _aoDesfazer;

/// Quem está na frente recebe o "Desfazer": a lista enquanto é ela a tela
/// aberta, a de detalhes enquanto está por cima. Devolve o anterior, para a
/// tela de cima restaurar ao sair.
VoidCallback? assumirDesfazer(VoidCallback? f) {
  final antes = _aoDesfazer;
  _aoDesfazer = f;
  return antes;
}

set aoDesfazerEfetivacao(VoidCallback? f) => _aoDesfazer = f;

void _avisar(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(texto),
      behavior: SnackBarBehavior.floating,
    ));
}

// ── Peças do diálogo ───────────────────────────────────────────────────────

class _Dialogo extends StatelessWidget {
  final String titulo;
  final String texto;
  final List<Widget> acoes;

  const _Dialogo({
    required this.titulo,
    required this.texto,
    required this.acoes,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _fundoDoDialogo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              texto,
              style: const TextStyle(
                color: _cinzaTexto,
                fontSize: 15,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            // Empilhados: "Contabilizar no vencimento" não cabe ao lado do
            // outro em tela estreita, e quebrar a linha de um botão é pior
            // do que dar a cada um a sua.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in acoes.reversed) ...[
                  a,
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BotaoTexto extends StatelessWidget {
  final String rotulo;
  final VoidCallback aoTocar;
  final Color? cor;

  const _BotaoTexto(this.rotulo, this.aoTocar, {this.cor});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: aoTocar,
        style: TextButton.styleFrom(
          foregroundColor: cor ?? _cinzaTexto,
          minimumSize: const Size.fromHeight(48),
        ),
        child: Text(rotulo, style: const TextStyle(fontSize: 15)),
      );
}

class _BotaoPilula extends StatelessWidget {
  final String rotulo;
  final Color cor;
  final VoidCallback aoTocar;

  const _BotaoPilula(this.rotulo, this.cor, this.aoTocar);

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: aoTocar,
        style: FilledButton.styleFrom(
          backgroundColor: cor,
          foregroundColor: const Color(0xFF0A0A0A),
          minimumSize: const Size.fromHeight(48),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        child: Text(
          rotulo,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      );
}
