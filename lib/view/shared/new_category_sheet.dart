// Criar uma categoria, ou uma subcategoria dentro de uma.
//
// É um sheet só, em dois modos, porque as duas coisas pedem quase o mesmo:
// um nome, uma cor e um ícone. O que muda é que a subcategoria precisa dizer
// de quem ela é, e que a cor dela herda da mãe quando ninguém mexe — quem
// cria "Açougue" dentro de "Mercado" não quer escolher cor de novo.
//
// A cor de destaque vem por parâmetro: verde na receita, coral na despesa,
// azul na conta. O sheet é o mesmo nos três; só o botão muda de cor.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/view/shared/color_picker_dialog.dart';
import 'package:spendify/view/shared/icon_catalog.dart';
import 'package:spendify/view/shared/icon_picker_dialog.dart';

const _fundo = Color(0xFF161616);
const _cinzaIcone = Color(0xFFB0B0B0);
const _cinzaTexto = Color(0xFF9A9A9A);
const _linha = Color(0x14FFFFFF);

/// O que o sheet devolve quando o cliente salva.
class RascunhoDeCategoria {
  final String nome;
  final Color cor;
  final String iconeNome;
  final bool mostrarNoResumo;

  /// Só no modo subcategoria: a categoria em que ela entra.
  final Categoria? mae;

  const RascunhoDeCategoria({
    required this.nome,
    required this.cor,
    required this.iconeNome,
    this.mostrarNoResumo = true,
    this.mae,
  });
}

/// Abre "Nova categoria". `jaUsados` são os nomes que não podem repetir.
Future<RascunhoDeCategoria?> criarCategoria(
  BuildContext context, {
  required TipoDeCategoria tipo,
  required Color destaque,
  required Iterable<String> jaUsados,
}) =>
    _abrir(
      context,
      titulo: 'Nova categoria',
      destaque: destaque,
      tipo: tipo,
      jaUsados: jaUsados,
    );

/// A mesma "Nova categoria", para as categorias de Conta.
///
/// `tipo` nulo esconde o bloco "Cards na tela de Resumo": uma categoria de
/// conta não entra em "Despesas por Categoria", e quem decide se a conta
/// aparece no Resumo é o botão que o próprio formulário de conta já tem.
Future<RascunhoDeCategoria?> criarCategoriaDeConta(
  BuildContext context, {
  required Color destaque,
  required Iterable<String> jaUsados,
}) =>
    _abrir(
      context,
      titulo: 'Nova categoria',
      destaque: destaque,
      tipo: null,
      jaUsados: jaUsados,
    );

/// Abre "Nova subcategoria", já apontando para `mae`.
///
/// `candidatas` são as categorias entre as quais ele pode trocar antes de
/// salvar: quem abriu o "+" na categoria errada não precisa fechar tudo.
Future<RascunhoDeCategoria?> criarSubcategoria(
  BuildContext context, {
  required Categoria mae,
  required List<Categoria> candidatas,
  required Color destaque,
}) =>
    _abrir(
      context,
      titulo: 'Nova subcategoria',
      destaque: destaque,
      tipo: mae.tipo,
      mae: mae,
      candidatas: candidatas,
      jaUsados: mae.subcategorias.map((s) => s.nome),
    );

Future<RascunhoDeCategoria?> _abrir(
  BuildContext context, {
  required String titulo,
  required Color destaque,
  required TipoDeCategoria? tipo,
  required Iterable<String> jaUsados,
  Categoria? mae,
  List<Categoria> candidatas = const [],
}) {
  return showModalBottomSheet<RascunhoDeCategoria>(
    context: context,
    backgroundColor: _fundo,
    // Sobe com o teclado: o campo de nome recebe foco na abertura, e sem
    // isto o botão Salvar ficaria embaixo dele.
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _Sheet(
      titulo: titulo,
      destaque: destaque,
      tipo: tipo,
      mae: mae,
      candidatas: candidatas,
      jaUsados: jaUsados.toList(),
    ),
  );
}

class _Sheet extends StatefulWidget {
  final String titulo;
  final Color destaque;

  /// Nulo no modo conta: sem tipo, não há rótulo de Resumo para mostrar.
  final TipoDeCategoria? tipo;
  final Categoria? mae;
  final List<Categoria> candidatas;
  final List<String> jaUsados;

  const _Sheet({
    required this.titulo,
    required this.destaque,
    required this.tipo,
    required this.mae,
    required this.candidatas,
    required this.jaUsados,
  });

  bool get ehSubcategoria => mae != null;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  final _nome = TextEditingController();
  late Categoria? _mae = widget.mae;
  late Color _cor = widget.mae?.cor ?? corPadraoDeCategoria;
  String _icone = iconePadrao;
  bool _noResumo = true;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  List<String> get _usados => _mae == null
      ? widget.jaUsados
      : _mae!.subcategorias.map((s) => s.nome).toList();

  void _salvar() {
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      setState(() => _erro = 'Dê um nome a ela.');
      return;
    }
    if (nomeRepetido(nome, _usados)) {
      setState(() => _erro = 'Já existe uma com esse nome.');
      return;
    }
    Navigator.of(context).pop(RascunhoDeCategoria(
      nome: nome,
      cor: _cor,
      iconeNome: _icone,
      mostrarNoResumo: _noResumo,
      mae: _mae,
    ));
  }

  Future<void> _trocarCor() async {
    final nova =
        await escolherCor(context, atual: _cor, destaque: widget.destaque);
    if (nova != null && mounted) setState(() => _cor = nova);
  }

  Future<void> _trocarIcone() async {
    final novo =
        await escolherIcone(context, atual: _icone, destaque: widget.destaque);
    if (novo != null && mounted) setState(() => _icone = novo);
  }

  Future<void> _trocarMae() async {
    final escolha = await showModalBottomSheet<Categoria>(
      context: context,
      backgroundColor: _fundo,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in widget.candidatas)
              ListTile(
                leading: _Disco(cor: c.cor, icone: c.icone, tamanho: 36),
                title: Text(c.nome,
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
                onTap: () => Navigator.of(ctx).pop(c),
              ),
          ],
        ),
      ),
    );
    if (escolha != null && mounted) {
      setState(() {
        _mae = escolha;
        // A cor segue a nova mãe, menos se o cliente já tinha escolhido uma
        // à mão — aí a escolha dele manda.
        if (_cor.toARGB32() == widget.mae?.cor.toARGB32()) _cor = escolha.cor;
        _erro = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.titulo,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 20),
                if (widget.ehSubcategoria && _mae != null) ...[
                  _Linha(
                    icone: PhosphorIconsLight.folder,
                    child: InkWell(
                      onTap: widget.candidatas.isEmpty ? null : _trocarMae,
                      child: Row(
                        children: [
                          _Disco(cor: _mae!.cor, icone: _mae!.icone),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(_mae!.nome,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 16)),
                          ),
                          const Icon(Icons.arrow_drop_down, color: _cinzaIcone),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                _Linha(
                  icone: PhosphorIconsLight.textAlignLeft,
                  child: TextField(
                    controller: _nome,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_erro != null) setState(() => _erro = null);
                    },
                    onSubmitted: (_) => _salvar(),
                    style: const TextStyle(color: Colors.white, fontSize: 17),
                    decoration: InputDecoration(
                      hintText: widget.ehSubcategoria ? 'Subcategoria' : 'Nome',
                      hintStyle: const TextStyle(color: _cinzaTexto),
                      errorText: _erro,
                      filled: false,
                      isDense: true,
                      border: const UnderlineInputBorder(
                          borderSide: BorderSide(color: _linha)),
                      enabledBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: _linha)),
                      focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: widget.destaque)),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _Linha(
                  icone: PhosphorIconsLight.palette,
                  child: InkWell(
                    onTap: _trocarCor,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Cor da categoria',
                                style: TextStyle(
                                    color: Colors.white, fontSize: 16)),
                          ),
                          Semantics(
                            label: 'Cor escolhida',
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: _cor,
                                shape: BoxShape.circle,
                                border: Border.all(color: _linha),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _Linha(
                  icone: PhosphorIconsLight.image,
                  child: InkWell(
                    onTap: _trocarIcone,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Ícone',
                                style: TextStyle(
                                    color: Colors.white, fontSize: 16)),
                          ),
                          // Pintado com a cor escolhida: é assim que ele vai
                          // aparecer na lista, e ver isso agora evita salvar
                          // um desenho que some no fundo.
                          PhosphorIcon(iconePeloNome(_icone),
                              size: 26, color: _cor),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!widget.ehSubcategoria && widget.tipo != null) ...[
                  const SizedBox(height: 12),
                  _Linha(
                    icone: PhosphorIconsLight.squaresFour,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Cards na tela de Resumo:',
                              style:
                                  TextStyle(color: _cinzaTexto, fontSize: 13)),
                          InkWell(
                            onTap: () => setState(() => _noResumo = !_noResumo),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: _noResumo,
                                  onChanged: (v) =>
                                      setState(() => _noResumo = v ?? true),
                                  activeColor: widget.destaque,
                                  checkColor: const Color(0xFF0A0A0A),
                                  side: const BorderSide(color: _cinzaIcone),
                                ),
                                Expanded(
                                  child: Text(
                                    widget.tipo!.rotuloDoResumo,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('Cancelar',
                          style: TextStyle(color: widget.destaque)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _salvar,
                      style: FilledButton.styleFrom(
                        backgroundColor: widget.destaque,
                        foregroundColor: const Color(0xFF0A0A0A),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: const Text('Salvar',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma linha do sheet: o ícone cinza à esquerda, o conteúdo à direita.
class _Linha extends StatelessWidget {
  final PhosphorIconData icone;
  final Widget child;

  const _Linha({required this.icone, required this.child});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 40,
          child: PhosphorIcon(icone, size: 22, color: _cinzaIcone),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _Disco extends StatelessWidget {
  final Color cor;
  final PhosphorIconData icone;
  final double tamanho;

  const _Disco({required this.cor, required this.icone, this.tamanho = 32});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      child: Center(
        child: PhosphorIcon(icone,
            size: tamanho * 0.55, color: sobreODisco(cor)),
      ),
    );
  }
}
