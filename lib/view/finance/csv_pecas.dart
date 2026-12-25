// As peças que a importação de planilha, os modelos e o assistente dividem.
//
// O que cada coluna é e como o arquivo está escrito se escolhe do mesmo jeito nas
// três telas; se fossem três cópias, uma delas acabaria lendo diferente.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/natureza_csv.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';
import 'package:spendify/view/cards/card_visual.dart';

/// Uma animação curta, ou nenhuma para quem pediu menos movimento.
Duration duracaoCurta(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);

Color corDaEntrada(ColorScheme cs) =>
    tintaLegivel(AppColor.income, cs.surfaceContainerLow);
Color corDaSaida(ColorScheme cs) =>
    tintaLegivel(cs.error, cs.surfaceContainerLow);
Color corDoLink(ColorScheme cs) =>
    tintaLegivel(cs.primary, cs.surfaceContainerLow);

String valorComSinal(double v) => '${v < 0 ? '−' : '+'} ${Fmt.money(v.abs())}';

String quantos(int n, String um, String varios) =>
    '${Fmt.integer(n)} ${n == 1 ? um : varios}';

class CartaoCsv extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? borda;
  const CartaoCsv({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppDimens.spaceLG),
    this.borda,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Material, e não Container: o toque das linhas de dentro precisa aparecer.
    return Material(
      color: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.radiusLG),
        side: BorderSide(color: borda ?? cs.outlineVariant),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Um recado com ícone: o que dá para fazer, sem alarme.
class AvisoCsv extends StatelessWidget {
  final PhosphorIconData icone;
  final String texto;
  final bool erro;
  const AvisoCsv(this.texto,
      {super.key, this.icone = PhosphorIconsLight.info, this.erro = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cor = erro ? corDaSaida(cs) : cs.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.spaceSM),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: PhosphorIcon(icone, size: AppDimens.iconSM, color: cor),
            ),
          ),
          const SizedBox(width: AppDimens.spaceSM),
          Expanded(child: Text(texto, style: AppTypography.caption(cor))),
        ],
      ),
    );
  }
}

/// O desenho do banco, da conta ou do cartão de um modelo.
class DesenhoDoModelo extends StatelessWidget {
  final String? bancoId;
  final AccountModel? conta;
  final CardModel? cartao;
  const DesenhoDoModelo({super.key, this.bancoId, this.conta, this.cartao});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (bancoId != null) {
      return AvatarDaInstituicao(
          nome: BankCatalog.porId(bancoId)?.nome ?? '',
          imagemId: bancoId,
          tamanho: AppDimens.iconBadgeSize);
    }
    if (conta case final c?) {
      return SeloDaConta(conta: c, tamanho: AppDimens.iconBadgeSize);
    }
    return Container(
      width: AppDimens.iconBadgeSize,
      height: AppDimens.iconBadgeSize,
      decoration: BoxDecoration(
          color: cs.surfaceContainerHigh, shape: BoxShape.circle),
      child: PhosphorIcon(
          cartao == null
              ? PhosphorIconsLight.fileCsv
              : PhosphorIconsLight.creditCard,
          size: AppDimens.iconMD,
          color: cs.onSurfaceVariant),
    );
  }
}

InputDecoration campoCsv(BuildContext context, String rotulo, {String? ajuda}) {
  final cs = Theme.of(context).colorScheme;
  return InputDecoration(
    labelText: rotulo,
    helperText: ajuda,
    helperMaxLines: 3,
    labelStyle: AppTypography.body(cs.onSurfaceVariant),
    helperStyle: AppTypography.caption(cs.onSurfaceVariant),
    filled: true,
    fillColor: cs.surfaceContainerLow,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimens.radiusMD),
      borderSide: BorderSide(color: cs.outlineVariant),
    ),
  );
}

/// De qual conta ou cartão é o arquivo. O valor é `c:id`, `k:id` ou vazio.
class SeletorDeDestino extends StatelessWidget {
  final List<AccountModel> contas;
  final List<CardModel> cartoes;
  final String valor;
  final ValueChanged<String> aoEscolher;
  final String? rotulo;

  /// Oferece "Nenhuma": no modelo, a conta padrão é opcional.
  final bool opcional;

  const SeletorDeDestino({
    super.key,
    required this.contas,
    required this.cartoes,
    required this.valor,
    required this.aoEscolher,
    this.rotulo,
    this.opcional = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final opcoes = {
      if (opcional) '': const Text('Nenhuma'),
      for (final a in contas) 'c:${a.id}': RotuloDaConta(conta: a) as Widget,
      for (final c in cartoes) 'k:${c.id}': RotuloDoCartao(cartao: c),
    };
    return DropdownButtonFormField<String>(
      // O app pode trocar a escolha: a chave refaz o campo, que só lê o valor
      // inicial uma vez.
      key: ValueKey('$valor|${opcoes.length}'),
      isExpanded: true,
      itemHeight: null,
      initialValue: opcoes.containsKey(valor) ? valor : null,
      dropdownColor: cs.surfaceContainerHigh,
      decoration: campoCsv(
          context,
          rotulo ??
              (cartoes.isEmpty
                  ? 'De qual conta é este extrato'
                  : 'De qual conta ou cartão é')),
      style: AppTypography.body(cs.onSurface),
      items: [
        for (final MapEntry(:key, :value) in opcoes.entries)
          DropdownMenuItem(value: key, child: value),
      ],
      onChanged: (v) {
        if (v != null && v != valor) aoEscolher(v);
      },
    );
  }
}

/// Lista de opções numa folha que sobe de baixo. Devolve a escolhida.
Future<T?> escolherNaFolha<T>(
  BuildContext context, {
  required String titulo,
  required List<(String? secao, T valor, String rotulo, Widget? desenho)> opcoes,
  T? atual,
}) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cs.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(AppDimens.radiusXXL)),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: AppDimens.spaceLG),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.spaceXXL, 0,
                  AppDimens.spaceXXL, AppDimens.spaceSM),
              child: Text(titulo, style: AppTypography.heading3(cs.onSurface)),
            ),
            for (final (secao, valor, rotulo, desenho) in opcoes) ...[
              if (secao != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppDimens.spaceXXL,
                      AppDimens.spaceMD, AppDimens.spaceXXL, AppDimens.spaceXS),
                  child: Text(secao,
                      style: AppTypography.captionSemiBold(
                          cs.onSurfaceVariant)),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.spaceXXL),
                leading: desenho,
                title: Text(rotulo, style: AppTypography.body(cs.onSurface)),
                selected: valor == atual,
                trailing: valor == atual
                    ? PhosphorIcon(PhosphorIconsLight.check,
                        color: cs.onSurface, size: AppDimens.iconMD)
                    : null,
                onTap: () => Navigator.of(ctx).pop(valor),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────── o que é cada coluna

/// As primeiras linhas do arquivo, com um botão em cima de cada coluna que diz o
/// que ela é.
class TabelaDeColunas extends StatelessWidget {
  final List<String> titulos;
  final List<List<String>> amostra;
  final Map<int, CampoCsv> colunas;
  final void Function(int indice, CampoCsv campo) aoEscolher;

  const TabelaDeColunas({
    super.key,
    required this.titulos,
    required this.amostra,
    required this.colunas,
    required this.aoEscolher,
  });

  static const _largura = 168.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, titulo) in titulos.indexed)
            _coluna(context, cs, i, titulo),
        ],
      ),
    );
  }

  Widget _coluna(BuildContext context, ColorScheme cs, int i, String titulo) {
    final campo = colunas[i] ?? CampoCsv.ignorar;
    final usada = campo != CampoCsv.ignorar;
    return Container(
      width: _largura,
      margin: const EdgeInsets.only(right: AppDimens.spaceSM),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: 'Coluna $titulo: ${campo.rotulo}. Toque para mudar',
            excludeSemantics: true,
            child: Material(
              color: usada ? cs.primaryContainer : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppDimens.radiusMD),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () async {
                  final novo = await escolherNaFolha<CampoCsv>(
                    context,
                    titulo: 'O que é "$titulo"?',
                    atual: campo,
                    opcoes: [
                      for (final c in CampoCsv.values)
                        (null, c, c.rotulo, null),
                    ],
                  );
                  if (novo != null && novo != campo) aoEscolher(i, novo);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.spaceMD,
                        vertical: AppDimens.spaceSM),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            campo.rotulo,
                            style: AppTypography.captionSemiBold(usada
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant),
                          ),
                        ),
                        PhosphorIcon(PhosphorIconsLight.caretDown,
                            size: AppDimens.iconXS,
                            color: usada
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDimens.spaceSM),
          Text(titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.captionSemiBold(cs.onSurface)),
          for (final l in amostra)
            Text(
              i < l.length && l[i].isNotEmpty ? l[i] : '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(cs.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

/// "Assim será lida: 01/11/2026 · − R$ 26,04 · Transferência enviada pelo Pix".
class LinhaAoVivo extends StatelessWidget {
  final LeituraCsv leitura;
  const LinhaAoVivo(this.leitura, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = leitura.linhas.firstOrNull;
    final texto = l == null
        ? leitura.entendida
            ? 'Nenhuma linha foi entendida com estas colunas.'
            : 'Diga qual coluna é a data e qual é o valor.'
        : 'Assim será lida: ${Fmt.date(l.data)} · ${valorComSinal(l.valor)} · '
            '${l.descricao}'
            '${l.natureza == NaturezaCsv.transferencia ? ' (transferência)' : ''}';
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: duracaoCurta(context),
        child: Container(
          key: ValueKey(texto),
          width: double.infinity,
          padding: const EdgeInsets.all(AppDimens.spaceMD),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppDimens.radiusMD),
          ),
          child: Text(
            texto,
            style: AppTypography.body(l == null
                ? tintaLegivel(cs.error, cs.surfaceContainerHigh)
                : cs.onSurface),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────── como o arquivo está escrito

/// Separador, datas, sinais e o resto. [usado] é o que o app entendeu, para dizer
/// o que "Automático" quer dizer neste arquivo.
class OpcoesDeFormato extends StatelessWidget {
  final FormatoCsv formato;
  final FormatoCsv? usado;
  final ValueChanged<FormatoCsv> aoMudar;
  const OpcoesDeFormato({
    super.key,
    required this.formato,
    required this.aoMudar,
    this.usado,
  });

  Widget _campo<T>(BuildContext context, String rotulo, T? valor,
      Map<T, String> opcoes, T? achado, void Function(T?) aoEscolher) {
    final cs = Theme.of(context).colorScheme;
    final nome = achado == null ? null : opcoes[achado];
    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.spaceMD),
      child: DropdownButtonFormField<T?>(
        key: ValueKey((rotulo, valor, achado)),
        isExpanded: true,
        itemHeight: null,
        initialValue: valor,
        dropdownColor: cs.surfaceContainerHigh,
        decoration: campoCsv(context, rotulo),
        style: AppTypography.body(cs.onSurface),
        items: [
          DropdownMenuItem(
              value: null,
              child: Text(nome == null ? 'Automático' : 'Automático: $nome')),
          for (final MapEntry(:key, :value) in opcoes.entries)
            DropdownMenuItem(value: key, child: Text(value)),
        ],
        onChanged: (v) {
          if (v != valor) aoEscolher(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pular = formato.linhasAPular;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _campo<String>(
          context, 'Separador das colunas', formato.separador, separadoresCsv,
          usado?.separador,
          // As colunas mudam de lugar: as escolhas antigas não valem mais.
          (v) => aoMudar(
              formato.copyWith(separador: () => v, colunas: const {})),
        ),
        _campo<FormatoDeData>(
          context, 'Formato da data', formato.data,
          {for (final f in FormatoDeData.values) f: f.rotulo}, usado?.data,
          (v) => aoMudar(formato.copyWith(data: () => v)),
        ),
        _campo<FormatoDeNumero>(
          context, 'Formato do valor', formato.numero,
          {for (final f in FormatoDeNumero.values) f: f.rotulo}, usado?.numero,
          (v) => aoMudar(formato.copyWith(numero: () => v)),
        ),
        _campo<CodificacaoCsv>(
          context, 'Letras e acentos', formato.codificacao,
          {for (final c in CodificacaoCsv.values) c: c.rotulo},
          usado?.codificacao,
          (v) => aoMudar(formato.copyWith(codificacao: () => v)),
        ),
        const SizedBox(height: AppDimens.spaceSM),
        Row(
          children: [
            Expanded(
              child: Text('Linhas a pular no começo',
                  style: AppTypography.body(cs.onSurface)),
            ),
            IconButton(
              tooltip: 'Pular uma linha a menos',
              onPressed: pular == null
                  ? null
                  : () => aoMudar(formato.copyWith(
                      linhasAPular: () => pular == 0 ? null : pular - 1,
                      colunas: const {})),
              icon: const PhosphorIcon(PhosphorIconsLight.minus),
            ),
            Text(pular == null ? 'Auto' : '$pular',
                style: AppTypography.bodySemiBoldTabular(cs.onSurface)),
            IconButton(
              tooltip: 'Pular mais uma linha',
              onPressed: () => aoMudar(formato.copyWith(
                  linhasAPular: () => pular == null ? 0 : pular + 1,
                  colunas: const {})),
              icon: const PhosphorIcon(PhosphorIconsLight.plus),
            ),
          ],
        ),
        _chave(context, 'A primeira linha tem os títulos',
            (formato.temCabecalho ?? usado?.temCabecalho) ?? true,
            (v) => aoMudar(
                formato.copyWith(temCabecalho: () => v, colunas: const {}))),
        _chave(context, 'Inverter entradas e saídas', formato.inverterSinais,
            (v) => aoMudar(formato.copyWith(inverterSinais: v)),
            ajuda: 'Ligue se os gastos aparecem como dinheiro que entrou.'),
        _chave(context, 'Entrar já como efetivada', formato.efetivada,
            (v) => aoMudar(formato.copyWith(efetivada: v)),
            ajuda: 'Desligado, cada lançamento espera você em "A confirmar". '
                'Ligado, já conta no saldo.'),
        const SizedBox(height: AppDimens.spaceSM),
        ListaDeTextos(
          rotulo: 'Ignorar linhas que tenham',
          exemplo: 'Ex.: saldo do dia',
          textos: formato.ignorarSeContem,
          aoMudar: (t) => aoMudar(formato.copyWith(ignorarSeContem: t)),
        ),
      ],
    );
  }

  Widget _chave(BuildContext context, String rotulo, bool valor,
      ValueChanged<bool> aoMudar,
      {String? ajuda}) {
    final cs = Theme.of(context).colorScheme;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(rotulo, style: AppTypography.body(cs.onSurface)),
      subtitle: ajuda == null
          ? null
          : Text(ajuda, style: AppTypography.caption(cs.onSurfaceVariant)),
      value: valor,
      onChanged: aoMudar,
    );
  }
}

/// Um campo que junta textos curtos em etiquetas.
class ListaDeTextos extends StatefulWidget {
  final String rotulo;
  final String exemplo;
  final List<String> textos;
  final ValueChanged<List<String>> aoMudar;
  const ListaDeTextos({
    super.key,
    required this.rotulo,
    required this.exemplo,
    required this.textos,
    required this.aoMudar,
  });

  @override
  State<ListaDeTextos> createState() => _ListaDeTextosState();
}

class _ListaDeTextosState extends State<ListaDeTextos> {
  final _campo = TextEditingController();

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  void _acrescentar() {
    final t = _campo.text.trim();
    _campo.clear();
    if (t.isEmpty || widget.textos.contains(t)) return;
    widget.aoMudar([...widget.textos, t]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _campo,
          maxLength: 60,
          style: AppTypography.body(cs.onSurface),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _acrescentar(),
          decoration: campoCsv(context, widget.rotulo).copyWith(
            hintText: widget.exemplo,
            counterText: '',
            suffixIcon: IconButton(
              tooltip: 'Acrescentar',
              onPressed: _acrescentar,
              icon: const PhosphorIcon(PhosphorIconsLight.plus),
            ),
          ),
        ),
        if (widget.textos.isNotEmpty)
          Wrap(
            spacing: AppDimens.spaceSM,
            children: [
              for (final t in widget.textos)
                InputChip(
                  label: Text(t, style: AppTypography.caption(cs.onSurface)),
                  deleteButtonTooltipMessage: 'Tirar',
                  onDeleted: () => widget.aoMudar(
                      [for (final x in widget.textos) if (x != t) x]),
                ),
            ],
          ),
      ],
    );
  }
}

/// Uma seção recolhida, como "Ajustar leitura" e "Opções".
class Recolhida extends StatelessWidget {
  final String titulo;
  final bool aberta;
  final List<Widget> children;
  const Recolhida({
    super.key,
    required this.titulo,
    required this.children,
    this.aberta = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CartaoCsv(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        initiallyExpanded: aberta,
        shape: const Border(),
        collapsedShape: const Border(),
        expansionAnimationStyle:
            AnimationStyle(duration: duracaoCurta(context)),
        leading: PhosphorIcon(PhosphorIconsLight.slidersHorizontal,
            size: AppDimens.iconMD, color: cs.onSurfaceVariant),
        title: Text(titulo, style: AppTypography.bodySemiBold(cs.onSurface)),
        childrenPadding: const EdgeInsets.fromLTRB(
            AppDimens.spaceLG, 0, AppDimens.spaceLG, AppDimens.spaceLG),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Pede uma confirmação. Só para o que apaga.
Future<bool> confirmarCsv(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String acao,
}) async {
  final cs = Theme.of(context).colorScheme;
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: cs.surfaceContainerHigh,
          title: Text(titulo, style: AppTypography.heading3(cs.onSurface)),
          content: Text(texto, style: AppTypography.body(cs.onSurfaceVariant)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancelar',
                  style: AppTypography.bodySemiBold(cs.onSurfaceVariant)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(acao,
                  style: AppTypography.bodySemiBold(
                      tintaLegivel(cs.error, cs.surfaceContainerHigh))),
            ),
          ],
        ),
      ) ??
      false;
}

/// Pede um nome de modelo. [salvar] devolve o que impede, ou nulo.
Future<bool> pedirNomeDoModelo(
  BuildContext context, {
  required String titulo,
  required String sugestao,
  required Future<String?> Function(String nome) salvar,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) =>
          _DialogoDeNome(titulo: titulo, sugestao: sugestao, salvar: salvar),
    ) ??
    false;

class _DialogoDeNome extends StatefulWidget {
  final String titulo;
  final String sugestao;
  final Future<String?> Function(String) salvar;
  const _DialogoDeNome(
      {required this.titulo, required this.sugestao, required this.salvar});

  @override
  State<_DialogoDeNome> createState() => _DialogoDeNomeState();
}

class _DialogoDeNomeState extends State<_DialogoDeNome> {
  late final _nome = TextEditingController(text: widget.sugestao);
  String? _problema;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final problema = await widget.salvar(_nome.text);
    if (!mounted) return;
    if (problema == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _problema = problema);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: cs.surfaceContainerHigh,
      scrollable: true,
      title:
          Text(widget.titulo, style: AppTypography.heading3(cs.onSurface)),
      content: TextField(
        controller: _nome,
        autofocus: true,
        maxLength: 60,
        style: AppTypography.bodyLarge(cs.onSurface),
        onSubmitted: (_) => _salvar(),
        decoration: campoCsv(context, 'Nome do modelo')
            .copyWith(errorText: _problema, errorMaxLines: 3),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancelar',
              style: AppTypography.bodySemiBold(cs.onSurfaceVariant)),
        ),
        TextButton(
          onPressed: _salvar,
          child: Text('Salvar',
              style: AppTypography.bodySemiBold(
                  tintaLegivel(cs.primary, cs.surfaceContainerHigh))),
        ),
      ],
    );
  }
}

/// As opções de uma linha ou de um modelo, num menu pequeno.
PopupMenuButton<VoidCallback> menuCsv(
  BuildContext context, {
  required String dica,
  required List<OpcaoDoMenuCsv> opcoes,
}) {
  final cs = Theme.of(context).colorScheme;
  return PopupMenuButton<VoidCallback>(
    tooltip: dica,
    color: cs.surfaceContainerHigh,
    icon: PhosphorIcon(PhosphorIconsLight.dotsThreeVertical,
        color: cs.onSurfaceVariant),
    onSelected: (f) => f(),
    itemBuilder: (_) => [
      for (final (rotulo, icone, aoTocar) in opcoes)
        PopupMenuItem(
          value: aoTocar ?? () {},
          enabled: aoTocar != null,
          child: Row(
            children: [
              PhosphorIcon(icone,
                  size: AppDimens.iconMD, color: cs.onSurfaceVariant),
              const SizedBox(width: AppDimens.spaceMD),
              Flexible(
                child: Text(rotulo,
                    style: AppTypography.body(aoTocar == null
                        ? cs.onSurfaceVariant
                        : cs.onSurface)),
              ),
            ],
          ),
        ),
    ],
  );
}

typedef OpcaoDoMenuCsv = (
  String rotulo,
  PhosphorIconData icone,
  VoidCallback? aoTocar,
);
