// As categorias do cliente, indo e voltando do banco.
//
// A semeadura é o ponto delicado daqui. Um cliente que já usa o app abre a
// tela e não pode encontrar uma lista vazia: as categorias dele eram código,
// e código não tem linha no banco. Então, na primeira vez que a lista de um
// tipo vem vazia, ela é semeada com exatamente o que o app mostrava antes.
// Depois disso a semente nunca mais roda — quem apagar "Lazer" porque não
// usa não quer vê-la voltar no próximo arranque.

import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance/category_seed.dart';
import 'package:spendify/services/cache_de_leitura.dart';

class CategoriesRepository {
  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  /// As categorias de um tipo, já com as subcategorias dentro.
  ///
  /// Vem em duas consultas em vez de um join aninhado porque a lista é curta
  /// e assim cada linha chega plana, do jeito que `fromJson` espera.
  Future<List<Categoria>> doTipo(TipoDeCategoria tipo,
      {bool semearSeVazio = true}) async {
    final (linhas, subs) = await (
      supabaseC
          .from('categories')
          .select()
          .eq('user_id', _uid)
          .eq('type', tipo.noBanco)
          // Crescente, à mão: o cliente do Supabase ordena DECRESCENTE por
          // padrão, e sem isto "Outros" — que é a primeira da semente, com
          // ordem 0 — caía no fim da lista, que é justo onde ela não serve.
          .order('sort_order', ascending: true)
          .order('name', ascending: true),
      supabaseC
          .from('subcategories')
          .select()
          .eq('user_id', _uid)
          .order('name'),
    ).wait;

    if (linhas.isEmpty && semearSeVazio) {
      // O vazio pode ser o guardado de ontem, e semear em cima da lista de
      // verdade duplicaria tudo.
      return LeituraDeTela.direto(() async {
        final agora = await doTipo(tipo, semearSeVazio: false);
        if (agora.isNotEmpty) return agora;
        await semear(tipo);
        return doTipo(tipo, semearSeVazio: false);
      });
    }

    final categorias = linhas.map<Categoria>(Categoria.fromJson).toList();

    final porCategoria = <String, List<Subcategoria>>{};
    for (final linha in subs) {
      final s = Subcategoria.fromJson(linha);
      porCategoria.putIfAbsent(s.categoriaId, () => []).add(s);
    }

    return [
      for (final c in categorias)
        c.copyWith(subcategorias: porCategoria[c.id] ?? const []),
    ];
  }

  /// Escreve a lista inicial de um tipo. Só é chamada quando não há nenhuma.
  Future<void> semear(TipoDeCategoria tipo) =>
      audited('criar_categorias_iniciais', () async {
    final iniciais = categoriasIniciais(tipo);

    final criadas = await supabaseC.from('categories').insert([
      for (final c in iniciais) {...c.toJson(), 'user_id': _uid},
    ]).select();

    // O id só existe depois do insert, e é ele que amarra a subcategoria à
    // mãe. Por isso as subcategorias vão numa segunda rodada.
    final idPorNome = {
      for (final linha in criadas)
        (linha['name'] as String): (linha['id'] as String),
    };

    final filhas = <Map<String, dynamic>>[
      for (final c in iniciais)
        for (final s in c.subcategorias)
          if (idPorNome[c.nome] != null)
            {
              'user_id': _uid,
              'category_id': idPorNome[c.nome],
              'name': s.nome,
            },
    ];
    if (filhas.isNotEmpty) {
      await supabaseC.from('subcategories').insert(filhas);
    }
  });

  /// Cria uma categoria e devolve a linha criada, já com id.
  Future<Categoria> criar(Categoria c) => audited('criar_categoria', () async {
    final linha = await supabaseC
        .from('categories')
        .insert({...c.toJson(), 'user_id': _uid})
        .select()
        .single();

    final nova = Categoria.fromJson(linha);

    // Uma categoria sem subcategoria nenhuma deixaria o campo vazio na tela
    // de lançamento. "Outros" é o que o cliente escolheria de qualquer forma.
    final padrao = await criarSubcategoria(
      Subcategoria(categoriaId: nova.id!, nome: 'Outros'),
    );
    return nova.copyWith(subcategorias: [padrao]);
  });

  Future<Subcategoria> criarSubcategoria(Subcategoria s) =>
      audited('criar_subcategoria', () async {
    final linha = await supabaseC
        .from('subcategories')
        .insert({...s.toJson(), 'user_id': _uid})
        .select()
        .single();
    return Subcategoria.fromJson(linha);
  });

  Future<void> atualizar(Categoria c) => audited('editar_categoria', () async {
    if (c.id == null) return;
    await supabaseC
        .from('categories')
        .update(c.toJson())
        .eq('id', c.id!)
        .eq('user_id', _uid);
  });

  /// Apaga a categoria e, junto, as subcategorias dela (cascata no banco).
  ///
  /// Os lançamentos ficam: eles guardam o nome da categoria, não um id, e
  /// apagar o histórico de alguém porque a lista mudou seria perda de dado
  /// de verdade por causa de uma arrumação de tela.
  Future<void> apagar(String id) => audited('excluir_categoria', () async {
    await supabaseC
        .from('categories')
        .delete()
        .eq('id', id)
        .eq('user_id', _uid);
  });

  Future<void> apagarSubcategoria(String id) =>
      audited('excluir_subcategoria', () async {
    await supabaseC
        .from('subcategories')
        .delete()
        .eq('id', id)
        .eq('user_id', _uid);
  });
}
