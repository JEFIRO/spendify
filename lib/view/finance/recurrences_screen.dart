// Recorrências: o que entra e sai todo mês sem ninguém precisar lembrar.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/commitments_controller.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/na_frente.dart';

class RecurrencesScreen extends StatelessWidget {
  const RecurrencesScreen({super.key});

  @override
  Widget build(BuildContext context) => NaFrente(child: _tela(context));

  Widget _tela(BuildContext context) {
    final ctrl = Get.put(CommitmentsController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Contas fixas',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColor.primary,
        onPressed: () => _folhaDeRecorrencia(context, ctrl, cores),
        icon: const Icon(PhosphorIconsLight.plus, color: Colors.white, size: 19),
        label: const Text('Nova conta fixa',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 104);
        }
        if (ctrl.recorrencias.isEmpty) {
          return FinCartaoVazio(
            emoji: '🔁',
            texto: 'Nenhuma conta fixa ainda.\n'
                'Aluguel, luz, assinatura, salário — o que se repete todo mês.',
            cores: cores,
          );
        }

        final saidas =
            ctrl.recorrencias.where((r) => r.type == 'expense').toList();
        final entradas =
            ctrl.recorrencias.where((r) => r.type == 'income').toList();

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            children: [
              _ResumoFixo(ctrl: ctrl, cores: cores),
              if (entradas.isNotEmpty) ...[
                const SizedBox(height: 20),
                _Secao(titulo: 'Entra', cores: cores),
                ...entradas.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _LinhaFixa(r: r, ctrl: ctrl, cores: cores),
                    )),
              ],
              if (saidas.isNotEmpty) ...[
                const SizedBox(height: 20),
                _Secao(titulo: 'Sai', cores: cores),
                ...saidas.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _LinhaFixa(r: r, ctrl: ctrl, cores: cores),
                    )),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _Secao extends StatelessWidget {
  final String titulo;
  final FinCores cores;
  const _Secao({required this.titulo, required this.cores});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(titulo,
            style: TextStyle(
                color: cores.apagado,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
      );
}

class _ResumoFixo extends StatelessWidget {
  final CommitmentsController ctrl;
  final FinCores cores;
  const _ResumoFixo({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final sobra = ctrl.entradasPorMes - ctrl.comprometidoPorMes;
    final temEntrada = ctrl.entradasPorMes > 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Comprometido todo mês',
              style: TextStyle(color: cores.apagado, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            Fmt.money(ctrl.comprometidoPorMes),
            style: TextStyle(
              color: cores.texto,
              fontSize: 27,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            ctrl.parcelasPorMes > 0
                ? '${Fmt.money(ctrl.recorrentesPorMes)} de contas fixas + '
                    '${Fmt.money(ctrl.parcelasPorMes)} de parcelas'
                : 'Soma das contas fixas ativas',
            style: TextStyle(color: cores.apagado, fontSize: 12),
          ),
          if (temEntrada) ...[
            const SizedBox(height: 14),
            Divider(color: cores.borda, height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    sobra >= 0
                        ? 'Sobra das entradas fixas'
                        : 'Falta, só com as entradas fixas',
                    style: TextStyle(color: cores.apagado, fontSize: 13),
                  ),
                ),
                Text(
                  Fmt.money(sobra),
                  style: TextStyle(
                    color: sobra >= 0 ? AppColor.income : AppColor.expense,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LinhaFixa extends StatelessWidget {
  final RecurrenceModel r;
  final CommitmentsController ctrl;
  final FinCores cores;

  const _LinhaFixa({required this.r, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final entrada = r.type == 'income';
    final cor = entrada ? AppColor.income : AppColor.expense;

    return Opacity(
      opacity: r.active ? 1 : 0.5,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cores.borda),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${r.dayOfMonth}',
                style: TextStyle(
                    color: cor, fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.description,
                      style: TextStyle(
                          color: cores.texto,
                          fontSize: 15,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    r.active
                        ? '${r.category} · todo dia ${r.dayOfMonth}'
                        : '${r.category} · pausada',
                    style: TextStyle(color: cores.apagado, fontSize: 13),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${entrada ? '+' : '−'} ${Fmt.money(r.amount)}',
                  style: TextStyle(
                      color: cor, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _menu(context, r, ctrl, cores),
                  child: Text('Opções',
                      style: TextStyle(color: cores.apagado, fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _menu(BuildContext context, RecurrenceModel r, CommitmentsController ctrl,
    FinCores cores) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: cores.elevado,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          ListTile(
            leading: const PhosphorIcon(PhosphorIconsLight.arrowCounterClockwise,
                color: AppColor.primary, size: 21),
            title: Text('Lançar neste mês',
                style: TextStyle(color: cores.texto, fontSize: 15)),
            subtitle: Text('Entra como pendente, para você confirmar',
                style: TextStyle(color: cores.apagado, fontSize: 12)),
            onTap: () {
              Navigator.of(ctx).pop();
              ctrl.lancarNoMes(context, r);
            },
          ),
          ListTile(
            leading: PhosphorIcon(
                r.active ? PhosphorIconsLight.pause : PhosphorIconsLight.play,
                color: cores.texto,
                size: 21),
            title: Text(r.active ? 'Pausar' : 'Reativar',
                style: TextStyle(color: cores.texto, fontSize: 15)),
            subtitle: Text(
                r.active
                    ? 'Para de contar no comprometido do mês'
                    : 'Volta a contar no comprometido do mês',
                style: TextStyle(color: cores.apagado, fontSize: 12)),
            onTap: () {
              Navigator.of(ctx).pop();
              ctrl.alternarAtiva(r);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

// ── folha ────────────────────────────────────────────────────────────────────

void _folhaDeRecorrencia(
    BuildContext context, CommitmentsController ctrl, FinCores cores) {
  final descricao = TextEditingController();
  final valor = TextEditingController();
  final categoria = TextEditingController();
  final dia = TextEditingController(text: '5');
  final tipo = 'expense'.obs;
  // Já nasce com a primeira conta: assim a pendente gerada todo mês tem
  // destino desde o começo e não precisa de ajuste no caminho comum.
  final conta = (ctrl.contas.isEmpty ? '' : ctrl.contas.first.id ?? '').obs;

  abrirFolha(
    context,
    titulo: 'Nova conta fixa',
    cores: cores,
    rotuloBotao: 'Cadastrar',
    validar: () {
      if (descricao.text.trim().isEmpty) return 'Escreva o que é.';
      if (parseValorBr(valor.text) <= 0) return 'Informe o valor.';
      return null;
    },
    campos: [
      Obx(() => SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'expense', label: Text('Sai')),
              ButtonSegment(value: 'income', label: Text('Entra')),
            ],
            selected: {tipo.value},
            onSelectionChanged: (s) => tipo.value = s.first,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColor.primary,
              selectedForegroundColor: Colors.white,
              foregroundColor: cores.texto,
            ),
          )),
      const SizedBox(height: 14),
      FinCampo(
          controller: descricao,
          label: 'O que é (ex: Aluguel)',
          cores: cores),
      const SizedBox(height: 12),
      FinCampo(
        controller: valor,
        label: 'Valor',
        prefixo: 'R\$ ',
        tipo: const TextInputType.numberWithOptions(decimal: true),
        cores: cores,
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FinCampo(
                controller: categoria, label: 'Categoria', cores: cores),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 110,
            child: FinCampo(
              controller: dia,
              label: 'Dia do mês',
              tipo: TextInputType.number,
              cores: cores,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      // Sem conta, a ocorrência gerada todo mês entra sem saber de onde sai,
      // e precisa ser ajustada à mão em "A confirmar" antes de valer.
      if (ctrl.contas.isEmpty)
        Text(
          'Cadastre uma conta em Minhas finanças para dizer de onde isto '
          'sai. Sem ela, cada ocorrência vai precisar de ajuste antes de '
          'ser confirmada.',
          style: TextStyle(color: cores.apagado, fontSize: 12, height: 1.4),
        )
      else
        Obx(() => DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: conta.value.isEmpty ? null : conta.value,
              dropdownColor: cores.elevado,
              decoration: InputDecoration(
                labelText: tipo.value == 'income' ? 'Entra em' : 'Sai de',
                labelStyle: TextStyle(color: cores.apagado, fontSize: 14),
                filled: true,
                fillColor: cores.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: cores.borda),
                ),
              ),
              style: TextStyle(color: cores.texto, fontSize: 15),
              items: ctrl.contas
                  .map((a) => DropdownMenuItem(
                        value: a.id,
                        child: RotuloDaConta(conta: a),
                      ))
                  .toList(),
              onChanged: (v) => conta.value = v ?? conta.value,
            )),
    ],
    onConfirmar: () => ctrl.criarRecorrencia(
      descricao: descricao.text,
      valor: parseValorBr(valor.text),
      tipo: tipo.value,
      categoria: categoria.text.trim().isEmpty
          ? (tipo.value == 'income' ? 'Outros' : 'Contas')
          : categoria.text.trim(),
      // O dia é limitado a 28 porque nem todo mês tem 29, 30 ou 31: a
      // recorrência precisa cair em todos eles.
      diaDoMes: (int.tryParse(dia.text) ?? 5).clamp(1, 28),
      contaId: conta.value.isEmpty ? null : conta.value,
    ),
  );
}
