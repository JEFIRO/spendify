// As três folhas que as ações de uma linha de "Despesas por categoria" abrem:
// as tags usadas na categoria no mês, a tendência dela nos últimos seis meses,
// e a edição da própria categoria.
//
// A tendência busca direto no ledger — seis meses não cabem no mês carregado
// pelo cabeçalho, e carregar seis vezes o mês inteiro só para desenhar uma
// linha seria caro. A consulta pede o necessário: data, valor e categoria.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/color_picker_dialog.dart';
import 'package:spendify/view/shared/icon_catalog.dart';
import 'package:spendify/view/shared/icon_picker_dialog.dart';

Future<T?> _folha<T>(BuildContext context, Widget filho) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: cs.surfaceContainerLow,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => SafeArea(top: false, child: filho),
  );
}

Widget _tituloDaFolha(
  BuildContext context, {
  required String titulo,
  required String subtitulo,
  required Color cor,
  IconData? icone,
}) {
  final cs = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
    child: Row(
      children: [
        if (icone != null) ...[
          DiscoDeCategoria(cor: cor, icone: icone, tamanho: 40),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(titulo, style: ResumoTokens.titulo(cs)),
              const SizedBox(height: 2),
              Text(subtitulo, style: ResumoTokens.rotulo(cs)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Tags da categoria no mês
// ─────────────────────────────────────────────────────────────────────────────

/// As hashtags que o cliente usou nesta categoria dentro do mês, com o quanto
/// cada uma levou. Vazio é o caso comum: hashtag só existe quando ele criou.
Future<void> abrirTagsDaCategoria(
  BuildContext context, {
  required String nome,
  required Color cor,
  required DateTime mes,
  required Map<String, double> porTag,
}) {
  final entradas = porTag.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  return _folha<void>(
    context,
    Builder(
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tituloDaFolha(
              context,
              titulo: 'Tags de $nome',
              subtitulo: Fmt.fullMonthYear(mes),
              cor: cor,
              icone: PhosphorIconsLight.tag,
            ),
            if (entradas.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: VazioDoCard(
                  icone: PhosphorIconsLight.tag,
                  mensagem:
                      'Nenhuma tag usada em $nome neste mês. As tags aparecem '
                      'aqui quando você marca um lançamento.',
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    for (final e in entradas)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                e.key.startsWith('#') ? e.key : '#${e.key}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ResumoTokens.nome(cs).copyWith(
                                  fontSize: 15,
                                  color: cs.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              Fmt.money(e.value),
                              style: ResumoTokens.valor(cs.onSurface)
                                  .copyWith(fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Tendência: os últimos seis meses da categoria
// ─────────────────────────────────────────────────────────────────────────────

/// Um mês da série.
@immutable
class PontoDaTendencia {
  final DateTime mes;
  final double total;

  const PontoDaTendencia({required this.mes, required this.total});
}

/// Os seis meses terminando em `ate` (inclusive), somando as despesas de
/// `categoria` em cada um.
///
/// Função pura: a lista de linhas entra, a série sai — e é assim que
/// test/resumo_cards_test.dart afirma a regra sem tocar no banco.
List<PontoDaTendencia> serieDaCategoria(
  List<({DateTime data, double valor, String categoria})> linhas,
  String categoria,
  DateTime ate, {
  int meses = 6,
}) {
  final alvo = categoria.trim().toLowerCase();
  final base = DateTime(ate.year, ate.month);

  final somas = <DateTime, double>{
    for (var i = meses - 1; i >= 0; i--)
      DateTime(base.year, base.month - i): 0.0,
  };

  for (final l in linhas) {
    if (l.categoria.trim().toLowerCase() != alvo) continue;
    if (l.valor >= 0) continue;
    final chave = DateTime(l.data.year, l.data.month);
    if (!somas.containsKey(chave)) continue;
    somas[chave] = somas[chave]! + -l.valor;
  }

  final chaves = somas.keys.toList()..sort((a, b) => a.compareTo(b));
  return [
    for (final k in chaves) PontoDaTendencia(mes: k, total: somas[k]!),
  ];
}

Future<void> abrirTendenciaDaCategoria(
  BuildContext context, {
  required String nome,
  required Color cor,
  required IconData icone,
}) =>
    _folha<void>(
      context,
      _FolhaDeTendencia(nome: nome, cor: cor, icone: icone),
    );

class _FolhaDeTendencia extends StatefulWidget {
  final String nome;
  final Color cor;
  final IconData icone;

  const _FolhaDeTendencia({
    required this.nome,
    required this.cor,
    required this.icone,
  });

  @override
  State<_FolhaDeTendencia> createState() => _FolhaDeTendenciaState();
}

class _FolhaDeTendenciaState extends State<_FolhaDeTendencia> {
  List<PontoDaTendencia>? _serie;
  bool _falhou = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _leitura.encerrar();
    super.dispose();
  }

  late final _leitura = LeituraDeTela(_ler);

  void _carregar() {
    setState(() => _falhou = false);
    _leitura.rodar();
  }

  Future<void> _ler() async {
    final agora = DateTime.now();
    final inicio = DateTime(agora.year, agora.month - 5);

    try {
      final usuario = supabaseC.auth.currentUser;
      if (usuario == null) throw StateError('Sem sessão ativa');

      final linhas = await supabaseC
          .from('transactions')
          .select('date, amount, type, category')
          .eq('user_id', usuario.id)
          .eq('type', 'expense')
          .gte('date', inicio.toIso8601String());

      final convertidas =
          <({DateTime data, double valor, String categoria})>[];
      for (final l in (linhas as List).cast<Map<String, dynamic>>()) {
        final data = DateTime.tryParse('${l['date']}');
        if (data == null) continue;
        convertidas.add((
          data: data,
          // O ledger grava a despesa em módulo e o sinal vem do `type`; aqui
          // ele é reposto para `serieDaCategoria` usar a mesma convenção do
          // resto do app.
          valor: -((l['amount'] as num?) ?? 0).toDouble().abs(),
          categoria: '${l['category'] ?? ''}',
        ));
      }

      if (!mounted || LeituraDeTela.superada) return;
      setState(() {
        _falhou = false;
        _serie = serieDaCategoria(convertidas, widget.nome, agora);
      });
    } catch (e) {
      debugPrint('Tendência da categoria: falha ao carregar — $e');
      LeituraDeTela.falhou();
      if (mounted && _serie == null) setState(() => _falhou = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final serie = _serie;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tituloDaFolha(
          context,
          titulo: widget.nome,
          subtitulo: 'Últimos 6 meses',
          cor: widget.cor,
          icone: widget.icone,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: SizedBox(
            height: 190,
            child: _falhou
                ? ErroDoCard(
                    mensagem: 'Não deu para carregar a tendência.',
                    aoTentarDeNovo: _carregar,
                  )
                : serie == null
                    ? const EsqueletoDoCard(linhas: 0, alturaDoBloco: 180)
                    : _Linha(serie: serie, cor: widget.cor, cs: cs),
          ),
        ),
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  final List<PontoDaTendencia> serie;
  final Color cor;
  final ColorScheme cs;

  const _Linha({required this.serie, required this.cor, required this.cs});

  @override
  Widget build(BuildContext context) {
    final maximo = serie.fold<double>(0, (a, p) => p.total > a ? p.total : a);
    // Teto com folga, e nunca zero: um eixo de 0 a 0 desenha a linha em cima
    // da borda.
    final teto = maximo <= 0 ? 100.0 : maximo * 1.25;

    return RepaintBoundary(
        child: LineChart(
      LineChartData(
        minY: 0,
        maxY: teto,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: teto / 3,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: cs.outlineVariant, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (valor, _) {
                final i = valor.round();
                if (i < 0 || i >= serie.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    Fmt.monthShort(serie[i].mes).toLowerCase(),
                    style: ResumoTokens.rotulo(cs).copyWith(fontSize: 11),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => cs.surfaceContainerHighest,
            getTooltipItems: (pontos) => [
              for (final p in pontos)
                LineTooltipItem(
                  Fmt.money(p.y),
                  ResumoTokens.valorPequeno(cs.onSurface),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            isCurved: true,
            curveSmoothness: 0.28,
            preventCurveOverShooting: true,
            color: cor,
            barWidth: 2.5,
            dotData: FlDotData(
              show: true,
              getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                radius: 3.5,
                color: cs.surfaceContainerLow,
                strokeWidth: 2.5,
                strokeColor: cor,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              color: cor.withValues(alpha: 0.14),
            ),
            spots: [
              for (var i = 0; i < serie.length; i++)
                FlSpot(i.toDouble(), serie[i].total),
            ],
          ),
        ],
      ),
    ));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Editar categoria
// ─────────────────────────────────────────────────────────────────────────────

/// Edita o que esta tela mostra de uma categoria: nome, cor, ícone e se ela
/// entra em "Despesas por Categoria".
///
/// Deliberadamente curta: subcategoria, tipo e ordem se mexem na tela de
/// categorias, e trazer aquele formulário inteiro para dentro de um card do
/// Resumo daria duas telas para manter com a mesma função.
///
/// Devolve `true` quando gravou.
Future<bool?> abrirEdicaoDeCategoria(BuildContext context, Categoria c) =>
    _folha<bool>(context, _FolhaDeEdicao(categoria: c));

class _FolhaDeEdicao extends StatefulWidget {
  final Categoria categoria;

  const _FolhaDeEdicao({required this.categoria});

  @override
  State<_FolhaDeEdicao> createState() => _FolhaDeEdicaoState();
}

class _FolhaDeEdicaoState extends State<_FolhaDeEdicao> {
  late final TextEditingController _nome =
      TextEditingController(text: widget.categoria.nome);
  late Color _cor = widget.categoria.cor;
  late String _icone = widget.categoria.iconeNome;
  late bool _noResumo = widget.categoria.mostrarNoResumo;

  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      setState(() => _erro = 'A categoria precisa de um nome.');
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      await CategoriesRepository().atualizar(
        widget.categoria.copyWith(
          nome: nome,
          corValor: _cor.toARGB32(),
          iconeNome: _icone,
          mostrarNoResumo: _noResumo,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Editar categoria: falha ao salvar — $e');
      if (mounted) {
        setState(() {
          _salvando = false;
          _erro = 'Não deu para salvar. Tente de novo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      // Sobe com o teclado: o campo de nome é a primeira coisa que se mexe.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tituloDaFolha(
            context,
            titulo: 'Editar categoria',
            subtitulo: widget.categoria.nome,
            cor: _cor,
            icone: iconePeloNome(_icone),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nome,
                  textCapitalization: TextCapitalization.sentences,
                  style: ResumoTokens.nome(cs),
                  decoration: InputDecoration(
                    labelText: 'Nome',
                    errorText: _erro,
                    filled: true,
                    fillColor: cs.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _Opcao(
                  rotulo: 'Cor',
                  aoTocar: () async {
                    final nova = await escolherCor(
                      context,
                      atual: _cor,
                      destaque: cs.primary,
                    );
                    if (nova != null) setState(() => _cor = nova);
                  },
                  direita: Container(
                    width: 26,
                    height: 26,
                    decoration:
                        BoxDecoration(color: _cor, shape: BoxShape.circle),
                  ),
                ),
                _Opcao(
                  rotulo: 'Ícone',
                  aoTocar: () async {
                    final novo = await escolherIcone(
                      context,
                      atual: _icone,
                      destaque: cs.primary,
                    );
                    if (novo != null) setState(() => _icone = novo);
                  },
                  direita: Icon(
                    iconePeloNome(_icone),
                    size: 24,
                    color: cs.onSurface,
                  ),
                ),
                SwitchListTile.adaptive(
                  value: _noResumo,
                  onChanged: (v) => setState(() => _noResumo = v),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    TipoDeCategoria.despesa.rotuloDoResumo,
                    style: ResumoTokens.nome(cs).copyWith(fontSize: 15),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _salvando ? null : _salvar,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _salvando
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Salvar'),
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

class _Opcao extends StatelessWidget {
  final String rotulo;
  final Widget direita;
  final VoidCallback aoTocar;

  const _Opcao({
    required this.rotulo,
    required this.direita,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                rotulo,
                style: ResumoTokens.nome(cs).copyWith(fontSize: 15),
              ),
            ),
            direita,
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, size: 20, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
