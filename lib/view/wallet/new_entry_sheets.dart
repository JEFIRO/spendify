// Os bottom sheets da tela de lançamento.
//
// Todos partem do mesmo molde: canto de 28, fundo #161616, uma alça, um
// título e o conteúdo. Ficam aqui para a tela não virar um arquivo de três
// mil linhas, e porque cada um deles é fechado em si.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/entry_form.dart';

const Color fundoDoSheet = Color(0xFF161616);
const Color linhaDivisoria = Color(0x14FFFFFF);
const Color cinzaIcone = Color(0xFFB0B0B0);
const Color cinzaTexto = Color(0xFF9AA0A6);

final NumberFormat _real =
    NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

/// Abre um sheet já no molde da tela. `construir` recebe o espaço útil.
Future<T?> abrirSheet<T>(
  BuildContext context, {
  required String titulo,
  required Widget Function(BuildContext) construir,
  bool rolavel = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: fundoDoSheet,
    isScrollControlled: rolavel,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _MoldeDoSheet(titulo: titulo, child: construir(ctx)),
  );
}

class _MoldeDoSheet extends StatelessWidget {
  final String titulo;
  final Widget child;
  const _MoldeDoSheet({required this.titulo, required this.child});

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Text(
              titulo,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(child: child),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── repetição

Future<void> escolherRepeticao(
    BuildContext context, EntryFormController f) async {
  final escolha = await abrirSheet<Repeticao>(
    context,
    titulo: 'Repetição',
    rolavel: false,
    construir: (ctx) => ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        for (final r in Repeticao.values)
          _ItemDeLista(
            titulo: r.rotulo,
            selecionado: r == f.repeticao.value,
            destaque: f.tipo.destaque,
            aoTocar: () => Navigator.of(ctx).pop(r),
          ),
      ],
    ),
  );
  if (escolha != null) {
    f.repeticao.value = escolha;
    if (escolha.repete && f.vezes.value < 2) f.vezes.value = 2;
  }
}

// ─────────────────────────────────────────────────────────── calculadora

/// Calculadora simples: devolve o resultado em reais, ou null se cancelada.
Future<double?> abrirCalculadora(
  BuildContext context, {
  required double inicial,
  required Color destaque,
}) {
  return abrirSheet<double>(
    context,
    titulo: 'Calculadora',
    rolavel: false,
    construir: (ctx) => _Calculadora(inicial: inicial, destaque: destaque),
  );
}

class _Calculadora extends StatefulWidget {
  final double inicial;
  final Color destaque;
  const _Calculadora({required this.inicial, required this.destaque});

  @override
  State<_Calculadora> createState() => _CalculadoraState();
}

class _CalculadoraState extends State<_Calculadora> {
  late String _visor = widget.inicial > 0
      ? widget.inicial.toStringAsFixed(2).replaceAll('.', ',')
      : '0';
  double? _acumulado;
  String? _operacao;
  bool _recomecar = false;

  double get _atual => double.tryParse(_visor.replaceAll(',', '.')) ?? 0;

  void _tecla(String t) {
    setState(() {
      if (t == 'C') {
        _visor = '0';
        _acumulado = null;
        _operacao = null;
        return;
      }
      if (t == '<') {
        _visor =
            _visor.length > 1 ? _visor.substring(0, _visor.length - 1) : '0';
        return;
      }
      if (t == ',') {
        if (!_visor.contains(',')) _visor += ',';
        return;
      }
      if ('+-×÷'.contains(t)) {
        _aplicar();
        _operacao = t;
        _recomecar = true;
        return;
      }
      if (t == '=') {
        _aplicar();
        _operacao = null;
        _recomecar = true;
        return;
      }
      if (_recomecar || _visor == '0') {
        _visor = t;
        _recomecar = false;
      } else {
        _visor += t;
      }
    });
  }

  void _aplicar() {
    final agora = _atual;
    if (_acumulado == null || _operacao == null) {
      _acumulado = agora;
    } else {
      switch (_operacao) {
        case '+':
          _acumulado = _acumulado! + agora;
        case '-':
          _acumulado = _acumulado! - agora;
        case '×':
          _acumulado = _acumulado! * agora;
        case '÷':
          _acumulado = agora == 0 ? _acumulado : _acumulado! / agora;
      }
    }
    _visor = _acumulado!
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'\.00$'), '')
        .replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    const teclas = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      [',', '0', '<', '+'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _visor,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        for (final linha in teclas)
          Row(
            children: [
              for (final t in linha)
                Expanded(
                  child: _TeclaDaCalculadora(
                    rotulo: t,
                    destaque: '+-×÷'.contains(t) ? widget.destaque : null,
                    aoTocar: () => _tecla(t),
                  ),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => _tecla('C'),
                  child: const Text('Limpar',
                      style: TextStyle(color: cinzaTexto, fontSize: 15)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () {
                    _aplicar();
                    Navigator.of(context).pop(_acumulado ?? _atual);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.destaque,
                    foregroundColor: const Color(0xFF0A0A0A),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text('Usar valor',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TeclaDaCalculadora extends StatelessWidget {
  final String rotulo;
  final Color? destaque;
  final VoidCallback aoTocar;
  const _TeclaDaCalculadora({
    required this.rotulo,
    required this.aoTocar,
    this.destaque,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _nomeDaTecla(rotulo),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          aoTocar();
        },
        child: SizedBox(
          height: 60,
          child: Center(
            child: rotulo == '<'
                ? const Icon(PhosphorIconsLight.backspace,
                    color: Colors.white, size: 22)
                : Text(
                    rotulo,
                    style: TextStyle(
                      color: destaque ?? Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  static String _nomeDaTecla(String t) {
    switch (t) {
      case '<':
        return 'Apagar';
      case '÷':
        return 'Dividir';
      case '×':
        return 'Multiplicar';
      case '+':
        return 'Somar';
      case '-':
        return 'Subtrair';
      case ',':
        return 'Vírgula';
      default:
        return t;
    }
  }
}

// ─────────────────────────────────────────────────────────── categoria

Future<void> escolherCategoria(
  BuildContext context,
  EntryFormController f,
) async {
  final escolha = await abrirSheet<CategoriaDeLancamento>(
    context,
    titulo: 'Categoria',
    construir: (ctx) => _ListaPesquisavel<CategoriaDeLancamento>(
      itens: f.categoriasDisponiveis,
      nomeDe: (c) => c.nome,
      hint: 'Buscar categoria',
      construirItem: (ctx, c) => _ItemDeLista(
        titulo: c.nome,
        selecionado: c.nome == f.categoria.value?.nome,
        destaque: f.tipo.destaque,
        inicio: _Disco(cor: c.cor, icone: c.icone),
        aoTocar: () => Navigator.of(ctx).pop(c),
      ),
    ),
  );
  if (escolha != null) f.escolherCategoria(escolha);
}

Future<void> escolherSubcategoria(
  BuildContext context,
  EntryFormController f,
) async {
  final cat = f.categoria.value;
  if (cat == null) return;
  final escolha = await abrirSheet<String>(
    context,
    titulo: 'Subcategoria',
    construir: (ctx) => _ListaPesquisavel<String>(
      itens: cat.subcategorias,
      nomeDe: (s) => s,
      hint: 'Buscar subcategoria',
      construirItem: (ctx, s) => _ItemDeLista(
        titulo: s,
        selecionado: s == f.subcategoria.value,
        destaque: f.tipo.destaque,
        inicio: const _Disco(
          cor: Color(0xFFB39DDB),
          icone: PhosphorIconsLight.shapes,
        ),
        aoTocar: () => Navigator.of(ctx).pop(s),
      ),
    ),
  );
  if (escolha != null) f.subcategoria.value = escolha;
}

/// Cria uma categoria (ou subcategoria) nova. Devolve o nome criado.
///
/// As categorias ainda não são tabela: a criada vale para esta sessão da
/// tela. Está dito no sheet, para ninguém achar que ficou guardada.
Future<String?> criarCategoria(
  BuildContext context, {
  required String titulo,
  required Color destaque,
}) {
  final nome = TextEditingController();
  return abrirSheet<String>(
    context,
    titulo: titulo,
    construir: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nome,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: Colors.white, fontSize: 17),
            decoration: const InputDecoration(
              hintText: 'Nome',
              hintStyle: TextStyle(color: cinzaTexto),
              filled: false,
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: linhaDivisoria),
              ),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: linhaDivisoria),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white24),
              ),
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          const SizedBox(height: 16),
          const Text(
            'Vale para este lançamento. As categorias do app ainda são uma '
            'lista fixa; quando virarem cadastro, esta fica guardada.',
            style: TextStyle(color: cinzaTexto, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              final v = nome.text.trim();
              Navigator.of(ctx).pop(v.isEmpty ? null : v);
            },
            style: FilledButton.styleFrom(
              backgroundColor: destaque,
              foregroundColor: const Color(0xFF0A0A0A),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: const Text('Criar',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────── conta

Future<void> escolherConta(
  BuildContext context,
  EntryFormController f,
  List<AccountModel> contas,
) async {
  if (contas.isEmpty) return;
  final escolha = await abrirSheet<String>(
    context,
    titulo: 'Conta',
    construir: (ctx) => _ListaPesquisavel<AccountModel>(
      itens: contas,
      nomeDe: (c) => c.name,
      hint: 'Buscar conta',
      construirItem: (ctx, c) => _ItemDeLista(
        titulo: c.name,
        subtitulo: c.balance == null ? null : _real.format(c.balance),
        selecionado: c.id == f.contaId.value,
        destaque: f.tipo.destaque,
        inicio: _SeloDaConta(nome: c.name),
        aoTocar: () => Navigator.of(ctx).pop(c.id),
      ),
    ),
  );
  if (escolha != null) {
    f.contaId.value = escolha;
    f.errosVisiveis.remove('conta');
  }
}

/// As duas primeiras letras da conta num disco colorido. O app não guarda
/// logo de banco; a inicial identifica tão bem quanto e não inventa marca.
class _SeloDaConta extends StatelessWidget {
  final String nome;
  const _SeloDaConta({required this.nome});

  static const _cores = [
    Color(0xFF8552FF),
    Color(0xFF4DB6AC),
    Color(0xFFFFB74D),
    Color(0xFF64B5F6),
    Color(0xFFF06292),
    Color(0xFF81C995),
  ];

  @override
  Widget build(BuildContext context) {
    final letras = nome.trim().isEmpty
        ? '?'
        : nome.trim().substring(0, nome.trim().length >= 2 ? 2 : 1);
    final cor = _cores[nome.hashCode.abs() % _cores.length];
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      child: Text(
        letras.toLowerCase(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── tags

/// Seleção múltipla com busca e criação. Devolve a lista escolhida.
Future<List<String>?> escolherTags(
  BuildContext context, {
  required List<String> escolhidas,
  required List<String> conhecidas,
  required Color destaque,
}) {
  return abrirSheet<List<String>>(
    context,
    titulo: 'Tags',
    construir: (ctx) => _SeletorDeTags(
      escolhidas: escolhidas,
      conhecidas: conhecidas,
      destaque: destaque,
    ),
  );
}

class _SeletorDeTags extends StatefulWidget {
  final List<String> escolhidas;
  final List<String> conhecidas;
  final Color destaque;
  const _SeletorDeTags({
    required this.escolhidas,
    required this.conhecidas,
    required this.destaque,
  });

  @override
  State<_SeletorDeTags> createState() => _SeletorDeTagsState();
}

class _SeletorDeTagsState extends State<_SeletorDeTags> {
  late final Set<String> _marcadas = {...widget.escolhidas};
  late final List<String> _todas =
      {...widget.conhecidas, ...widget.escolhidas}.toList()..sort();
  final _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtro = _busca.text.trim().toLowerCase();
    final visiveis = filtro.isEmpty
        ? _todas
        : _todas.where((t) => t.toLowerCase().contains(filtro)).toList();
    final podeCriar =
        filtro.isNotEmpty && !_todas.any((t) => t.toLowerCase() == filtro);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CampoDeBusca(
          controller: _busca,
          hint: 'Buscar ou criar tag',
          aoMudar: () => setState(() {}),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              if (podeCriar)
                _ItemDeLista(
                  titulo: 'Criar "${_busca.text.trim()}"',
                  destaque: widget.destaque,
                  inicio: Icon(PhosphorIconsLight.plus,
                      color: widget.destaque, size: 22),
                  aoTocar: () {
                    final nova = _busca.text.trim();
                    setState(() {
                      _todas.add(nova);
                      _todas.sort();
                      _marcadas.add(nova);
                      _busca.clear();
                    });
                  },
                ),
              for (final t in visiveis)
                _ItemDeLista(
                  titulo: t,
                  selecionado: _marcadas.contains(t),
                  destaque: widget.destaque,
                  inicio: const Icon(PhosphorIconsLight.tag,
                      color: cinzaIcone, size: 22),
                  aoTocar: () => setState(() {
                    if (!_marcadas.remove(t)) _marcadas.add(t);
                  }),
                ),
              // Sem tags e sem busca, o sheet ficaria um vazio sem explicação.
              if (visiveis.isEmpty && !podeCriar)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 20),
                  child: Text(
                    'Nenhuma tag ainda. Escreva acima para criar a primeira.',
                    style: TextStyle(color: cinzaTexto, fontSize: 14),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(_marcadas.toList()),
            style: FilledButton.styleFrom(
              backgroundColor: widget.destaque,
              foregroundColor: const Color(0xFF0A0A0A),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              // Vazio, o botão apenas fecha: 'Sem tags' soava como uma
              // escolha a tomar, e não como o fim da conversa.
              _marcadas.isEmpty
                  ? 'Pronto'
                  : 'Usar ${_marcadas.length} tag${_marcadas.length > 1 ? 's' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────── peças comuns

class _ListaPesquisavel<T> extends StatefulWidget {
  final List<T> itens;
  final String Function(T) nomeDe;
  final String hint;
  final Widget Function(BuildContext, T) construirItem;

  const _ListaPesquisavel({
    required this.itens,
    required this.nomeDe,
    required this.hint,
    required this.construirItem,
  });

  @override
  State<_ListaPesquisavel<T>> createState() => _ListaPesquisavelState<T>();
}

class _ListaPesquisavelState<T> extends State<_ListaPesquisavel<T>> {
  final _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtro = _busca.text.trim().toLowerCase();
    final visiveis = filtro.isEmpty
        ? widget.itens
        : widget.itens
            .where((i) => widget.nomeDe(i).toLowerCase().contains(filtro))
            .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CampoDeBusca(
          controller: _busca,
          hint: widget.hint,
          aoMudar: () => setState(() {}),
        ),
        Flexible(
          child: visiveis.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text('Nada encontrado',
                      style: TextStyle(color: cinzaTexto, fontSize: 15)),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: visiveis.length,
                  itemBuilder: (ctx, i) =>
                      widget.construirItem(ctx, visiveis[i]),
                ),
        ),
      ],
    );
  }
}

class _CampoDeBusca extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback aoMudar;
  const _CampoDeBusca({
    required this.controller,
    required this.hint,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: TextField(
        controller: controller,
        onChanged: (_) => aoMudar(),
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: cinzaTexto, fontSize: 15),
          prefixIcon: const Icon(PhosphorIconsLight.magnifyingGlass,
              color: cinzaIcone, size: 20),
          filled: false,
          isDense: true,
          border: const UnderlineInputBorder(
            borderSide: BorderSide(color: linhaDivisoria),
          ),
          enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: linhaDivisoria),
          ),
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.white24),
          ),
        ),
      ),
    );
  }
}

class _ItemDeLista extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final bool selecionado;
  final Color destaque;
  final Widget? inicio;
  final VoidCallback aoTocar;

  const _ItemDeLista({
    required this.titulo,
    required this.destaque,
    required this.aoTocar,
    this.subtitulo,
    this.selecionado = false,
    this.inicio,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: aoTocar,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: Row(
          children: [
            if (inicio != null) ...[inicio!, const SizedBox(width: 16)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  if (subtitulo != null)
                    Text(
                      subtitulo!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: cinzaTexto, fontSize: 13),
                    ),
                ],
              ),
            ),
            if (selecionado)
              Icon(PhosphorIconsBold.check, color: destaque, size: 20),
          ],
        ),
      ),
    );
  }
}

class _Disco extends StatelessWidget {
  final Color cor;
  final PhosphorIconData icone;
  const _Disco({required this.cor, required this.icone});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      child: Icon(icone, size: 19, color: const Color(0xFF0A0A0A)),
    );
  }
}

/// Exportado: a tela usa o mesmo disco nas linhas de categoria.
class DiscoDeCategoria extends StatelessWidget {
  final Color cor;
  final PhosphorIconData icone;
  final double tamanho;
  const DiscoDeCategoria({
    super.key,
    required this.cor,
    required this.icone,
    this.tamanho = 32,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tamanho,
      height: tamanho,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      child: Icon(icone, size: tamanho * 0.54, color: const Color(0xFF0A0A0A)),
    );
  }
}

/// Exportado: o selo da conta também aparece na linha da tela.
class SeloDeConta extends StatelessWidget {
  final String nome;
  const SeloDeConta({super.key, required this.nome});

  @override
  Widget build(BuildContext context) => _SeloDaConta(nome: nome);
}
