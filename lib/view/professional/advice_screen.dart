// O que eu recomendei a este cliente, e as reuniões marcadas.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/professional/advice_controller.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class AdviceScreen extends StatelessWidget {
  final String clientId;
  final String clientName;
  const AdviceScreen({
    super.key,
    required this.clientId,
    required this.clientName,
    this.mes,
  });

  /// O mês em revisão, para a recomendação sair no relatório certo.
  final DateTime? mes;

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(AdviceController(clientId, mes: mes),
        tag: 'advice_$clientId');
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Plano de $clientName',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(altura: 96);
        }

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Recomendações',
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ),
                  TextButton(
                    onPressed: () => _recomendar(context, ctrl, cores),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Recomendar',
                        style:
                            TextStyle(color: AppColor.primary, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Quem decide é o cliente. Você propõe e acompanha.',
                  style: TextStyle(color: cores.apagado, fontSize: 12)),
              const SizedBox(height: 12),
              if (ctrl.recomendacoes.isEmpty)
                Text('Nada recomendado ainda.',
                    style: TextStyle(color: cores.apagado, fontSize: 13))
              else
                ...ctrl.recomendacoes.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CartaoRec(r: r, ctrl: ctrl, cores: cores),
                    )),
              const SizedBox(height: 26),
              Row(
                children: [
                  Expanded(
                    child: Text('Reuniões',
                        style: TextStyle(
                            color: cores.texto,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ),
                  TextButton(
                    onPressed: () => _marcar(context, ctrl, cores),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Marcar',
                        style:
                            TextStyle(color: AppColor.primary, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (ctrl.reunioes.isEmpty)
                Text('Nenhuma reunião marcada.',
                    style: TextStyle(color: cores.apagado, fontSize: 13))
              else
                ...ctrl.reunioes.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CartaoReuniao(m: m, ctrl: ctrl, cores: cores),
                    )),
            ],
          ),
        );
      }),
    );
  }

  void _recomendar(
      BuildContext context, AdviceController ctrl, FinCores cores) {
    final titulo = TextEditingController();
    final corpo = TextEditingController();

    abrirFolha(
      context,
      titulo: 'Recomendar a $clientName',
      cores: cores,
      rotuloBotao: 'Enviar para o cliente',
      campos: [
        Text(
          'Ele vê isto e responde: topa, dispensa, ou marca como feito. '
          'A decisão é dele — você não pode aceitar no lugar.',
          style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 14),
        FinCampo(
            controller: titulo,
            label: 'O que você recomenda',
            cores: cores),
        const SizedBox(height: 12),
        FinCampo(
            controller: corpo, label: 'Por quê', cores: cores, linhas: 4),
      ],
      onConfirmar: () => ctrl.recomendar(titulo.text, corpo.text),
    );
  }

  Future<void> _marcar(
      BuildContext context, AdviceController ctrl, FinCores cores) async {
    final agora = DateTime.now();

    final dia = await showDatePicker(
      context: context,
      initialDate: agora.add(const Duration(days: 7)),
      firstDate: agora,
      lastDate: DateTime(agora.year + 1),
      helpText: 'Que dia?',
    );
    if (dia == null || !context.mounted) return;

    final hora = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
      helpText: 'Que horas?',
    );
    if (hora == null || !context.mounted) return;

    final quando =
        DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute);
    final obs = TextEditingController();
    final link = TextEditingController();

    abrirFolha(
      context,
      titulo: 'Reunião em ${Fmt.dayMonthYear(quando)}, '
          '${hora.hour.toString().padLeft(2, '0')}:'
          '${hora.minute.toString().padLeft(2, '0')}',
      cores: cores,
      rotuloBotao: 'Marcar',
      campos: [
        Text(
          'A chamada acontece fora do app. Ponha o link aqui para o cliente '
          'achar na hora.',
          style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 14),
        FinCampo(
            controller: obs,
            label: 'O que vamos tratar',
            cores: cores,
            linhas: 3),
        const SizedBox(height: 12),
        FinCampo(
            controller: link,
            label: 'Link da chamada (opcional)',
            cores: cores,
            tipo: TextInputType.url),
      ],
      onConfirmar: () => ctrl.marcar(quando, obs.text, link.text),
    );
  }
}

class _CartaoRec extends StatelessWidget {
  final Recommendation r;
  final AdviceController ctrl;
  final FinCores cores;
  const _CartaoRec({required this.r, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final cor = switch (r.status) {
      AdviceStatus.pending => AppColor.warning,
      AdviceStatus.accepted => AppColor.primary,
      AdviceStatus.declined => cores.apagado,
      AdviceStatus.done => AppColor.income,
    };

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(r.title,
                    style: TextStyle(
                        color: cores.texto,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35)),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(r.status.rotuloProfissional,
                    style: TextStyle(
                        color: cor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          if ((r.body ?? '').isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(r.body!,
                style: TextStyle(
                    color: cores.apagado, fontSize: 13, height: 1.45)),
          ],
          if ((r.clientNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cores.elevado,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text('Ele respondeu: ${r.clientNote}',
                  style: TextStyle(
                      color: cores.texto, fontSize: 12.5, height: 1.4)),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(Fmt.dayMonthYear(r.createdAt),
                  style: TextStyle(color: cores.apagado, fontSize: 11)),
              const Spacer(),
              if (r.status == AdviceStatus.pending)
                GestureDetector(
                  onTap: () => ctrl.retirar(r),
                  child: Text('Retirar',
                      style: TextStyle(color: cores.apagado, fontSize: 11.5)),
                ),
              if (r.status == AdviceStatus.accepted)
                GestureDetector(
                  onTap: () => ctrl.concluir(r),
                  child: const Text('Marcar como feita',
                      style:
                          TextStyle(color: AppColor.income, fontSize: 11.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CartaoReuniao extends StatelessWidget {
  final Meeting m;
  final AdviceController ctrl;
  final FinCores cores;
  const _CartaoReuniao(
      {required this.m, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final passou = m.jaPassou || m.status != 'scheduled';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: passou
                ? cores.borda
                : AppColor.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(Fmt.dayMonthHour(m.scheduledAt),
              style: TextStyle(
                  color: passou ? cores.apagado : cores.texto,
                  fontSize: 15,
                  fontWeight: FontWeight.w600)),
          if ((m.notes ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(m.notes!,
                style: TextStyle(
                    color: cores.apagado, fontSize: 13, height: 1.4)),
          ],
          if ((m.clientNotes ?? '').isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cores.elevado,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text('Ele quer tratar: ${m.clientNotes}',
                  style: TextStyle(
                      color: cores.texto, fontSize: 12.5, height: 1.4)),
            ),
          ],
          if ((m.externalLink ?? '').isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(m.externalLink!,
                style: const TextStyle(
                    color: AppColor.primary, fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (m.status == 'done')
                Text('Aconteceu',
                    style: TextStyle(color: cores.apagado, fontSize: 11.5)),
              const Spacer(),
              if (m.status == 'scheduled') ...[
                GestureDetector(
                  onTap: () => ctrl.desmarcar(m),
                  child: Text('Desmarcar',
                      style: TextStyle(color: cores.apagado, fontSize: 11.5)),
                ),
                const SizedBox(width: 16),
                GestureDetector(
                  onTap: () => ctrl.concluirReuniao(m),
                  child: const Text('Aconteceu',
                      style:
                          TextStyle(color: AppColor.income, fontSize: 11.5)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
