// O que meu profissional recomendou, e o que eu respondi.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/professional/advice_controller.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/shared/esqueleto.dart';

/// Stateful de propósito, e não por capricho.
///
/// O controller é único (o contador do Perfil o observa), então `onInit` roda
/// uma vez na vida do app. Numa StatelessWidget, reabrir esta tela não
/// recarregaria nada: uma recomendação que chegasse depois só apareceria se o
/// cliente fechasse e abrisse o app — e esta é exatamente a tela que ele abre
/// para ver o que chegou. O `initState` daqui é o que a mantém viva.
class MyAdviceScreen extends StatefulWidget {
  const MyAdviceScreen({super.key});

  @override
  State<MyAdviceScreen> createState() => _MyAdviceScreenState();
}

class _MyAdviceScreenState extends State<MyAdviceScreen> {
  @override
  void initState() {
    super.initState();
    myAdviceController().carregar();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = myAdviceController();
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text('Meu plano',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Obx(() {
        if (ctrl.esperando) {
          return const Esqueleto.tela(bloco: 96, altura: 120);
        }
        if (ctrl.recomendacoes.isEmpty && ctrl.reunioes.isEmpty) {
          return FinVazioPuxavel(
            emoji: '🤝',
            texto: 'Nada por aqui ainda.\n'
                'Quando seu profissional recomendar algo\n'
                'ou marcar uma conversa, aparece aqui.',
            cores: cores,
            aoPuxar: ctrl.atualizar,
          );
        }

        final proxima = ctrl.proxima;
        final esperando =
            ctrl.recomendacoes.where((r) => r.status.esperaDecisao).toList();
        final decididas =
            ctrl.recomendacoes.where((r) => !r.status.esperaDecisao).toList();

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (proxima != null) ...[
                _ProximaReuniao(m: proxima, ctrl: ctrl, cores: cores),
                const SizedBox(height: 22),
              ],
              if (esperando.isNotEmpty) ...[
                Text(
                  esperando.length == 1
                      ? 'Uma coisa esperando você'
                      : '${esperando.length} coisas esperando você',
                  style: TextStyle(
                      color: cores.texto,
                      fontSize: 16,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text('Topar não é obrigação. Dispensar também é resposta.',
                    style: TextStyle(color: cores.apagado, fontSize: 12.5)),
                const SizedBox(height: 12),
                ...esperando.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Pendente(r: r, ctrl: ctrl, cores: cores),
                    )),
                const SizedBox(height: 22),
              ],
              if (decididas.isNotEmpty) ...[
                Text('Já respondidas',
                    style: TextStyle(
                        color: cores.apagado,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                ...decididas.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Decidida(r: r, ctrl: ctrl, cores: cores),
                    )),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _ProximaReuniao extends StatelessWidget {
  final Meeting m;
  final MyAdviceController ctrl;
  final FinCores cores;
  const _ProximaReuniao(
      {required this.m, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColor.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColor.primary.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Próxima conversa',
                style: TextStyle(color: cores.apagado, fontSize: 12)),
            const SizedBox(height: 4),
            Text(Fmt.dayMonthHour(m.scheduledAt),
                style: TextStyle(
                    color: cores.texto,
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
            if ((m.notes ?? '').isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(m.notes!,
                  style: TextStyle(
                      color: cores.apagado, fontSize: 13, height: 1.45)),
            ],
            if ((m.externalLink ?? '').isNotEmpty) ...[
              const SizedBox(height: 9),
              SelectableText(m.externalLink!,
                  style:
                      const TextStyle(color: AppColor.primary, fontSize: 12.5)),
            ],
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _anotar(context),
              child: Text(
                (m.clientNotes ?? '').isEmpty
                    ? 'Quer tratar de algo? Escreva aqui'
                    : 'Você anotou: ${m.clientNotes}',
                style: TextStyle(
                    color: (m.clientNotes ?? '').isEmpty
                        ? AppColor.primary
                        : cores.texto,
                    fontSize: 12.5,
                    height: 1.4),
              ),
            ),
          ],
        ),
      );

  void _anotar(BuildContext context) {
    final texto = TextEditingController(text: m.clientNotes ?? '');

    abrirFolha(
      context,
      titulo: 'O que você quer tratar',
      cores: cores,
      rotuloBotao: 'Salvar',
      campos: [
        Text(
          'Seu profissional lê antes da conversa e já chega preparado. '
          'A data quem marca é ele.',
          style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 14),
        FinCampo(
            controller: texto,
            label: 'Quero falar sobre…',
            cores: cores,
            linhas: 4),
      ],
      onConfirmar: () => ctrl.anotar(m, texto.text),
    );
  }
}

class _Pendente extends StatelessWidget {
  final Recommendation r;
  final MyAdviceController ctrl;
  final FinCores cores;
  const _Pendente({required this.r, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColor.warning.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.title,
                style: TextStyle(
                    color: cores.texto,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.35)),
            if ((r.body ?? '').isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(r.body!,
                  style: TextStyle(
                      color: cores.apagado, fontSize: 13.5, height: 1.5)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _dispensar(context),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: cores.borda),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Agora não',
                        style: TextStyle(color: cores.texto, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () =>
                        ctrl.decidir(r, AdviceStatus.accepted),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColor.primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Topo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  void _dispensar(BuildContext context) {
    final motivo = TextEditingController();

    abrirFolha(
      context,
      titulo: 'Agora não',
      cores: cores,
      rotuloBotao: 'Dispensar',
      campos: [
        Text(
          'Pode dizer por quê — ajuda seu profissional a propor algo que '
          'caiba. Não é obrigatório.',
          style: TextStyle(color: cores.apagado, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 14),
        FinCampo(
            controller: motivo,
            label: 'Motivo (opcional)',
            cores: cores,
            linhas: 3),
      ],
      onConfirmar: () =>
          ctrl.decidir(r, AdviceStatus.declined, motivo.text),
    );
  }
}

class _Decidida extends StatelessWidget {
  final Recommendation r;
  final MyAdviceController ctrl;
  final FinCores cores;
  const _Decidida({required this.r, required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) {
    final cor = switch (r.status) {
      AdviceStatus.accepted => AppColor.primary,
      AdviceStatus.done => AppColor.income,
      _ => cores.apagado,
    };

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cores.card,
        borderRadius: BorderRadius.circular(13),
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
                        color: cores.texto, fontSize: 14, height: 1.35)),
              ),
              const SizedBox(width: 10),
              Text(r.status.rotulo,
                  style: TextStyle(
                      color: cor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          if (r.status == AdviceStatus.accepted) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => ctrl.decidir(r, AdviceStatus.done),
              child: const Text('Já fiz isso',
                  style: TextStyle(color: AppColor.income, fontSize: 12)),
            ),
          ],
          if (r.status == AdviceStatus.declined) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => ctrl.decidir(r, AdviceStatus.accepted),
              child: const Text('Mudei de ideia',
                  style: TextStyle(color: AppColor.primary, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}
