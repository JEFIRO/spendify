// A conta e os filtros do Extrato, e o "Resumo do filtro".

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/view/accounts/money_field.dart';

const _nomes = {
  TipoDoExtrato.receita: 'Receitas',
  TipoDoExtrato.despesa: 'Despesas',
  TipoDoExtrato.transferencia: 'Transferências',
};

/// Só quais filtros foram usados: nunca a categoria, a conta nem o valor.
void _registrar(String acao) =>
    AuditLogger.registrar('acao', acao: acao, ok: true);

/// "Todas as contas" ou uma delas.
class SeletorDeConta extends StatelessWidget {
  const SeletorDeConta({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ExtratoController.instancia;
    final cs = Theme.of(context).colorScheme;
    return Obx(() {
      final nome = c.conta?.nome ?? 'Todas as contas';
      return PopupMenuButton<String>(
        tooltip: 'Escolher a conta',
        position: PopupMenuPosition.under,
        color: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusMD),
          side: BorderSide(color: cs.outlineVariant),
        ),
        // Nulo no menu é "desistiu": "Todas" vai como texto vazio.
        onSelected: (id) {
          c.contaId.value = id.isEmpty ? null : id;
          _registrar('filtro_conta');
        },
        itemBuilder: (_) => [
          for (final (id, rotulo) in [
            ('', 'Todas as contas'),
            for (final a in c.contas.contas) (a.id!, a.nome),
          ])
            CheckedPopupMenuItem(
              value: id,
              checked: id == (c.conta?.id ?? ''),
              child: Text(rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(cs.onSurface)),
            ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.spaceLG),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(PhosphorIconsLight.wallet,
                    size: AppDimens.iconMD, color: cs.onSurfaceVariant),
                const SizedBox(width: AppDimens.spaceSM),
                Flexible(
                  child: Text(nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySemiBold(cs.onSurface)),
                ),
                const SizedBox(width: AppDimens.spaceXS),
                Icon(PhosphorIconsLight.caretDown,
                    size: AppDimens.iconSM, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// A soma do que passou no filtro, com o que está ligado. Fica fora da pílula de
/// saldos porque não é saldo.
class ResumoDoFiltroView extends StatelessWidget {
  final ResumoDoFiltro f;
  final ExtratoController c;

  const ResumoDoFiltroView(this.f, {super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final x = c.filtro.value;
    final chips = <(String, FiltroDoExtrato)>[
      if (x.busca.isNotEmpty) ('"${x.busca}"', x.com(busca: '')),
      for (final t in x.tipos)
        (_nomes[t]!, x.com(tipos: {...x.tipos}..remove(t))),
      if (x.efetivados case final e?)
        (e ? 'Efetivados' : 'Pendentes', x.com(efetivados: () => null)),
      if (x.categoria case final cat?)
        (cat, x.com(categoria: () => null, subcategoria: () => null)),
      if (x.subcategoria case final sub?)
        (sub, x.com(subcategoria: () => null)),
      if (x.minimo case final m?)
        ('Desde ${Fmt.money(m)}', x.com(minimo: () => null)),
      if (x.maximo case final m?)
        ('Até ${Fmt.money(m)}', x.com(maximo: () => null)),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppDimens.spaceLG, AppDimens.spaceLG, AppDimens.spaceLG, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Resumo do filtro',
                    style: AppTypography.bodySemiBold(cs.onSurface)),
              ),
              TextButton(
                onPressed: c.limparFiltros,
                child: const Text('Limpar tudo'),
              ),
            ],
          ),
          Text(
            [
              f.quantos == 1 ? '1 lançamento' : '${f.quantos} lançamentos',
              if (f.receitas > 0) 'receitas ${Fmt.money(f.receitas)}',
              if (f.despesas > 0) 'despesas ${Fmt.money(f.despesas)}',
              if (f.transferencias > 0)
                'transferências ${Fmt.money(f.transferencias)}',
            ].join(' · '),
            style: AppTypography.body(cs.onSurface),
          ),
          const SizedBox(height: AppDimens.spaceXXS),
          Text('Os saldos continuam os do mês inteiro.',
              style: AppTypography.caption(cs.onSurfaceVariant)),
          const SizedBox(height: AppDimens.spaceSM),
          Wrap(
            spacing: AppDimens.spaceSM,
            children: [
              for (final (rotulo, sem) in chips)
                InputChip(
                  label: Text(rotulo),
                  labelStyle: AppTypography.caption(cs.onSurface),
                  backgroundColor: cs.surfaceContainerHighest,
                  side: BorderSide.none,
                  deleteIconColor: cs.onSurfaceVariant,
                  deleteButtonTooltipMessage: 'Tirar este filtro',
                  onDeleted: () => c.filtrar(sem),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> abrirFiltrosDoExtrato(BuildContext context, ExtratoController c) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: cs.surfaceContainerLow,
    builder: (_) => _FolhaDeFiltros(c),
  );
}

class _FolhaDeFiltros extends StatefulWidget {
  final ExtratoController c;
  const _FolhaDeFiltros(this.c);

  @override
  State<_FolhaDeFiltros> createState() => _FolhaDeFiltrosState();
}

class _FolhaDeFiltrosState extends State<_FolhaDeFiltros> {
  late var f = widget.c.filtro.value;
  late final _categorias = widget.c.categorias;
  late final _minimo = TextEditingController(text: textoDeMoeda(f.minimo ?? 0));
  late final _maximo = TextEditingController(text: textoDeMoeda(f.maximo ?? 0));

  @override
  void dispose() {
    _minimo.dispose();
    _maximo.dispose();
    super.dispose();
  }

  void _aplicar() {
    double? valor(TextEditingController t) {
      final v = valorDeMoeda(t.text);
      return v > 0 ? v : null;
    }

    final (min, max) = (valor(_minimo), valor(_maximo));
    // Trocados, a lista viria vazia sem explicação.
    final trocados = min != null && max != null && min > max;
    f = f.com(
      minimo: () => trocados ? max : min,
      maximo: () => trocados ? min : max,
    );
    if (f.tipos.isNotEmpty) _registrar('filtro_tipo');
    if (f.efetivados != null) _registrar('filtro_situacao');
    if (f.categoria != null) _registrar('filtro_categoria');
    if (f.minimo != null || f.maximo != null) _registrar('filtro_valor');
    widget.c.filtrar(f);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget titulo(String s) => Padding(
          padding: const EdgeInsets.only(
              top: AppDimens.spaceLG, bottom: AppDimens.spaceSM),
          child: Text(s, style: AppTypography.bodySemiBold(cs.onSurface)),
        );
    Widget chip(String rotulo, bool ligado, FiltroDoExtrato Function() como) =>
        FilterChip(
          label: Text(rotulo),
          labelStyle: AppTypography.body(
              ligado ? cs.onPrimaryContainer : cs.onSurface),
          selected: ligado,
          selectedColor: cs.primaryContainer,
          checkmarkColor: cs.onPrimaryContainer,
          backgroundColor: cs.surfaceContainerHighest,
          side: BorderSide.none,
          onSelected: (_) => setState(() => f = como()),
        );
    Widget opcoes(String? atual, Iterable<String> nomes,
            FiltroDoExtrato Function(String?) como) =>
        Wrap(
          spacing: AppDimens.spaceSM,
          children: [
            for (final n in nomes.toList()..sort())
              chip(n, n == atual, () => como(n == atual ? null : n)),
          ],
        );
    Widget campo(String rotulo, TextEditingController t) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rotulo, style: AppTypography.caption(cs.onSurfaceVariant)),
              CampoDeMoeda(
                controller: t,
                aceitaNegativo: false,
                alinhamento: TextAlign.start,
                semanticaLabel: 'Valor $rotulo',
                corDoCursor: cs.primary,
                estilo: AppTypography.amountSmall(cs.onSurface),
              ),
            ],
          ),
        );
    final subs = _categorias[f.categoria] ?? const <String>{};

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.spaceXL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Filtros', style: AppTypography.heading2(cs.onSurface)),
                  titulo('Tipo'),
                  Wrap(
                    spacing: AppDimens.spaceSM,
                    children: [
                      for (final t in TipoDoExtrato.values)
                        chip(
                          _nomes[t]!,
                          f.tipos.contains(t),
                          () => f.com(
                              tipos: f.tipos.contains(t)
                                  ? ({...f.tipos}..remove(t))
                                  : {...f.tipos, t}),
                        ),
                    ],
                  ),
                  titulo('Situação'),
                  Wrap(
                    spacing: AppDimens.spaceSM,
                    children: [
                      for (final (rotulo, v) in const [
                        ('Efetivados', true),
                        ('Pendentes', false),
                      ])
                        chip(
                          rotulo,
                          f.efetivados == v,
                          () => f.com(
                              efetivados: () => f.efetivados == v ? null : v),
                        ),
                    ],
                  ),
                  if (_categorias.isNotEmpty) ...[
                    titulo('Categoria'),
                    opcoes(
                      f.categoria,
                      _categorias.keys,
                      (n) =>
                          f.com(categoria: () => n, subcategoria: () => null),
                    ),
                  ],
                  if (subs.isNotEmpty) ...[
                    titulo('Subcategoria'),
                    opcoes(f.subcategoria, subs,
                        (n) => f.com(subcategoria: () => n)),
                  ],
                  titulo('Faixa de valor'),
                  Row(
                    children: [
                      campo('mínimo', _minimo),
                      const SizedBox(width: AppDimens.spaceLG),
                      campo('máximo', _maximo),
                    ],
                  ),
                  const SizedBox(height: AppDimens.spaceLG),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppDimens.spaceLG),
            child: Row(
              children: [
                TextButton(
                  onPressed: () {
                    widget.c.limparFiltros();
                    Navigator.of(context).pop();
                  },
                  child: const Text('Limpar tudo'),
                ),
                const SizedBox(width: AppDimens.spaceSM),
                Expanded(
                  child: FilledButton(
                    onPressed: _aplicar,
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
