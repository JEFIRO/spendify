// A confirmar — nada aqui vale ainda.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/pending_controller.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/accounts/account_label.dart';

/// Devolve sempre a mesma instância. O contador do Perfil observa este
/// controller; se a tela criasse outro por cima, o número do Perfil
/// continuaria preso ao antigo e pararia de atualizar.
PendingController pendingController() => Get.isRegistered<PendingController>()
    ? Get.find<PendingController>()
    : Get.put(PendingController());

/// Stateful pelo mesmo motivo de MyAdviceScreen: o controller é único, para
/// o contador do Perfil observar um só, então `onInit` roda uma vez na vida
/// do app. Sem o `initState` daqui, uma pendente criada depois — por um SMS,
/// por uma conta fixa gerada hoje — não apareceria até o app reiniciar.
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  @override
  void initState() {
    super.initState();
    pendingController().carregar();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = pendingController();
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('A confirmar',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      bottomNavigationBar: Obx(() {
        if (ctrl.pendentes.isEmpty) return const SizedBox.shrink();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: () => _confirmarTodas(context, ctrl, cores),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColor.primary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                ),
                child: Text('Confirmar todas (${ctrl.quantidade})',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        );
      }),
      body: Obx(() {
        if (ctrl.carregando.value && ctrl.pendentes.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (ctrl.pendentes.isEmpty) {
          return FinVazioPuxavel(
            emoji: '✅',
            texto: 'Nada esperando confirmação.\n'
                'O que o app adivinhar aparece aqui antes de valer.',
            cores: cores,
            aoPuxar: ctrl.carregar,
          );
        }
        return RefreshIndicator(
          onRefresh: ctrl.carregar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              _Aviso(ctrl: ctrl, cores: cores),
              const SizedBox(height: 18),
              ...ctrl.pendentes.map((t) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LinhaPendente(t: t, ctrl: ctrl, cores: cores),
                  )),
            ],
          ),
        );
      }),
    );
  }
}

class _Aviso extends StatelessWidget {
  final PendingController ctrl;
  final FinCores cores;
  const _Aviso({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => _conteudo(context));

  Widget _conteudo(BuildContext context) {
    final semDestino =
        ctrl.pendentes.where((t) => !ctrl.temDestino(t)).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColor.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColor.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${ctrl.quantidade} esperando você',
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Nada disso entrou no seu saldo nem no total do mês. Só vale '
            'depois que você confirmar.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (ctrl.totalSaidas > 0)
                Expanded(
                  child: _Numero(
                    rotulo: 'Sai',
                    valor: ctrl.totalSaidas,
                    cor: AppColor.expense,
                    cores: cores,
                  ),
                ),
              if (ctrl.totalEntradas > 0)
                Expanded(
                  child: _Numero(
                    rotulo: 'Entra',
                    valor: ctrl.totalEntradas,
                    cor: AppColor.income,
                    cores: cores,
                  ),
                ),
            ],
          ),
          if (semDestino > 0) ...[
            const SizedBox(height: 10),
            Text(
              semDestino == 1
                  ? '1 delas ainda não tem conta ou cartão. Toque em Ajustar '
                      'para dizer de onde sai.'
                  : '$semDestino delas ainda não têm conta ou cartão. '
                      'Toque em Ajustar para dizer de onde saem.',
              style: const TextStyle(
                  color: AppColor.expense, fontSize: 12, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _Numero extends StatelessWidget {
  final String rotulo;
  final double valor;
  final Color cor;
  final FinCores cores;
  const _Numero({
    required this.rotulo,
    required this.valor,
    required this.cor,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: TextStyle(color: cores.apagado, fontSize: 12)),
          const SizedBox(height: 2),
          Text(Fmt.money(valor),
              style: TextStyle(
                  color: cor, fontSize: 18, fontWeight: FontWeight.w700)),
        ],
      );
}

class _LinhaPendente extends StatelessWidget {
  final TransactionModel t;
  final PendingController ctrl;
  final FinCores cores;

  const _LinhaPendente({
    required this.t,
    required this.ctrl,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) {
    final entrada = t.type == 'income';
    final cor = entrada ? AppColor.income : AppColor.expense;
    final semDestino = !ctrl.temDestino(t);

    String destino() {
      if (t.cardId != null) {
        final c = ctrl.cartoes.firstWhereOrNull((x) => x.id == t.cardId);
        return c?.name ?? 'Cartão';
      }
      if (t.accountId != null) {
        final a = ctrl.contas.firstWhereOrNull((x) => x.id == t.accountId);
        return a?.name ?? 'Conta';
      }
      return 'sem conta ou cartão';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: semDestino
                ? AppColor.expense.withValues(alpha: 0.5)
                : cores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.description,
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      '${ctrl.origem(t)} · ${Fmt.dayMonth(t.date)} · '
                      '${t.category}',
                      style: TextStyle(color: cores.apagado, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      destino(),
                      style: TextStyle(
                        color: semDestino ? AppColor.expense : cores.apagado,
                        fontSize: 12,
                        fontWeight:
                            semDestino ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${entrada ? '+' : '−'} ${Fmt.money(t.amount)}',
                style: TextStyle(
                    color: cor, fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: cores.borda, height: 1),
          Row(
            children: [
              TextButton(
                onPressed: () => ctrl.confirmar(t),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Confirmar',
                    style: TextStyle(
                        color: AppColor.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => _folhaDeAjuste(context, ctrl, t, cores),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('Ajustar',
                    style: TextStyle(color: cores.texto, fontSize: 13)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _confirmarDescarte(context, ctrl, t, cores),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('Descartar',
                    style: TextStyle(color: cores.apagado, fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── folhas ───────────────────────────────────────────────────────────────────

void _folhaDeAjuste(BuildContext context, PendingController ctrl,
    TransactionModel t, FinCores cores) {
  final valor = TextEditingController(
    text: t.amount.toStringAsFixed(2).replaceAll('.', ','),
  );
  final descricao = TextEditingController(text: t.description);
  final categoria = TextEditingController(text: t.category);

  // null = nenhum escolhido ainda; prefixo 'c:' conta, 'k:' cartão.
  final destino = (t.cardId != null
          ? 'k:${t.cardId}'
          : t.accountId != null
              ? 'c:${t.accountId}'
              : '')
      .obs;

  abrirFolha(
    context,
    titulo: 'Ajustar antes de confirmar',
    cores: cores,
    rotuloBotao: 'Salvar ajuste',
    campos: [
      Text(
        'O app preencheu isto a partir de ${ctrl.origem(t).toLowerCase()}. '
        'Corrija o que estiver errado.',
        style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 14),
      FinCampo(controller: descricao, label: 'Descrição', cores: cores),
      const SizedBox(height: 12),
      FinCampo(
        controller: valor,
        label: 'Valor',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
      const SizedBox(height: 12),
      FinCampo(controller: categoria, label: 'Categoria', cores: cores),
      const SizedBox(height: 12),
      Obx(() => DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: destino.value.isEmpty ? null : destino.value,
            dropdownColor: cores.elevado,
            decoration: InputDecoration(
              labelText: 'De onde sai',
              labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
              filled: true,
              fillColor: cores.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 15),
            items: [
              ...ctrl.contas.map((a) => DropdownMenuItem(
                    value: 'c:${a.id}',
                    child: RotuloDaConta(
 conta: a, texto: '${a.name} · ${Fmt.money(a.balance ?? 0)}'),
                  )),
              ...ctrl.cartoes.map((c) => DropdownMenuItem(
                    value: 'k:${c.id}',
                    child: Text('${c.name} · crédito'),
                  )),
            ],
            onChanged: (v) => destino.value = v ?? destino.value,
          )),
    ],
    onConfirmar: () {
      final d = destino.value;
      ctrl.ajustar(
        t: t,
        valor: parseValorBr(valor.text),
        descricao: descricao.text.trim().isEmpty ? null : descricao.text.trim(),
        categoria:
            categoria.text.trim().isEmpty ? null : categoria.text.trim(),
        contaId: d.startsWith('c:') ? d.substring(2) : null,
        cartaoId: d.startsWith('k:') ? d.substring(2) : null,
      );
    },
  );
}

void _confirmarTodas(
    BuildContext context, PendingController ctrl, FinCores cores) {
  final prontas = ctrl.pendentes.where(ctrl.temDestino).length;
  final faltando = ctrl.quantidade - prontas;

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cores.elevado,
      title: Text('Confirmar $prontas movimentação(ões)?',
          style: TextStyle(color: cores.texto, fontSize: 18)),
      content: Text(
        faltando == 0
            ? 'Elas passam a contar no seu saldo e no total do mês.'
            : 'Elas passam a contar no seu saldo e no total do mês. '
                'As outras $faltando ficam esperando, porque ainda não têm '
                'conta ou cartão.',
        style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            ctrl.confirmarTodas();
          },
          child: const Text('Confirmar',
              style: TextStyle(
                  color: AppColor.primary, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}

void _confirmarDescarte(BuildContext context, PendingController ctrl,
    TransactionModel t, FinCores cores) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cores.elevado,
      title: Text('Descartar "${t.description}"?',
          style: TextStyle(color: cores.texto, fontSize: 18)),
      content: Text(
        'A movimentação some de vez. Como ela nunca foi confirmada, '
        'nada no seu saldo muda.',
        style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            ctrl.descartar(t);
          },
          child: const Text('Descartar',
              style: TextStyle(
                  color: AppColor.expense, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}
