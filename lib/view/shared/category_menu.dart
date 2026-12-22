// O menu que a seta do campo de categoria abre.
//
// É um popup ancorado no campo, e não um sheet subindo de baixo, porque a
// escolha é curta e a lista é a continuação visual da linha que o cliente
// acabou de tocar: ela abre ali, em cima dela.
//
// O círculo colorido vem antes do nome. Numa lista de quinze categorias, é
// pela cor e pelo desenho que se acha a certa — o nome confirma.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/category.dart';

const _fundoDoMenu = Color(0xFF20262B);
const _branco = Color(0xFFE8E8E8);

/// Abre o menu de categorias ancorado em `contextoDoCampo`.
///
/// Devolve a escolhida, ou nulo se o cliente fechou sem escolher.
Future<Categoria?> abrirMenuDeCategorias(
  BuildContext contextoDoCampo, {
  required List<Categoria> categorias,
  String? selecionadaId,
}) =>
    _abrir<Categoria>(
      contextoDoCampo,
      itens: [
        for (final c in categorias)
          _Opcao(
            valor: c,
            nome: c.nome,
            cor: c.cor,
            icone: c.icone,
            marcada: c.id != null && c.id == selecionadaId,
          ),
      ],
    );

/// O mesmo menu, com as subcategorias da categoria atual.
Future<Subcategoria?> abrirMenuDeSubcategorias(
  BuildContext contextoDoCampo, {
  required Categoria categoria,
  String? selecionadaNome,
}) =>
    _abrir<Subcategoria>(
      contextoDoCampo,
      itens: [
        for (final s in categoria.subcategorias)
          _Opcao(
            valor: s,
            nome: s.nome,
            cor: s.corCom(categoria),
            icone: s.icone,
            marcada: s.nome == selecionadaNome,
          ),
      ],
    );

class _Opcao<T> {
  final T valor;
  final String nome;
  final Color cor;
  final PhosphorIconData icone;
  final bool marcada;

  const _Opcao({
    required this.valor,
    required this.nome,
    required this.cor,
    required this.icone,
    required this.marcada,
  });
}

Future<T?> _abrir<T>(
  BuildContext contexto, {
  required List<_Opcao<T>> itens,
}) async {
  final caixa = contexto.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(contexto).context.findRenderObject() as RenderBox?;
  if (caixa == null || overlay == null) return null;

  final tela = MediaQuery.of(contexto).size;
  final canto = caixa.localToGlobal(Offset.zero, ancestor: overlay);

  return showMenu<T>(
    context: contexto,
    color: _fundoDoMenu,
    // O popup não encosta nas bordas: 10% de cada lado o separa da tela e
    // deixa claro que é uma camada por cima, não outra tela.
    constraints: BoxConstraints(
      minWidth: tela.width * 0.8,
      maxWidth: tela.width * 0.8,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    position: RelativeRect.fromLTRB(
      tela.width * 0.1,
      canto.dy,
      tela.width * 0.1,
      0,
    ),
    items: [
      for (final o in itens)
        PopupMenuItem<T>(
          value: o.valor,
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: o.cor, shape: BoxShape.circle),
                child: Center(
                  child: PhosphorIcon(o.icone,
                      size: 20, color: const Color(0xFF1A1A1A)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  o.nome,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _branco,
                    fontSize: 16,
                    fontWeight: o.marcada ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (o.marcada) const Icon(Icons.check, size: 18, color: _branco),
            ],
          ),
        ),
    ],
  );
}
