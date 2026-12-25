// Efetivar, com o diálogo quando é preciso, e voltar para pendente.
//
// Um lugar só. O ícone de status da lista, o checkbox "Efetivada" do menu e
// o switch "Pendente" dos detalhes chamam estas funções — se a regra mudar,
// muda nos três ao mesmo tempo. A decisão em si é de settlement.dart; aqui
// ficam a conversa com o cliente e a operação que vai para a fila.
//
// Nenhuma das duas espera a rede: a linha muda na tela no mesmo quadro, e a
// SnackBar oferece "Desfazer".

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/settlement_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:uuid/uuid.dart';

/// O banco que efetiva. Os testes põem um de mentira aqui.
@visibleForTesting
SettlementGateway bancoDeEfetivacao = SettlementRepository();

/// Efetiva `t` na hora. Devolve a linha como ela passa a aparecer, ou null se o
/// cliente desistiu, se falta a conta ou se `t` ainda está gravando.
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
    mesNaTela: Get.isRegistered<SelectedMonthController>()
        ? Get.find<SelectedMonthController>().mesSelecionado.value
        : null,
  );

  final modo = switch (plano) {
    EfetivarDireto(:final modo) => modo,
    PerguntarOndeContabilizar() => await _perguntar(context, plano, tipo),
  };
  if (modo == null || !context.mounted) return null;

  final op = _operacaoDeEfetivar(t, modo);
  final foi = agirNaHora(
    context,
    operacao: op,
    feito: '${tipo.substantivo} efetivada',
    falhou: 'Não deu para efetivar.',
    cor: tipo.destaque,
    desfazer: () => _operacaoDeDesfazer(_como(op.mudanca), acao: 'desfazer'),
  );
  return foi ? TransactionModel.fromJson(_como(op.mudanca)) : null;
}

/// Volta uma efetivada para pendente, na hora e sem perguntar: o "Desfazer" é a
/// rede de proteção.
Future<TransactionModel?> voltarParaPendente(
  BuildContext context, {
  required TransactionModel t,
  required TransactionType tipo,
}) async {
  final op = _operacaoDeDesfazer(t.toLinha(), acao: _situacao);
  final foi = agirNaHora(
    context,
    operacao: op,
    feito: '${tipo.substantivo} voltou para pendente',
    falhou: 'Não deu para voltar para pendente.',
    cor: tipo.destaque,
    desfazer: () => _operacaoDeRefazer(t, _como(op.mudanca)),
  );
  return foi ? TransactionModel.fromJson(_como(op.mudanca)) : null;
}

/// O nome da ação do ícone de status: é por ele que a fila ignora o segundo
/// toque enquanto o primeiro está gravando.
const _situacao = 'situação';

/// A linha como a operação a deixou: a prevista e, depois, a do servidor.
Linha _como(Mudanca m) => m.linhas.single.depois!;

String _noServidor(String id) => Mudancas.instancia.idNoServidor(id);

Operacao _operacaoDeEfetivar(TransactionModel t, ModoDeEfetivacao modo) {
  final id = t.id!;
  return Operacao(
    _situacao,
    linhas: linhasAoEfetivar(
      t.toLinha(),
      modo,
      hoje: DateTime.now(),
      idProvisorio: const Uuid().v4(),
    ),
    gravar: () async =>
        [(await bancoDeEfetivacao.efetivar(_noServidor(id), modo)).toLinha()],
    jaGravada: () => _seHouver(bancoDeEfetivacao.efetivadaDe(_noServidor(id))),
  );
}

Operacao _operacaoDeDesfazer(Linha atual, {required String acao}) {
  final linhas = linhasAoDesfazer(atual);
  final id = atual['id'] as String;
  final original = linhas.single.depois!['id'] as String;
  return Operacao(
    acao,
    linhas: linhas,
    gravar: () async => [
      (await audited('voltar_a_pendente', desfazer: acao == 'desfazer',
              () => bancoDeEfetivacao.desfazer(_noServidor(id))))
          .toLinha()
    ],
    jaGravada: () => _seHouver(bancoDeEfetivacao.pendente(original)),
  );
}

/// O "Desfazer" de quem voltou para pendente: a efetivação volta como era.
Operacao _operacaoDeRefazer(TransactionModel efetivada, Linha pendente) {
  final id = pendente['id'] as String;
  return Operacao(
    'desfazer',
    linhas: [LinhaMudada(antes: pendente, depois: efetivada.toLinha())],
    gravar: () async => [
      (await audited('efetivar', desfazer: true,
              () => bancoDeEfetivacao.refazer(id, efetivada)))
          .toLinha()
    ],
    jaGravada: () => _seHouver(bancoDeEfetivacao.efetivadaDe(id)),
  );
}

Future<List<Linha?>?> _seHouver(Future<TransactionModel?> busca) async {
  final t = await busca;
  return t == null ? null : [t.toLinha()];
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

  final cs = Theme.of(context).colorScheme;
  final destaque = tipo.ehReceita ? cs.receita : cs.despesa;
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
          cor: destaque,
        ),
        _BotaoPilula(
          'Contabilizar em $mes',
          destaque,
          () => Navigator.of(ctx).pop(p.modoDoMesCorrente),
        ),
      ],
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
    final cs = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: cs.surfaceContainerLow,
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
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              texto,
              style: TextStyle(
                color: cs.onSurfaceVariant,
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
  final Color cor;

  const _BotaoTexto(this.rotulo, this.aoTocar, {required this.cor});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: aoTocar,
        style: TextButton.styleFrom(
          foregroundColor: cor,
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
          foregroundColor: Theme.of(context).colorScheme.surface,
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
