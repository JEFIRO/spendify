// Categoria e subcategoria: o que o cliente usa para dizer no que gastou.
//
// Antes eram constantes em Dart, iguais para todo mundo. Viraram linhas do
// cliente porque a lista de alguém que tem cavalo não é a de quem tem moto,
// e o botão "+" que criava uma categoria para sumir ao fechar a tela era uma
// promessa que o app não cumpria.

import 'dart:ui';

import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

/// Receita ou despesa. Uma categoria serve a um dos dois, nunca aos dois:
/// "Salário" não é destino de gasto, e "Mercado" não é origem de dinheiro.
enum TipoDeCategoria { receita, despesa }

extension TipoDeCategoriaX on TipoDeCategoria {
  /// Como o banco guarda.
  String get noBanco => this == TipoDeCategoria.receita ? 'income' : 'expense';

  /// O rótulo da opção de Resumo muda com o tipo: ninguém fala em
  /// "Despesas por Categoria" olhando para um salário.
  String get rotuloDoResumo => this == TipoDeCategoria.receita
      ? 'Considerar em Receitas por Categoria'
      : 'Considerar em Despesas por Categoria';

  static TipoDeCategoria doBanco(String s) =>
      s == 'income' ? TipoDeCategoria.receita : TipoDeCategoria.despesa;
}

class Categoria {
  final String? id;
  final String nome;

  /// ARGB, como o Flutter guarda cor.
  final int corValor;

  /// Nome do ícone no catálogo — nunca o codepoint. Ver icon_catalog.dart.
  final String iconeNome;
  final TipoDeCategoria tipo;

  /// Entra no card por categoria do Resumo. Desmarcada, a categoria continua
  /// valendo nos lançamentos e nos totais: ela só sai daquele gráfico.
  final bool mostrarNoResumo;
  final int ordem;

  /// As subcategorias dela, quando já foram carregadas.
  final List<Subcategoria> subcategorias;

  const Categoria({
    this.id,
    required this.nome,
    required this.corValor,
    this.iconeNome = iconePadrao,
    required this.tipo,
    this.mostrarNoResumo = true,
    this.ordem = 100,
    this.subcategorias = const [],
  });

  Color get cor => Color(corValor);
  PhosphorIconData get icone => iconePeloNome(iconeNome);

  /// "Outros" é o destino de quem não escolheu, e por isso nunca falta.
  bool get ehOutros => nome.toLowerCase().trim() == 'outros';

  Categoria copyWith({
    String? id,
    String? nome,
    int? corValor,
    String? iconeNome,
    bool? mostrarNoResumo,
    int? ordem,
    List<Subcategoria>? subcategorias,
  }) =>
      Categoria(
        id: id ?? this.id,
        nome: nome ?? this.nome,
        corValor: corValor ?? this.corValor,
        iconeNome: iconeNome ?? this.iconeNome,
        tipo: tipo,
        mostrarNoResumo: mostrarNoResumo ?? this.mostrarNoResumo,
        ordem: ordem ?? this.ordem,
        subcategorias: subcategorias ?? this.subcategorias,
      );

  factory Categoria.fromJson(Map<String, dynamic> j) => Categoria(
        id: j['id'] as String?,
        nome: j['name'] as String? ?? 'Outros',
        corValor: (j['color_value'] as num?)?.toInt() ?? 0xFF90A4AE,
        iconeNome: j['icon_name'] as String? ?? iconePadrao,
        tipo: TipoDeCategoriaX.doBanco(j['type'] as String? ?? 'expense'),
        mostrarNoResumo: j['show_in_summary'] as bool? ?? true,
        ordem: (j['sort_order'] as num?)?.toInt() ?? 100,
      );

  /// Sem id e sem user_id: quem escreve é o repositório, que sabe de quem é.
  Map<String, dynamic> toJson() => {
        'name': nome.trim(),
        'color_value': corValor,
        'icon_name': iconeNome,
        'type': tipo.noBanco,
        'show_in_summary': mostrarNoResumo,
        'sort_order': ordem,
      };
}

class Subcategoria {
  final String? id;
  final String categoriaId;
  final String nome;

  /// Nulo herda da categoria — é o caso comum, e evita pedir ao cliente a
  /// mesma escolha duas vezes.
  final int? corValor;
  final String? iconeNome;

  const Subcategoria({
    this.id,
    required this.categoriaId,
    required this.nome,
    this.corValor,
    this.iconeNome,
  });

  Color corCom(Categoria mae) => corValor == null ? mae.cor : Color(corValor!);

  PhosphorIconData get icone => iconePeloNome(iconeNome);

  factory Subcategoria.fromJson(Map<String, dynamic> j) => Subcategoria(
        id: j['id'] as String?,
        categoriaId: j['category_id'] as String? ?? '',
        nome: j['name'] as String? ?? 'Outros',
        corValor: (j['color_value'] as num?)?.toInt(),
        iconeNome: j['icon_name'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'category_id': categoriaId,
        'name': nome.trim(),
        'color_value': corValor,
        'icon_name': iconeNome,
      };
}

/// Um nome já usado por outra categoria do mesmo tipo.
///
/// A comparação ignora caixa e acento porque quem digita "alimentacao"
/// querendo "Alimentação" está criando a mesma coisa duas vezes, e duas
/// linhas iguais na lista não têm como ser distinguidas depois.
bool nomeRepetido(
  String nome,
  Iterable<String> existentes, {
  String? exceto,
}) {
  final alvo = semAcento(nome.trim());
  if (alvo.isEmpty) return false;
  return existentes.any((e) =>
      semAcento(e.trim()) == alvo &&
      (exceto == null || semAcento(exceto.trim()) != alvo));
}
