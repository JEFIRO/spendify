// Wizard de diagnóstico financeiro inicial.
//
// Segue a linguagem visual do onboarding (mesmo _StepScaffold, mesmas cores,
// mesmos dots) porque para o cliente é a continuação da mesma conversa.
//
// Os quatro passos do meio — contas, cartões, dívidas e recorrências — têm a
// mesma forma: uma lista que começa vazia e um botão que abre um formulário.
// Por isso compartilham o _ListaStep em vez de repetir quatro vezes o layout.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/diagnosis/diagnosis_controller.dart';
import 'package:spendify/model/finance_models.dart';

class DiagnosisScreen extends StatelessWidget {
  const DiagnosisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(DiagnosisController());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: isDark ? AppColor.darkBg : Colors.white,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Row(
                  children: [
                    Obx(() => ctrl.currentStep.value == 0
                        ? const SizedBox(width: 40)
                        : _IconeRedondo(
                            icone: PhosphorIconsLight.arrowLeft,
                            isDark: isDark,
                            onTap: ctrl.previousStep,
                          )),
                    const Spacer(),
                    TextButton(
                      onPressed: ctrl.pular,
                      child: Text(
                        'Pular',
                        style: TextStyle(
                          color: isDark
                              ? AppColor.textSecondary
                              : AppColor.lightTextSecondary,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _Dots(isDark: isDark),
              Expanded(
                child: PageView(
                  controller: ctrl.pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _RendaStep(isDark: isDark),
                    _ContasStep(isDark: isDark),
                    _CartoesStep(isDark: isDark),
                    _DividasStep(isDark: isDark),
                    _RecorrenciasStep(isDark: isDark),
                    _ObjetivoStep(isDark: isDark),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Obx(() {
                  final ultimo =
                      ctrl.currentStep.value == DiagnosisController.totalSteps - 1;
                  return SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: ctrl.isSaving.value ? null : ctrl.nextStep,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColor.primary,
                        disabledBackgroundColor:
                            AppColor.primary.withValues(alpha: 0.5),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: ctrl.isSaving.value
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              ultimo ? 'Concluir diagnóstico' : 'Continuar',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Peças compartilhadas ─────────────────────────────────────────────────────

class _IconeRedondo extends StatelessWidget {
  final IconData icone;
  final bool isDark;
  final VoidCallback onTap;
  const _IconeRedondo({required this.icone, required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isDark ? AppColor.darkCard : AppColor.lightCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
          ),
        ),
        child: Icon(icone,
            size: 20,
            color: isDark ? AppColor.textPrimary : AppColor.lightTextPrimary),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  final bool isDark;
  const _Dots({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();
    return Obx(() => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(DiagnosisController.totalSteps, (i) {
            final ativo = i == ctrl.currentStep.value;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: ativo ? 22 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: ativo
                    ? AppColor.primary
                    : (isDark ? AppColor.darkBorder : AppColor.lightBorder),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ));
  }
}

class _StepScaffold extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final Widget child;
  final bool isDark;

  const _StepScaffold({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.child,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(emoji, style: const TextStyle(fontSize: 38)),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              color: isDark ? AppColor.textPrimary : AppColor.lightTextPrimary,
              fontSize: 25,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(
              color: isDark ? AppColor.textSecondary : AppColor.lightTextSecondary,
              fontSize: 15,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? prefixo;
  final TextInputType tipo;
  final bool isDark;

  const _Campo({
    required this.controller,
    required this.label,
    required this.isDark,
    this.prefixo,
    this.tipo = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: tipo,
      style: TextStyle(
        color: isDark ? AppColor.textPrimary : AppColor.lightTextPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefixo,
        labelStyle: TextStyle(
          color: isDark ? AppColor.textSecondary : AppColor.lightTextSecondary,
          fontSize: 14,
        ),
        prefixStyle: TextStyle(
          color: isDark ? AppColor.textPrimary : AppColor.lightTextPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        filled: true,
        fillColor: isDark ? AppColor.darkCard : AppColor.lightCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColor.primary, width: 1.6),
        ),
      ),
    );
  }
}

/// Lista que começa vazia e um botão que abre o formulário. Os quatro passos
/// do meio do wizard são todos esta mesma tela, trocando só o conteúdo.
class _ListaStep extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final String textoVazio;
  final String rotuloAdicionar;
  final List<({String titulo, String detalhe})> itens;
  final VoidCallback onAdicionar;
  final void Function(int) onRemover;
  final bool isDark;

  const _ListaStep({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.textoVazio,
    required this.rotuloAdicionar,
    required this.itens,
    required this.onAdicionar,
    required this.onRemover,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      emoji: emoji,
      title: title,
      subtitle: subtitle,
      isDark: isDark,
      child: Column(
        children: [
          Expanded(
            child: itens.isEmpty
                ? Center(
                    child: Text(
                      textoVazio,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? AppColor.textTertiary
                            : AppColor.lightTextSecondary,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: itens.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? AppColor.darkCard : AppColor.lightCard,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  itens[i].titulo,
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColor.textPrimary
                                        : AppColor.lightTextPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  itens[i].detalhe,
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColor.textSecondary
                                        : AppColor.lightTextSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: () => onRemover(i),
                            borderRadius: BorderRadius.circular(18),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(PhosphorIconsLight.trash,
                                  size: 19, color: AppColor.expense),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: onAdicionar,
              icon: const Icon(PhosphorIconsLight.plus,
                  size: 18, color: AppColor.primary),
              label: Text(
                rotuloAdicionar,
                style: const TextStyle(
                  color: AppColor.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColor.primary, width: 1.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _abrirFormulario(
  BuildContext context, {
  required String titulo,
  required bool isDark,
  required List<Widget> campos,
  required VoidCallback onSalvar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColor.darkElevated : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 20,
        bottom: MediaQuery.of(ctx).viewInsets.bottom + 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: isDark ? AppColor.textPrimary : AppColor.lightTextPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 18),
          ...campos,
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                onSalvar();
                Navigator.of(ctx).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.primary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Adicionar',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Passo 1 — renda ──────────────────────────────────────────────────────────

class _RendaStep extends StatelessWidget {
  final bool isDark;
  const _RendaStep({required this.isDark});

  static const _tipos = [
    ('fixed', 'Fixa', 'Salário todo mês no mesmo valor', PhosphorIconsLight.briefcase),
    ('variable', 'Variável', 'Comissão, autônomo, freelance', PhosphorIconsLight.chartLineUp),
    ('mixed', 'As duas', 'Um fixo mais uma parte variável', PhosphorIconsLight.intersect),
  ];

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return _StepScaffold(
      emoji: '💰',
      title: 'Como entra o seu dinheiro?',
      subtitle: 'Isso define como o app projeta os seus meses.',
      isDark: isDark,
      child: Obx(() {
        final tipo = ctrl.tipoRenda.value;
        return SingleChildScrollView(
          child: Column(
            children: [
              ..._tipos.map((t) {
                final selecionado = tipo == t.$1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => ctrl.selecionarTipoRenda(t.$1),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: selecionado
                            ? AppColor.primaryExtraSoft
                            : (isDark ? AppColor.darkCard : AppColor.lightCard),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selecionado
                              ? AppColor.primary
                              : (isDark ? AppColor.darkBorder : AppColor.lightBorder),
                          width: selecionado ? 1.6 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(t.$4,
                              size: 22,
                              color: selecionado
                                  ? AppColor.primary
                                  : (isDark
                                      ? AppColor.textSecondary
                                      : AppColor.lightTextSecondary)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.$2,
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColor.textPrimary
                                        : AppColor.lightTextPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  t.$3,
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColor.textSecondary
                                        : AppColor.lightTextSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 10),
              if (tipo == 'fixed' || tipo == 'mixed')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _Campo(
                    controller: ctrl.rendaFixaController,
                    label: 'Renda fixa por mês',
                    prefixo: 'R\$ ',
                    tipo: const TextInputType.numberWithOptions(decimal: true),
                    isDark: isDark,
                  ),
                ),
              if (tipo == 'variable' || tipo == 'mixed')
                _Campo(
                  controller: ctrl.rendaVariavelController,
                  label: 'Média da renda variável',
                  prefixo: 'R\$ ',
                  tipo: const TextInputType.numberWithOptions(decimal: true),
                  isDark: isDark,
                ),
            ],
          ),
        );
      }),
    );
  }
}

// ── Passo 2 — contas ─────────────────────────────────────────────────────────

String _nomeDoTipoDeConta(AccountKind k) => switch (k) {
      AccountKind.checking => 'Conta corrente',
      AccountKind.savings => 'Poupança',
      AccountKind.cash => 'Dinheiro',
      AccountKind.investment => 'Investimento',
      AccountKind.other => 'Outra',
    };

class _ContasStep extends StatelessWidget {
  final bool isDark;
  const _ContasStep({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return Obx(() => _ListaStep(
          emoji: '🏦',
          title: 'Onde está o seu dinheiro?',
          subtitle: 'Cadastre as contas que você usa e o saldo de hoje.',
          textoVazio: 'Nenhuma conta ainda.\nVocê pode adicionar depois, nas configurações.',
          rotuloAdicionar: 'Adicionar conta',
          isDark: isDark,
          itens: ctrl.contas
              .map((c) => (
                    titulo: c.nome,
                    detalhe:
                        '${_nomeDoTipoDeConta(c.tipo)} · ${Fmt.money(c.saldo)}',
                  ))
              .toList(),
          onRemover: ctrl.removerConta,
          onAdicionar: () {
            final nome = TextEditingController();
            final saldo = TextEditingController();
            final tipo = AccountKind.checking.obs;
            _abrirFormulario(
              context,
              titulo: 'Nova conta',
              isDark: isDark,
              campos: [
                _Campo(controller: nome, label: 'Nome (ex: Nubank)', isDark: isDark),
                const SizedBox(height: 12),
                Obx(() => DropdownButtonFormField<AccountKind>(
                      initialValue: tipo.value,
                      dropdownColor:
                          isDark ? AppColor.darkElevated : Colors.white,
                      decoration: InputDecoration(
                        labelText: 'Tipo',
                        filled: true,
                        fillColor: isDark ? AppColor.darkCard : AppColor.lightCard,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      style: TextStyle(
                        color: isDark
                            ? AppColor.textPrimary
                            : AppColor.lightTextPrimary,
                        fontSize: 15,
                      ),
                      items: AccountKind.values
                          .map((k) => DropdownMenuItem(
                                value: k,
                                child: Text(_nomeDoTipoDeConta(k)),
                              ))
                          .toList(),
                      onChanged: (v) => tipo.value = v ?? AccountKind.checking,
                    )),
                const SizedBox(height: 12),
                _Campo(
                  controller: saldo,
                  label: 'Saldo de hoje',
                  prefixo: 'R\$ ',
                  tipo: const TextInputType.numberWithOptions(decimal: true),
                  isDark: isDark,
                ),
              ],
              onSalvar: () {
                if (nome.text.trim().isEmpty) return;
                ctrl.adicionarConta(ContaRascunho(
                  nome: nome.text.trim(),
                  tipo: tipo.value,
                  saldo: DiagnosisController.parseValor(saldo.text),
                ));
              },
            );
          },
        ));
  }
}

// ── Passo 3 — cartões ────────────────────────────────────────────────────────

class _CartoesStep extends StatelessWidget {
  final bool isDark;
  const _CartoesStep({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return Obx(() => _ListaStep(
          emoji: '💳',
          title: 'Cartões de crédito',
          subtitle: 'O dia de fechamento é o que faz a fatura cair no mês certo.',
          textoVazio: 'Nenhum cartão ainda.\nSe você não usa crédito, siga adiante.',
          rotuloAdicionar: 'Adicionar cartão',
          isDark: isDark,
          itens: ctrl.cartoes
              .map((c) => (
                    titulo: c.nome,
                    detalhe: 'Fecha dia ${c.fechamento} · vence dia ${c.vencimento}'
                        '${c.limite != null ? ' · limite ${Fmt.money(c.limite!)}' : ''}',
                  ))
              .toList(),
          onRemover: ctrl.removerCartao,
          onAdicionar: () {
            final nome = TextEditingController();
            final limite = TextEditingController();
            final fechamento = TextEditingController(text: '1');
            final vencimento = TextEditingController(text: '10');
            _abrirFormulario(
              context,
              titulo: 'Novo cartão',
              isDark: isDark,
              campos: [
                _Campo(controller: nome, label: 'Nome (ex: Itaú Visa)', isDark: isDark),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Campo(
                        controller: fechamento,
                        label: 'Dia do fechamento',
                        tipo: TextInputType.number,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Campo(
                        controller: vencimento,
                        label: 'Dia do vencimento',
                        tipo: TextInputType.number,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _Campo(
                  controller: limite,
                  label: 'Limite (opcional)',
                  prefixo: 'R\$ ',
                  tipo: const TextInputType.numberWithOptions(decimal: true),
                  isDark: isDark,
                ),
              ],
              onSalvar: () {
                if (nome.text.trim().isEmpty) return;
                final lim = DiagnosisController.parseValor(limite.text);
                ctrl.adicionarCartao(CartaoRascunho(
                  nome: nome.text.trim(),
                  limite: lim > 0 ? lim : null,
                  fechamento: (int.tryParse(fechamento.text) ?? 1).clamp(1, 28),
                  vencimento: (int.tryParse(vencimento.text) ?? 10).clamp(1, 28),
                ));
              },
            );
          },
        ));
  }
}

// ── Passo 4 — dívidas ────────────────────────────────────────────────────────

class _DividasStep extends StatelessWidget {
  final bool isDark;
  const _DividasStep({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return Obx(() => _ListaStep(
          emoji: '📉',
          title: 'Você tem dívidas?',
          subtitle: 'Saber o saldo devedor é o que permite montar um plano.',
          textoVazio: 'Nenhuma dívida cadastrada.\nSe não houver, melhor ainda.',
          rotuloAdicionar: 'Adicionar dívida',
          isDark: isDark,
          itens: ctrl.dividas
              .map((d) => (
                    titulo: d.nome,
                    detalhe: 'Resta ${Fmt.money(d.restante)}'
                        '${d.parcelas != null ? ' · ${d.parcelas}x' : ''}'
                        '${d.credor.isNotEmpty ? ' · ${d.credor}' : ''}',
                  ))
              .toList(),
          onRemover: ctrl.removerDivida,
          onAdicionar: () {
            final nome = TextEditingController();
            final credor = TextEditingController();
            final restante = TextEditingController();
            final parcela = TextEditingController();
            final parcelas = TextEditingController();
            _abrirFormulario(
              context,
              titulo: 'Nova dívida',
              isDark: isDark,
              campos: [
                _Campo(
                    controller: nome,
                    label: 'O que é (ex: financiamento do carro)',
                    isDark: isDark),
                const SizedBox(height: 12),
                _Campo(controller: credor, label: 'Para quem (opcional)', isDark: isDark),
                const SizedBox(height: 12),
                _Campo(
                  controller: restante,
                  label: 'Quanto falta pagar',
                  prefixo: 'R\$ ',
                  tipo: const TextInputType.numberWithOptions(decimal: true),
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Campo(
                        controller: parcela,
                        label: 'Valor da parcela',
                        prefixo: 'R\$ ',
                        tipo: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Campo(
                        controller: parcelas,
                        label: 'Parcelas restantes',
                        tipo: TextInputType.number,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ],
              onSalvar: () {
                if (nome.text.trim().isEmpty) return;
                final p = DiagnosisController.parseValor(parcela.text);
                ctrl.adicionarDivida(DividaRascunho(
                  nome: nome.text.trim(),
                  credor: credor.text.trim(),
                  restante: DiagnosisController.parseValor(restante.text),
                  parcela: p > 0 ? p : null,
                  parcelas: int.tryParse(parcelas.text),
                ));
              },
            );
          },
        ));
  }
}

// ── Passo 5 — recorrências ───────────────────────────────────────────────────

class _RecorrenciasStep extends StatelessWidget {
  final bool isDark;
  const _RecorrenciasStep({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return Obx(() => _ListaStep(
          emoji: '🔁',
          title: 'O que se repete todo mês?',
          subtitle: 'Aluguel, assinaturas, escola, academia — e também a renda extra fixa.',
          textoVazio: 'Nada cadastrado ainda.\nContas de luz, água e streaming entram aqui.',
          rotuloAdicionar: 'Adicionar recorrência',
          isDark: isDark,
          itens: ctrl.recorrencias
              .map((r) => (
                    titulo: r.descricao,
                    detalhe:
                        '${r.tipo == 'income' ? 'Entra' : 'Sai'} ${Fmt.money(r.valor)}'
                        ' · todo dia ${r.dia}',
                  ))
              .toList(),
          onRemover: ctrl.removerRecorrencia,
          onAdicionar: () {
            final descricao = TextEditingController();
            final valor = TextEditingController();
            final dia = TextEditingController(text: '5');
            final tipo = 'expense'.obs;
            _abrirFormulario(
              context,
              titulo: 'Nova recorrência',
              isDark: isDark,
              campos: [
                _Campo(
                    controller: descricao,
                    label: 'Descrição (ex: aluguel)',
                    isDark: isDark),
                const SizedBox(height: 12),
                Obx(() => Row(
                      children: [
                        Expanded(
                          child: _BotaoTipo(
                            rotulo: 'Sai',
                            selecionado: tipo.value == 'expense',
                            cor: AppColor.expense,
                            isDark: isDark,
                            onTap: () => tipo.value = 'expense',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _BotaoTipo(
                            rotulo: 'Entra',
                            selecionado: tipo.value == 'income',
                            cor: AppColor.income,
                            isDark: isDark,
                            onTap: () => tipo.value = 'income',
                          ),
                        ),
                      ],
                    )),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Campo(
                        controller: valor,
                        label: 'Valor',
                        prefixo: 'R\$ ',
                        tipo: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Campo(
                        controller: dia,
                        label: 'Dia do mês',
                        tipo: TextInputType.number,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ],
              onSalvar: () {
                if (descricao.text.trim().isEmpty) return;
                ctrl.adicionarRecorrencia(RecorrenciaRascunho(
                  descricao: descricao.text.trim(),
                  valor: DiagnosisController.parseValor(valor.text),
                  tipo: tipo.value,
                  dia: (int.tryParse(dia.text) ?? 5).clamp(1, 28),
                ));
              },
            );
          },
        ));
  }
}

class _BotaoTipo extends StatelessWidget {
  final String rotulo;
  final bool selecionado;
  final Color cor;
  final bool isDark;
  final VoidCallback onTap;

  const _BotaoTipo({
    required this.rotulo,
    required this.selecionado,
    required this.cor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selecionado
              ? cor.withValues(alpha: 0.14)
              : (isDark ? AppColor.darkCard : AppColor.lightCard),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selecionado
                ? cor
                : (isDark ? AppColor.darkBorder : AppColor.lightBorder),
            width: selecionado ? 1.6 : 1,
          ),
        ),
        child: Text(
          rotulo,
          style: TextStyle(
            color: selecionado
                ? cor
                : (isDark ? AppColor.textSecondary : AppColor.lightTextSecondary),
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ── Passo 6 — objetivo ───────────────────────────────────────────────────────

class _ObjetivoStep extends StatelessWidget {
  final bool isDark;
  const _ObjetivoStep({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<DiagnosisController>();

    return _StepScaffold(
      emoji: '🎯',
      title: 'Qual é o seu objetivo?',
      subtitle: 'Um só, o mais importante. Dá para cadastrar outros depois.',
      isDark: isDark,
      child: SingleChildScrollView(
        child: Column(
          children: [
            _Campo(
              controller: ctrl.objetivoNomeController,
              label: 'Objetivo (ex: reserva de emergência)',
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            _Campo(
              controller: ctrl.objetivoValorController,
              label: 'Quanto você quer juntar',
              prefixo: 'R\$ ',
              tipo: const TextInputType.numberWithOptions(decimal: true),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            Obx(() {
              final data = ctrl.objetivoData.value;
              return InkWell(
                onTap: () async {
                  final agora = DateTime.now();
                  final escolhida = await showDatePicker(
                    context: context,
                    initialDate: data ?? DateTime(agora.year + 1, agora.month),
                    firstDate: agora,
                    lastDate: DateTime(agora.year + 30),
                    locale: const Locale('pt', 'BR'),
                  );
                  if (escolhida != null) ctrl.objetivoData.value = escolhida;
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
                  decoration: BoxDecoration(
                    color: isDark ? AppColor.darkCard : AppColor.lightCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(PhosphorIconsLight.calendarBlank,
                          size: 20,
                          color: isDark
                              ? AppColor.textSecondary
                              : AppColor.lightTextSecondary),
                      const SizedBox(width: 12),
                      Text(
                        data == null
                            ? 'Para quando? (opcional)'
                            : Fmt.fullDate(data),
                        style: TextStyle(
                          color: data == null
                              ? (isDark
                                  ? AppColor.textSecondary
                                  : AppColor.lightTextSecondary)
                              : (isDark
                                  ? AppColor.textPrimary
                                  : AppColor.lightTextPrimary),
                          fontSize: 15,
                          fontWeight:
                              data == null ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
