// Ficha do cliente: o que ele tem, o que gastou, e o que eu anotei.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/view/finance/report_screen.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/professional/advice_screen.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class ClientDetailScreen extends StatelessWidget {
  final String clientId;
  const ClientDetailScreen({super.key, required this.clientId});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(ClientDetailController(clientId), tag: clientId);
    final painel = Get.find<ProfessionalController>();
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Obx(() => Text(
              ctrl.cliente.value?.name ?? 'Cliente',
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w600),
            )),
      ),
      body: Obx(() {
        final c = ctrl.cliente.value;
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 150);
        }
        if (c == null) {
          return FinVazioPuxavel(
            emoji: '🔒',
            texto: 'Não consegui abrir este cliente.\n'
                'O vínculo pode ter sido encerrado.',
            cores: cores,
            aoPuxar: ctrl.atualizar,
          );
        }

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (c.esperaRevisao) _Revisar(c: c, painel: painel, cores: cores),
              _Resumo(c: c, cores: cores),
              const SizedBox(height: 14),
              _AtalhoPlano(c: c, cores: cores),
              const SizedBox(height: 10),

              // O mesmo relatório que o cliente vê. Não existe uma versão do
              // profissional: se os dois lerem documentos diferentes, a
              // conversa começa com os dois certos e discordando.
              _AtalhoRelatorio(c: c, cores: cores),
              const SizedBox(height: 22),
              if (ctrl.categorias.isNotEmpty) ...[
                _Titulo(
                    c.mesJaPassou
                        ? 'Para onde foi o dinheiro em ${Fmt.monthName(c.mes)}'
                        : 'Para onde foi o dinheiro este mês',
                    cores),
                const SizedBox(height: 10),
                ...ctrl.categorias.take(8).map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _Categoria(
                        nome: e.categoria,
                        total: e.total,
                        maior: ctrl.categorias.first.total,
                        cores: cores,
                      ),
                    )),
                const SizedBox(height: 22),
              ],
              if (ctrl.historico.length > 1) ...[
                _Titulo('Mês a mês', cores),
                const SizedBox(height: 10),
                ...ctrl.historico.reversed.map((h) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _LinhaMes(
                        mes: h.mes,
                        receita: h.receita,
                        despesa: h.despesa,
                        margem: h.margem,
                        cores: cores,
                      ),
                    )),
                const SizedBox(height: 22),
              ],
              _Anotacoes(ctrl: ctrl, cores: cores),
            ],
          ),
        );
      }),
    );
  }
}

/// Leva ao plano de ações: recomendações e reuniões deste cliente.
class _AtalhoPlano extends StatelessWidget {
  final ClientOverview c;
  final FinCores cores;
  const _AtalhoPlano({required this.c, required this.cores});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Get.to(
            () => AdviceScreen(
                clientId: c.clientId, clientName: c.name, mes: c.mes)),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cores.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cores.borda),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Plano de ações',
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      c.nextMeetingAt != null
                          ? 'Conversa ${Fmt.dayMonthHour(c.nextMeetingAt!)}'
                          : (c.pendingRecommendations > 0
                              ? (c.pendingRecommendations == 1
                                  ? '1 recomendação sem resposta'
                                  : '${c.pendingRecommendations} recomendações sem resposta')
                              : 'Recomendar e marcar conversa'),
                      style: TextStyle(color: cores.apagado, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Text('→', style: TextStyle(color: cores.apagado, fontSize: 18)),
            ],
          ),
        ),
      );
}

class _Titulo extends StatelessWidget {
  final String texto;
  final FinCores cores;
  const _Titulo(this.texto, this.cores);

  @override
  Widget build(BuildContext context) => Text(texto,
      style: TextStyle(
          color: cores.texto, fontSize: 15, fontWeight: FontWeight.w600));
}

class _Revisar extends StatelessWidget {
  final ClientOverview c;
  final ProfessionalController painel;
  final FinCores cores;
  const _Revisar({required this.c, required this.painel, required this.cores});

  @override
  Widget build(BuildContext context) {
    final mes = c.mes;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColor.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColor.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Esperando sua revisão: ${Fmt.monthYear(mes)}',
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            c.submittedAt == null
                ? 'O cliente encerrou o mês.'
                : 'Encerrado em ${Fmt.dayMonthYear(c.submittedAt!)}. '
                    'Enquanto você não responde, ele não consegue editar.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
          ),
          if (c.pendingCount > 0) ...[
            const SizedBox(height: 8),
            Text(
              c.pendingCount == 1
                  ? 'Atenção: 1 movimentação ficou sem confirmar, então o mês '
                      'está incompleto.'
                  : 'Atenção: ${c.pendingCount} movimentações ficaram sem '
                      'confirmar, então o mês está incompleto.',
              style: const TextStyle(
                  color: AppColor.expense, fontSize: 12.5, height: 1.4),
            ),
          ],
          const SizedBox(height: 14),
          Obx(() {
            final respondendo = painel.respondendo.contains(c.clientId);
            return Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: respondendo ? null : () => _pedir(context, mes),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: cores.borda),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Pedir complementação',
                        style: TextStyle(
                            color: respondendo ? cores.apagado : cores.texto,
                            fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed:
                        respondendo ? null : () => _aprovar(context, mes),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColor.income,
                      disabledBackgroundColor: cores.borda,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(respondendo ? 'Enviando…' : 'Aprovar',
                        style: TextStyle(
                            color: respondendo ? cores.apagado : Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  void _pedir(BuildContext context, DateTime mes) {
    final nota = TextEditingController();

    abrirFolha(
      context,
      titulo: 'O que falta?',
      cores: cores,
      rotuloBotao: 'Enviar pedido',
      campos: [
        Text(
          'O cliente vê este texto e volta a poder editar o mês. Seja '
          'específico: ele vai agir a partir do que você escrever aqui.',
          style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 14),
        FinCampo(
          controller: nota,
          label: 'Ex.: falta o extrato do cartão da Nubank',
          cores: cores,
          linhas: 4,
        ),
      ],
      onConfirmar: () => painel.pedirComplementacao(c, mes, nota.text),
    );
  }

  /// Aprovar é também a hora de escrever os blocos 6 e 8 do relatório.
  ///
  /// Os dois campos ficam aqui, e não numa tela separada, porque é este o
  /// momento em que o profissional acabou de olhar o mês. Numa tela à parte
  /// eles seriam preenchidos raramente, e o relatório voltaria a ser só
  /// números.
  ///
  /// Campo deixado em branco não apaga o que já estava escrito: o repositório
  /// só grava o que vier preenchido.
  void _aprovar(BuildContext context, DateTime mes) {
    showDialog<void>(
      context: context,
      builder: (_) =>
          _DialogoDeAprovacao(c: c, mes: mes, painel: painel, cores: cores),
    );
  }
}

/// Tem estado próprio só para ser dono dos dois campos de texto: eles precisam
/// durar até o diálogo terminar de sair da tela. Descartá-los quando o
/// `showDialog` responde é cedo demais — ele responde antes da animação.
class _DialogoDeAprovacao extends StatefulWidget {
  final ClientOverview c;
  final DateTime mes;
  final ProfessionalController painel;
  final FinCores cores;

  const _DialogoDeAprovacao({
    required this.c,
    required this.mes,
    required this.painel,
    required this.cores,
  });

  @override
  State<_DialogoDeAprovacao> createState() => _DialogoDeAprovacaoState();
}

class _DialogoDeAprovacaoState extends State<_DialogoDeAprovacao> {
  final _pontos = TextEditingController();
  final _plano = TextEditingController();

  @override
  void dispose() {
    _pontos.dispose();
    _plano.dispose();
    super.dispose();
  }

  void _confirmar() {
    final p = _pontos.text.trim();
    final a = _plano.text.trim();
    Navigator.of(context).pop();
    widget.painel.aprovar(
      widget.c,
      widget.mes,
      pontosIdentificados: p.isEmpty ? null : p,
      planoDeAcoes: a.isEmpty ? null : a,
    );
  }

  Widget _campo(String titulo, String dica, TextEditingController controller) {
    final cores = widget.cores;
    final borda = OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: cores.borda));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo,
            style: TextStyle(
                color: cores.texto,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: 4,
          minLines: 3,
          style: TextStyle(color: cores.texto, fontSize: 13),
          decoration: InputDecoration(
            hintText: dica,
            hintStyle: TextStyle(color: cores.apagado, fontSize: 13),
            filled: true,
            fillColor: cores.fundo,
            border: borda,
            enabledBorder: borda,
            isDense: true,
            contentPadding: const EdgeInsets.all(10),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = widget.cores;
    final pendentes = widget.c.pendingCount;

    return AlertDialog(
      backgroundColor: cores.elevado,
      title: Text(
          'Aprovar ${Fmt.monthYear(widget.mes)} de ${widget.c.name}?',
          style: TextStyle(color: cores.texto, fontSize: 18)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pendentes == 0
                  ? 'O mês fica fechado e o relatório liberado para o cliente.'
                  : 'O mês ainda tem $pendentes sem confirmar. '
                      'Aprovando assim, o relatório vai descrever um mês '
                      'incompleto.',
              style: TextStyle(color: cores.apagado, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 18),
            _campo('Principais pontos identificados',
                'O que chamou atenção neste mês.', _pontos),
            const SizedBox(height: 16),
            _campo('Plano de ações para o próximo período',
                'O que fazer até o próximo fechamento.', _plano),
            const SizedBox(height: 10),
            Text(
              'Os dois textos entram no relatório que o cliente lê. Em '
              'branco, fica o que já estava escrito; se não havia nada, o '
              'bloco não aparece.',
              style: TextStyle(color: cores.apagado, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: cores.apagado)),
        ),
        TextButton(
          onPressed: _confirmar,
          child: Text(pendentes == 0 ? 'Aprovar' : 'Aprovar assim mesmo',
              style: const TextStyle(
                  color: AppColor.income, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _Resumo extends StatelessWidget {
  final ClientOverview c;
  final FinCores cores;
  const _Resumo({required this.c, required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cores.borda),
        ),
        child: Column(
          children: [
            Row(
              children: [
                _Celula('Entrou', Fmt.money(c.monthIncome), AppColor.income,
                    cores),
                _Celula('Saiu', Fmt.money(c.monthExpense), AppColor.expense,
                    cores),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Celula(
                    'Margem',
                    Fmt.money(c.monthMargin),
                    c.noVermelho ? AppColor.expense : AppColor.income,
                    cores),
                _Celula('Saldo', Fmt.money(c.balance), cores.texto, cores),
              ],
            ),
            // Cada célula aparece por conta própria. Condicionar a linha
            // inteira fazia "Faturas abertas R$ 0,00" entrar de carona quando
            // só havia dívida — um zero que o profissional lê como dado.
            if (c.totalDebt > 0 || c.openInvoices > 0) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  if (c.totalDebt > 0)
                    _Celula('Dívidas', Fmt.money(c.totalDebt),
                        AppColor.expense, cores),
                  if (c.openInvoices > 0)
                    _Celula('Faturas abertas', Fmt.money(c.openInvoices),
                        AppColor.warning, cores),
                  if (c.totalDebt <= 0 || c.openInvoices <= 0)
                    const Spacer(),
                ],
              ),
            ],
            if (c.closureStatus == ClosureStatus.changesRequested &&
                (c.reviewNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Você pediu: ${c.reviewNote}',
                    style: TextStyle(
                        color: cores.apagado, fontSize: 12.5, height: 1.4)),
              ),
            ],
          ],
        ),
      );
}

class _Celula extends StatelessWidget {
  final String rotulo;
  final String valor;
  final Color cor;
  final FinCores cores;
  const _Celula(this.rotulo, this.valor, this.cor, this.cores);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rotulo, style: TextStyle(color: cores.apagado, fontSize: 12)),
            const SizedBox(height: 3),
            Text(valor,
                style: TextStyle(
                    color: cor, fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _Categoria extends StatelessWidget {
  final String nome;
  final double total;
  final double maior;
  final FinCores cores;
  const _Categoria({
    required this.nome,
    required this.total,
    required this.maior,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) {
    final fracao = maior <= 0 ? 0.0 : (total / maior).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(nome,
                  style: TextStyle(color: cores.texto, fontSize: 13.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            Text(Fmt.money(total),
                style: TextStyle(
                    color: cores.texto,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fracao,
            minHeight: 5,
            backgroundColor: cores.borda,
            valueColor: const AlwaysStoppedAnimation(AppColor.primary),
          ),
        ),
      ],
    );
  }
}

class _LinhaMes extends StatelessWidget {
  final DateTime mes;
  final double receita;
  final double despesa;
  final double margem;
  final FinCores cores;
  const _LinhaMes({
    required this.mes,
    required this.receita,
    required this.despesa,
    required this.margem,
    required this.cores,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cores.borda),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(Fmt.monthYear(mes),
                  style: TextStyle(color: cores.texto, fontSize: 13)),
            ),
            Expanded(
              flex: 2,
              child: Text('+${Fmt.money(receita)}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: AppColor.income, fontSize: 12.5)),
            ),
            Expanded(
              flex: 2,
              child: Text('−${Fmt.money(despesa)}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: AppColor.expense, fontSize: 12.5)),
            ),
            Expanded(
              flex: 2,
              child: Text(Fmt.money(margem),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      color: margem < 0 ? AppColor.expense : AppColor.income,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

class _Anotacoes extends StatelessWidget {
  final ClientDetailController ctrl;
  final FinCores cores;
  const _Anotacoes({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _Titulo('Minhas anotações', cores)),
              TextButton(
                onPressed: () => _anotar(context),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Anotar',
                    style: TextStyle(color: AppColor.primary, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('Só você vê. O cliente não tem acesso a isto.',
              style: TextStyle(color: cores.apagado, fontSize: 12)),
          const SizedBox(height: 12),
          if (ctrl.anotacoes.isEmpty)
            Text('Nada anotado ainda.',
                style: TextStyle(color: cores.apagado, fontSize: 13))
          else
            ...ctrl.anotacoes.map((n) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cores.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cores.borda),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.body,
                            style: TextStyle(
                                color: cores.texto,
                                fontSize: 14,
                                height: 1.45)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(Fmt.dayMonthYear(n.createdAt),
                                style: TextStyle(
                                    color: cores.apagado, fontSize: 11)),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => ctrl.apagarAnotacao(n),
                              child: Text('Apagar',
                                  style: TextStyle(
                                      color: cores.apagado, fontSize: 11.5)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )),
        ],
      ));

  void _anotar(BuildContext context) {
    final texto = TextEditingController();

    abrirFolha(
      context,
      titulo: 'Anotar sobre este cliente',
      cores: cores,
      rotuloBotao: 'Salvar anotação',
      campos: [
        Text('Só você vê. Serve para lembrar o que tocar na próxima conversa.',
            style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45)),
        const SizedBox(height: 14),
        FinCampo(
          controller: texto,
          label: 'Anotação',
          cores: cores,
          linhas: 5,
        ),
      ],
      onConfirmar: () => ctrl.anotar(texto.text),
    );
  }
}


/// Entrada para o relatório do cliente — o mesmo que ele lê.
class _AtalhoRelatorio extends StatelessWidget {
  final ClientOverview c;
  final FinCores cores;
  const _AtalhoRelatorio({required this.c, required this.cores});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Get.to(() =>
            ReportScreen(
                clientId: c.clientId, nomeDoCliente: c.name, mes: c.mes)),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cores.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cores.borda),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Relatório do mês',
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      // Enum, não String. Comparado com texto, dava sempre
                      // falso: o profissional via "Sai quando você aprovar o
                      // mês" mesmo depois de ter aprovado.
                      c.closureStatus == ClosureStatus.approved
                          ? 'Liberado — o cliente também vê'
                          : 'Sai quando você aprovar o mês',
                      style: TextStyle(color: cores.apagado, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, size: 18, color: cores.apagado),
            ],
          ),
        ),
      );
}
