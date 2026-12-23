// Uma lista que anima só o que mudou.
//
// Recebe os itens de cada vez, compara as chaves com as de antes e abre espaço
// para quem entrou ou recolhe quem saiu. Troca grande — outro mês, outro
// filtro — entra direto: vinte linhas se mexendo juntas não explicam nada.

import 'package:flutter/material.dart';

class ListaAnimada<T> extends StatefulWidget {
  final List<T> itens;

  /// Identifica o item entre uma montagem e outra. Não pode ser a posição.
  final Object Function(T) chave;
  final Widget Function(BuildContext, T) construir;
  final EdgeInsets padding;

  const ListaAnimada({
    super.key,
    required this.itens,
    required this.chave,
    required this.construir,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<ListaAnimada<T>> createState() => _ListaAnimadaState<T>();
}

class _ListaAnimadaState<T> extends State<ListaAnimada<T>> {
  static const _entrada = Duration(milliseconds: 250);
  static const _saida = Duration(milliseconds: 200);
  static const _maximoAnimado = 6;

  var _lista = GlobalKey<SliverAnimatedListState>();
  late var _itens = [...widget.itens];

  @override
  void didUpdateWidget(ListaAnimada<T> antes) {
    super.didUpdateWidget(antes);
    _acertar(widget.itens);
  }

  void _acertar(List<T> novos) {
    final antigas = [for (final i in _itens) widget.chave(i)];
    final chaves = [for (final i in novos) widget.chave(i)];
    final ficam = chaves.toSet().intersection(antigas.toSet());
    final mexidos = antigas.length + chaves.length - 2 * ficam.length;
    final naOrdem = [...antigas.where(ficam.contains)];
    final novaOrdem = [...chaves.where(ficam.contains)];
    final lista = _lista.currentState;

    var trocouDeLugar = false;
    for (var i = 0; i < naOrdem.length; i++) {
      trocouDeLugar |= naOrdem[i] != novaOrdem[i];
    }
    if (lista == null || trocouDeLugar || mexidos > _maximoAnimado) {
      if (mexidos > 0 || trocouDeLugar) _lista = GlobalKey();
      _itens = [...novos];
      return;
    }

    for (var i = antigas.length - 1; i >= 0; i--) {
      if (ficam.contains(antigas[i])) continue;
      final saiu = _itens.removeAt(i);
      lista.removeItem(i, (ctx, a) => _movendo(ctx, saiu, a),
          duration: _duracao(_saida));
    }
    for (var i = 0; i < chaves.length; i++) {
      if (!ficam.contains(chaves[i])) {
        lista.insertItem(i, duration: _duracao(_entrada));
      }
    }
    _itens = [...novos];
  }

  /// "Remover animações" do sistema vale aqui também.
  Duration _duracao(Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

  Widget _movendo(BuildContext context, T item, Animation<double> a) =>
      SizeTransition(
        sizeFactor: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
        child: FadeTransition(
          opacity: a,
          child: widget.construir(context, item),
        ),
      );

  @override
  Widget build(BuildContext context) => CustomScrollView(
        // Curta ou não, dá para puxar e atualizar.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: widget.padding,
            sliver: SliverAnimatedList(
              key: _lista,
              initialItemCount: _itens.length,
              itemBuilder: (ctx, i, a) => KeyedSubtree(
                key: ValueKey(widget.chave(_itens[i])),
                child: a.isCompleted
                    ? widget.construir(ctx, _itens[i])
                    : _movendo(ctx, _itens[i], a),
              ),
            ),
          ),
        ],
      );
}
