// Relatório mensal — e a porta fechada enquanto o mês não foi aprovado.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/export_controller.dart';
import 'package:spendify/controller/finance/report_controller.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/model/month_report_model.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/shared/esqueleto.dart';

class ReportScreen extends StatelessWidget {
  /// Nulo = o relatório do próprio usuário.
  final String? clientId;
  final String? nomeDoCliente;

  /// Em que mês abrir. Nulo = o corrente.
  final DateTime? mes;

  const ReportScreen({super.key, this.clientId, this.nomeDoCliente, this.mes});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(ReportController(clientId: clientId, mes: mes),
        tag: clientId ?? 'eu');
    final cores = FinCores(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: cores.fundo,
      appBar: AppBar(
        backgroundColor: cores.fundo,
        elevation: 0,
        title: Text(
            nomeDoCliente == null ? 'Relatório' : 'Relatório de $nomeDoCliente',
            style: TextStyle(
                color: cores.texto, fontSize: 17, fontWeight: FontWeight.w600)),
        actions: [
          _BotaoExportar(
              ctrl: ctrl,
              cores: cores,
              clientId: clientId,
              nome: nomeDoCliente ?? 'Meu relatório'),
        ],
      ),
      body: Obx(() {
        final r = ctrl.relatorio.value;

        return RefreshIndicator(
          onRefresh: ctrl.atualizar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
            children: [
              _Navegador(ctrl: ctrl, cores: cores),
              const SizedBox(height: 18),
              if (ctrl.esperando)
                const Esqueleto(bloco: 150, linhas: 3, altura: 120)
              else if (r == null)
                _Fechada(
                    cores: cores,
                    titulo: 'Não deu para carregar',
                    texto: 'Puxe para tentar de novo.')
              else if (!r.temNumeros)
                _Fechada(
                    cores: cores,
                    titulo: 'Relatório ainda não liberado',
                    texto: r.oQueFalta)
              else ...[
                if (r.resumoProprio) _SemRevisao(cores: cores),
                ..._blocos(r, cores),
                if (clientId != null)
                  _Reabrir(
                      ctrl: ctrl,
                      cores: cores,
                      clientId: clientId!,
                      nome: nomeDoCliente ?? 'O cliente'),
              ],
            ],
          ),
        );
      }),
    );
  }

  /// Os oito blocos, na ordem em que uma conversa sobre o mês acontece:
  /// quanto sobrou, para onde foi, o que está em aberto, o que se repete,
  /// como foi comparado ao mês passado, o que se decidiu, e quem assinou.
  List<Widget> _blocos(MonthReport r, FinCores cores) => [
        if (r.resumo != null) _Resumo(r.resumo!, cores),
        if (r.categorias.isNotEmpty) _Categorias(r.categorias, cores),
        if (r.faturas.isNotEmpty) _Faturas(r.faturas, cores),
        if (r.dividas.isNotEmpty) _Dividas(r.dividas, cores),
        if (r.fixas.isNotEmpty) _Fixas(r.fixas, cores),
        if (r.mesAnterior != null && r.resumo != null)
          _Comparativo(r.resumo!, r.mesAnterior!, cores),
        // Blocos 6, 7 e 8 do PRD, juntos e nesta ordem: o que o profissional
        // viu, o que ele recomenda, o que fazer no próximo mês. É a parte do
        // relatório que não sai de conta nenhuma.
        if (r.pontosIdentificados != null)
          _TextoDoProfissional(
              'Principais pontos identificados', r.pontosIdentificados!, cores),
        if (r.recomendacoes.isNotEmpty) _Recomendacoes(r.recomendacoes, cores),
        if (r.planoDeAcoes != null)
          _TextoDoProfissional('Plano de ações para o próximo período',
              r.planoDeAcoes!, cores),
        if (r.aprovacao != null) _Assinatura(r.aprovacao!, cores),
      ];
}

// ── peças comuns ────────────────────────────────────────────────────────────

/// O botão de exportar.
///
/// Só aparece quando há o que exportar E o plano permite. Some — não fica
/// cinza — porque um botão desligado em cima de um relatório pronto parece
/// defeito do app, e não é: é o plano. Quem não tem o plano descobre isso na
/// tela de plano, com a frase inteira, não por um botão que não responde.
class _BotaoExportar extends StatelessWidget {
  final ReportController ctrl;
  final FinCores cores;
  final String? clientId;
  final String nome;

  const _BotaoExportar(
      {required this.ctrl,
      required this.cores,
      required this.clientId,
      required this.nome});

  @override
  Widget build(BuildContext context) {
    final exp = Get.put(ExportController(), tag: clientId ?? 'eu');
    final planos = planoAtual();

    return Obx(() {
      final r = ctrl.relatorio.value;
      if (r == null || !r.temNumeros) return const SizedBox.shrink();
      if (!planos.podeExportar) return const SizedBox.shrink();

      if (exp.exportando.value) {
        return const Padding(
          padding: EdgeInsets.only(right: 18),
          child: Center(
            child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        );
      }

      return IconButton(
        tooltip: 'Exportar em PDF',
        icon: Icon(Icons.ios_share_rounded, color: cores.texto, size: 21),
        onPressed: () =>
            exp.exportar(relatorio: r, nome: nome, clientId: clientId),
      );
    });
  }
}

class _Navegador extends StatelessWidget {
  final ReportController ctrl;
  final FinCores cores;
  const _Navegador({required this.ctrl, required this.cores});

  @override
  Widget build(BuildContext context) => Obx(() => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: ctrl.mesAnterior,
            icon: Icon(Icons.chevron_left, color: cores.texto),
          ),
          Text(Fmt.monthYear(ctrl.mes.value),
              style: TextStyle(
                  color: cores.texto,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          IconButton(
            onPressed: ctrl.eMesCorrente ? null : ctrl.proximoMes,
            icon: Icon(Icons.chevron_right,
                color: ctrl.eMesCorrente ? cores.borda : cores.texto),
          ),
        ],
      ));
}

/// A porta fechada. Diz o que falta, não só que está fechada — a diferença
/// entre o cliente saber o próximo passo e ficar olhando um cadeado.
class _Fechada extends StatelessWidget {
  final FinCores cores;
  final String titulo, texto;
  const _Fechada(
      {required this.cores, required this.titulo, required this.texto});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 60),
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: cores.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cores.borda),
        ),
        child: Column(
          children: [
            const Text('🔒', style: TextStyle(fontSize: 34)),
            const SizedBox(height: 14),
            Text(titulo,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: cores.texto,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(texto,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: cores.apagado, fontSize: 14, height: 1.45)),
          ],
        ),
      );
}

/// Vem antes de qualquer número: sem isto, o resumo de quem não tem revisor
/// passaria por relatório conferido.
class _SemRevisao extends StatelessWidget {
  final FinCores cores;
  const _SemRevisao({required this.cores});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppDimens.spaceXXL),
        padding: AppDimens.cardPadding,
        decoration: BoxDecoration(
          color: AppColor.warning.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppDimens.radiusXL),
        ),
        child: Text(
          'Resumo do que você registrou neste mês. Nenhum profissional revisou '
          'estes números.',
          style: AppTypography.body(cores.texto),
        ),
      );
}

/// O profissional corrige um mês que já aprovou. Mora no relatório porque é o
/// único lugar em que ele chega a um mês aprovado que não é o corrente.
class _Reabrir extends StatelessWidget {
  final ReportController ctrl;
  final FinCores cores;
  final String clientId, nome;
  const _Reabrir(
      {required this.ctrl,
      required this.cores,
      required this.clientId,
      required this.nome});

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: () => _pedirMotivo(context),
        child: const Text('Reabrir este mês'),
      );

  void _pedirMotivo(BuildContext context) {
    final nota = TextEditingController();
    final mes = ctrl.mes.value;

    abrirFolha(
      context,
      titulo: 'Reabrir ${Fmt.monthYear(mes)}?',
      cores: cores,
      rotuloBotao: 'Reabrir o mês',
      validar: () => nota.text.trim().isEmpty ? 'Diga o que corrigir.' : null,
      campos: [
        Text(
          'O relatório sai do ar até você aprovar de novo, e o cliente volta a '
          'poder editar o mês. Ele lê o que você escrever aqui.',
          style: AppTypography.body(cores.apagado),
        ),
        const SizedBox(height: AppDimens.spaceLG),
        FinCampo(
          controller: nota,
          label: 'O que precisa ser corrigido',
          cores: cores,
          linhas: 4,
        ),
      ],
      onConfirmar: () async {
        final painel = Get.isRegistered<ProfessionalController>()
            ? Get.find<ProfessionalController>()
            : Get.put(ProfessionalController());
        await painel.reabrir(clientId, nome, mes, nota.text.trim());
        await ctrl.carregar();
      },
    );
  }
}

/// Blocos 6 e 8: texto corrido escrito pelo profissional.
class _TextoDoProfissional extends StatelessWidget {
  final String titulo;
  final String corpo;
  final FinCores cores;
  const _TextoDoProfissional(this.titulo, this.corpo, this.cores);

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: titulo,
        cores: cores,
        filhos: [
          Text(corpo,
              style: TextStyle(
                  color: cores.texto, fontSize: 14, height: 1.55)),
        ],
      );
}

class _Bloco extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final FinCores cores;
  final List<Widget> filhos;
  const _Bloco(
      {required this.titulo,
      required this.cores,
      required this.filhos,
      this.subtitulo});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo,
                style: TextStyle(
                    color: cores.texto,
                    fontSize: 16,
                    fontWeight: FontWeight.w700)),
            if (subtitulo != null) ...[
              const SizedBox(height: 3),
              Text(subtitulo!,
                  style: TextStyle(color: cores.apagado, fontSize: 13)),
            ],
            const SizedBox(height: 12),
            ...filhos,
          ],
        ),
      );
}

class _Linha extends StatelessWidget {
  final String esquerda, direita;
  final Color? corDireita;
  final FinCores cores;
  const _Linha(this.esquerda, this.direita, this.cores, {this.corDireita});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
                child: Text(esquerda,
                    style: TextStyle(color: cores.texto, fontSize: 14))),
            Text(direita,
                style: TextStyle(
                    color: corDireita ?? cores.texto,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

// ── 1. o mês em uma linha ───────────────────────────────────────────────────

class _Resumo extends StatelessWidget {
  final ReportResumo r;
  final FinCores cores;
  const _Resumo(this.r, this.cores);

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: 'O mês em uma linha',
        cores: cores,
        filhos: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cores.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cores.borda),
            ),
            child: Column(
              children: [
                Row(children: [
                  _Celula('Entrou', Fmt.money(r.entrou), AppColor.income, cores),
                  _Celula('Saiu', Fmt.money(r.saiu), AppColor.expense, cores),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  _Celula(
                      'Margem',
                      Fmt.money(r.margem),
                      r.margem < 0 ? AppColor.expense : AppColor.income,
                      cores),
                  _Celula('Saldo', Fmt.money(r.saldo), cores.texto, cores),
                ]),
              ],
            ),
          ),
        ],
      );
}

class _Celula extends StatelessWidget {
  final String rotulo, valor;
  final Color cor;
  final FinCores cores;
  const _Celula(this.rotulo, this.valor, this.cor, this.cores);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rotulo,
                style: TextStyle(color: cores.apagado, fontSize: 12.5)),
            const SizedBox(height: 4),
            Text(valor,
                style: TextStyle(
                    color: cor, fontSize: 18, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

// ── 2. para onde foi ────────────────────────────────────────────────────────

class _Categorias extends StatelessWidget {
  final List<ReportCategoria> itens;
  final FinCores cores;
  const _Categorias(this.itens, this.cores);

  @override
  Widget build(BuildContext context) {
    // O maior é calculado, não presumido. Tomar `itens.first` dava a barra
    // certa só enquanto o banco mandasse a lista ordenada — e quando a
    // ordenação dele estava errada, a barra mentia junto, sem avisar.
    final maior =
        itens.fold<double>(0, (m, c) => c.total > m ? c.total : m);
    return _Bloco(
      titulo: 'Para onde foi o dinheiro',
      cores: cores,
      filhos: itens.map((c) {
        final fracao = maior <= 0 ? 0.0 : (c.total / maior).clamp(0.0, 1.0);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                      child: Text(c.categoria,
                          style:
                              TextStyle(color: cores.texto, fontSize: 14))),
                  Text(Fmt.money(c.total),
                      style: TextStyle(
                          color: cores.texto,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: fracao,
                  minHeight: 5,
                  backgroundColor: cores.borda,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColor.primary),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ── 3. faturas ──────────────────────────────────────────────────────────────

class _Faturas extends StatelessWidget {
  final List<ReportFatura> itens;
  final FinCores cores;
  const _Faturas(this.itens, this.cores);

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: 'Faturas do mês',
        cores: cores,
        filhos: itens
            .map((f) => _Linha(
                  f.vencimento == null
                      ? f.cartao
                      : '${f.cartao} · vence ${Fmt.dayMonth(f.vencimento!)}',
                  '${Fmt.money(f.total)}${f.paga ? ' · paga' : ''}',
                  cores,
                  corDireita: f.paga ? cores.apagado : AppColor.warning,
                ))
            .toList(),
      );
}

// ── 4. dívidas ──────────────────────────────────────────────────────────────

class _Dividas extends StatelessWidget {
  final List<ReportDivida> itens;
  final FinCores cores;
  const _Dividas(this.itens, this.cores);

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: 'Dívidas',
        subtitulo: 'Como estavam no fim do mês',
        cores: cores,
        filhos: itens
            .map((d) => _Linha(
                  d.total > 0
                      ? '${d.nome} · ${d.pagas}/${d.total}'
                      : d.nome,
                  Fmt.money(d.falta),
                  cores,
                  corDireita: AppColor.expense,
                ))
            .toList(),
      );
}

// ── 5. o que se repete ──────────────────────────────────────────────────────

class _Fixas extends StatelessWidget {
  final List<ReportFixa> itens;
  final FinCores cores;
  const _Fixas(this.itens, this.cores);

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: 'Todo mês',
        subtitulo: 'Contas fixas e recorrências ativas',
        cores: cores,
        filhos: itens
            .map((f) => _Linha(
                  '${f.descricao} · dia ${f.dia}',
                  Fmt.money(f.valor),
                  cores,
                  corDireita: f.tipo == 'income'
                      ? AppColor.income
                      : AppColor.expense,
                ))
            .toList(),
      );
}

// ── 6. comparativo ──────────────────────────────────────────────────────────

class _Comparativo extends StatelessWidget {
  final ReportResumo agora;
  final ReportMesAnterior antes;
  final FinCores cores;
  const _Comparativo(this.agora, this.antes, this.cores);

  @override
  Widget build(BuildContext context) {
    final delta = agora.margem - antes.margem;
    final melhorou = delta >= 0;
    return _Bloco(
      titulo: 'Comparado a ${Fmt.monthYear(antes.mes)}',
      cores: cores,
      filhos: [
        _Linha('Entrou', _var(agora.entrou, antes.entrou), cores),
        _Linha('Saiu', _var(agora.saiu, antes.saiu), cores),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (melhorou ? AppColor.income : AppColor.expense)
                .withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Text(melhorou ? '↑' : '↓',
                  style: TextStyle(
                      color: melhorou ? AppColor.income : AppColor.expense,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  melhorou
                      ? 'A margem melhorou ${Fmt.money(delta.abs())}.'
                      : 'A margem piorou ${Fmt.money(delta.abs())}.',
                  style: TextStyle(color: cores.texto, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _var(double agora, double antes) {
    final d = agora - antes;
    final sinal = d >= 0 ? '+' : '−';
    return '${Fmt.money(agora)}  ($sinal${Fmt.money(d.abs())})';
  }
}

// ── 7. o que se decidiu ─────────────────────────────────────────────────────

class _Recomendacoes extends StatelessWidget {
  final List<ReportRecomendacao> itens;
  final FinCores cores;
  const _Recomendacoes(this.itens, this.cores);

  static const _rotulos = {
    'pending': 'Sem resposta',
    'accepted': 'Aceita',
    'declined': 'Dispensada',
    'done': 'Feita',
  };

  @override
  Widget build(BuildContext context) => _Bloco(
        titulo: 'O que foi recomendado',
        subtitulo: 'E o que você decidiu',
        cores: cores,
        filhos: itens
            .map((r) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cores.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cores.borda),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: Text(r.titulo,
                                  style: TextStyle(
                                      color: cores.texto,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600))),
                          const SizedBox(width: 10),
                          Text(_rotulos[r.estado] ?? r.estado,
                              style: TextStyle(
                                  color: cores.apagado, fontSize: 12.5)),
                        ],
                      ),
                      if (r.resposta != null && r.resposta!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('Você respondeu: ${r.resposta}',
                            style: TextStyle(
                                color: cores.apagado,
                                fontSize: 13,
                                height: 1.4)),
                      ],
                    ],
                  ),
                ))
            .toList(),
      );
}

// ── 8. a assinatura ─────────────────────────────────────────────────────────

/// Quem liberou este relatório, e quando. É o bloco que transforma a tela num
/// documento: sem ele, os números não respondem a ninguém.
class _Assinatura extends StatelessWidget {
  final ReportAprovacao a;
  final FinCores cores;
  const _Assinatura(this.a, this.cores);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColor.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColor.primary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_outlined,
                    color: AppColor.primary, size: 18),
                const SizedBox(width: 8),
                Text(
                  a.aprovadoEm == null
                      ? 'Mês aprovado'
                      : 'Aprovado em ${Fmt.date(a.aprovadoEm!)}',
                  style: TextStyle(
                      color: cores.texto,
                      fontSize: 14,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (a.nota != null && a.nota!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(a.nota!,
                  style: TextStyle(
                      color: cores.apagado, fontSize: 13.5, height: 1.45)),
            ],
          ],
        ),
      );
}
