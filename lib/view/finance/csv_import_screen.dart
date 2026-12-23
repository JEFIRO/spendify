// Importar extrato em planilha.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/services/csv_import_service.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/finance/pending_screen.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class CsvImportScreen extends StatelessWidget {
  const CsvImportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(CsvImportController());
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Importar planilha',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      bottomNavigationBar: Obx(() {
        if (ctrl.linhas.isEmpty) return const SizedBox.shrink();
        final quantas = ctrl.novas.length;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: (quantas == 0 || ctrl.importando.value)
                    ? null
                    : ctrl.importar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColor.primary,
                  disabledBackgroundColor: cores.borda,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                ),
                child: ctrl.importando.value
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text(
                        quantas == 0
                            ? 'Nada novo para importar'
                            : 'Enviar $quantas para conferir',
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
        if (ctrl.carregando.value) {
          return const Esqueleto.tela(bloco: 200, linhas: 2);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (ctrl.limiteAtingido) _Limite(cores: cores),
            if (ctrl.nomeArquivo.value == null)
              _Convite(ctrl: ctrl, cores: cores)
            else ...[
              _Arquivo(ctrl: ctrl, cores: cores),
              const SizedBox(height: 16),
              _Colunas(ctrl: ctrl, cores: cores),
              const SizedBox(height: 16),
              if (ctrl.linhas.isNotEmpty) _Resumo(ctrl: ctrl, cores: cores),
              const SizedBox(height: 16),
              ...ctrl.linhas.take(40).map((l) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _Linha(l: l, cores: cores),
                  )),
              if (ctrl.linhas.length > 40)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'e mais ${ctrl.linhas.length - 40} linhas.',
                    style: TextStyle(color: cores.apagado, fontSize: 13),
                  ),
                ),
            ],
          ],
        );
      }),
    );
  }
}

class _Limite extends StatelessWidget {
  final FinCores cores;
  const _Limite({required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColor.warning.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColor.warning.withValues(alpha: 0.35)),
        ),
        child: Text(
          'Você já importou uma planilha este mês. No plano grátis é uma por '
          'mês — a próxima libera no dia 1º.',
          style: TextStyle(color: cores.texto, fontSize: 13, height: 1.45),
        ),
      );
}

class _Convite extends StatelessWidget {
  final CsvImportController ctrl;
  final FinCores cores;
  const _Convite({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const SizedBox(height: 40),
          Text('📄', style: const TextStyle(fontSize: 44)),
          const SizedBox(height: 16),
          Text(
            'Traga o extrato do banco',
            style: TextStyle(
                color: cores.texto, fontSize: 19, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Baixe o extrato em CSV no app do seu banco e escolha aqui. '
            'Eu leio as colunas, mostro o que entendi, e nada entra no seu '
            'saldo antes de você confirmar.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 52,
            width: double.infinity,
            child: ElevatedButton(
              onPressed: ctrl.limiteAtingido ? null : ctrl.escolherArquivo,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.primary,
                disabledBackgroundColor: cores.borda,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
              ),
              child: const Text('Escolher arquivo',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      );
}

class _Arquivo extends StatelessWidget {
  final CsvImportController ctrl;
  final FinCores cores;
  const _Arquivo({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
              ctrl.nomeArquivo.value ?? '',
              style: TextStyle(
                  color: cores.texto, fontSize: 15, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: ctrl.escolherArquivo,
            child: const Text('Trocar',
                style: TextStyle(color: AppColor.primary, fontSize: 13)),
          ),
        ],
      );
}

class _Colunas extends StatelessWidget {
  final CsvImportController ctrl;
  final FinCores cores;
  const _Colunas({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    Widget seletor(String rotulo, String campo, int? atual) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<int>(
            initialValue: atual,
            dropdownColor: cores.elevado,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: rotulo,
              labelStyle: TextStyle(color: cores.apagado, fontSize: 13),
              filled: true,
              fillColor: cores.card,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 14),
            items: [
              for (var i = 0; i < ctrl.cabecalho.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    ctrl.cabecalho[i].isEmpty
                        ? 'Coluna ${i + 1}'
                        : ctrl.cabecalho[i],
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => ctrl.escolherColuna(campo, v),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Qual coluna é o quê',
            style: TextStyle(
                color: cores.texto, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        seletor('Data', 'data', ctrl.mapa.value.data),
        seletor('Valor', 'valor', ctrl.mapa.value.valor),
        seletor('Descrição', 'descricao', ctrl.mapa.value.descricao),
        if (ctrl.contas.isNotEmpty || ctrl.cartoes.isNotEmpty)
          DropdownButtonFormField<String>(
            // O nome do arquivo pode trocar a escolha: a chave refaz o campo,
            // que só lê o valor inicial uma vez.
            key: ValueKey('${ctrl.nomeArquivo.value}|${ctrl.contas.length}|'
                '${ctrl.cartoes.length}'),
            isExpanded: true,
            initialValue: ctrl.cartaoId.value != null
                ? 'k:${ctrl.cartaoId.value}'
                : ctrl.contaId.value == null
                    ? null
                    : 'c:${ctrl.contaId.value}',
            dropdownColor: cores.elevado,
            decoration: InputDecoration(
              labelText: ctrl.cartoes.isEmpty
                  ? 'De qual conta é este extrato'
                  : 'De qual conta ou cartão é este extrato',
              labelStyle: TextStyle(color: cores.apagado, fontSize: 13),
              filled: true,
              fillColor: cores.card,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: cores.borda),
              ),
            ),
            style: TextStyle(color: cores.texto, fontSize: 14),
            items: [
              for (final a in ctrl.contas)
                DropdownMenuItem(
                  value: 'c:${a.id}',
                  child: RotuloDaConta(conta: a),
                ),
              for (final c in ctrl.cartoes)
                DropdownMenuItem(
                  value: 'k:${c.id}',
                  child: RotuloDoCartao(cartao: c),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              final id = v.substring(2);
              v.startsWith('k:') ? ctrl.escolherCartao(id) : ctrl.escolherConta(id);
            },
          ),
      ],
    );
  }
}

class _Resumo extends StatelessWidget {
  final CsvImportController ctrl;
  final FinCores cores;
  const _Resumo({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final novas = ctrl.novas.length - ctrl.pagamentosDeFora;
    final repetidas = ctrl.repetidas;
    final ruins = ctrl.invalidas.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$novas para importar',
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Vão para "A confirmar". Nada entra no saldo antes de você '
            'conferir — lá dá para ajustar ou descartar cada uma.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
          ),
          if (ctrl.pagamentosDeFora > 0) ...[
            const SizedBox(height: 8),
            Text(
              ctrl.pagamentosDeFora == 1
                  ? '1 pagamento de fatura fica de fora: registre em "Pagar '
                      'fatura", na tela do cartão.'
                  : '${ctrl.pagamentosDeFora} pagamentos de fatura ficam de '
                      'fora: registre em "Pagar fatura", na tela do cartão.',
              style: TextStyle(color: cores.apagado, fontSize: 12),
            ),
          ],
          if (repetidas > 0) ...[
            const SizedBox(height: 8),
            Text(
              repetidas == 1
                  ? '1 já tinha sido importada antes e foi deixada de fora.'
                  : '$repetidas já tinham sido importadas antes e ficaram de fora.',
              style: TextStyle(color: cores.apagado, fontSize: 12),
            ),
          ],
          if (ruins > 0) ...[
            const SizedBox(height: 8),
            Text(
              ruins == 1
                  ? '1 linha eu não consegui entender — veja abaixo.'
                  : '$ruins linhas eu não consegui entender — veja abaixo.',
              style: const TextStyle(color: AppColor.expense, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Get.to(() => const PendingScreen()),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Ver o que já está esperando',
                style: TextStyle(color: AppColor.primary, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  final CsvLinha l;
  final FinCores cores;
  const _Linha({required this.l, required this.cores});

  @override
  Widget build(BuildContext context) {
    if (!l.valida) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColor.expense.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.problema ?? 'Não entendi',
                style: const TextStyle(
                    color: AppColor.expense,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(l.bruto,
                style: TextStyle(color: cores.apagado, fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      );
    }

    final entrada = l.valor! > 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cores.borda),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.descricao,
                    style: TextStyle(color: cores.texto, fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(Fmt.dayMonthYear(l.data!),
                    style: TextStyle(color: cores.apagado, fontSize: 12)),
              ],
            ),
          ),
          Text(
            '${entrada ? '+' : '−'} ${Fmt.money(l.valor!.abs())}',
            style: TextStyle(
                color: entrada ? AppColor.income : AppColor.expense,
                fontSize: 15,
                fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
