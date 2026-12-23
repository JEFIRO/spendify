// O estado dos quatro cards do Resumo: quais estão visíveis, quais estão
// recolhidos, e as categorias do cliente (de onde a rosca tira cor e ícone).
//
// O MÊS NÃO MORA AQUI. Ele mora no SelectedMonthController, o mesmo do
// cabeçalho, e é de lá que os quatro cards leem — por construção nenhum deles
// tem como mostrar dados de outro mês.
//
// As preferências ficam em SharedPreferences, não no banco: ocultar um card é
// escolha de aparelho, e esperar a rede para desenhar a tela inicial seria
// pagar caro por uma decisão que não vale dinheiro.

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/model/finance/category.dart';

/// Os cards que o cliente pode ocultar. O nome do valor vira a chave gravada:
/// renomear um deles ressuscita o card oculto, e é por isso que o `name` está
/// amarrado aqui num comentário em vez de num rótulo de tela.
enum CardDoResumo { contas, cartoes, economia, ultimasDespesas, porCategoria }

class ResumoCardsController extends GetxController with LeDoBanco {
  ResumoCardsController({CategoriesRepository? repo})
      : _repo = repo ?? CategoriesRepository();

  final CategoriesRepository _repo;

  /// Registro único: a home e os cards pegam a mesma instância.
  static ResumoCardsController get instancia =>
      Get.isRegistered<ResumoCardsController>()
          ? Get.find<ResumoCardsController>()
          : Get.put(ResumoCardsController(), permanent: true);

  static const _prefixoVisivel = 'resumo_card_visivel_';
  static const _chaveRecolhido = 'resumo_card_recolhido_porCategoria';
  static const _chaveIncluirPrevistas = 'resumo_economia_incluir_previstas';

  /// Visível por padrão: um card novo aparece para quem já usa o app.
  final RxMap<CardDoResumo, bool> visiveis = <CardDoResumo, bool>{
    for (final c in CardDoResumo.values) c: true,
  }.obs;

  /// "Despesas por categoria" nasce aberto.
  final RxBool porCategoriaAberto = true.obs;

  /// Opção do menu de "Economia mensal": somar também as pendentes.
  final RxBool incluirPrevistas = false.obs;

  // ── Categorias ────────────────────────────────────────────────────────────

  final RxList<Categoria> categoriasDeDespesa = <Categoria>[].obs;

  @override
  final RxBool carregando = false.obs;

  @override
  void onInit() {
    super.onInit();
    _lerPreferencias();
    carregar();
  }

  // ── Preferências ──────────────────────────────────────────────────────────

  Future<void> _lerPreferencias() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final c in CardDoResumo.values) {
        final gravado = prefs.getBool('$_prefixoVisivel${c.name}');
        if (gravado != null) visiveis[c] = gravado;
      }
      porCategoriaAberto.value = prefs.getBool(_chaveRecolhido) != true;
      incluirPrevistas.value = prefs.getBool(_chaveIncluirPrevistas) ?? false;
    } catch (e) {
      // Sem preferências o Resumo ainda funciona: todos os cards visíveis.
      debugPrint('ResumoCardsController: não deu para ler as preferências — $e');
    }
  }

  bool visivel(CardDoResumo card) => visiveis[card] ?? true;

  Future<void> ocultar(CardDoResumo card) => _definirVisivel(card, false);

  Future<void> mostrarTodos() async {
    for (final c in CardDoResumo.values) {
      await _definirVisivel(c, true);
    }
  }

  /// Verdadeiro quando há pelo menos um card oculto — é o que decide se a
  /// Visão geral oferece "Mostrar cards ocultos".
  bool get temCardOculto =>
      CardDoResumo.values.any((c) => !(visiveis[c] ?? true));

  Future<void> _definirVisivel(CardDoResumo card, bool valor) async {
    if ((visiveis[card] ?? true) == valor) return;
    visiveis[card] = valor;
    await _gravarBool('$_prefixoVisivel${card.name}', valor);
  }

  Future<void> alternarPorCategoriaAberto() async {
    porCategoriaAberto.value = !porCategoriaAberto.value;
    await _gravarBool(_chaveRecolhido, !porCategoriaAberto.value);
  }

  Future<void> alternarIncluirPrevistas() async {
    incluirPrevistas.value = !incluirPrevistas.value;
    await _gravarBool(_chaveIncluirPrevistas, incluirPrevistas.value);
  }

  Future<void> _gravarBool(String chave, bool valor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(chave, valor);
    } catch (e) {
      // A tela já reagiu; só a gravação falhou. Reverter faria o card piscar
      // de volta sem o cliente entender por quê.
      debugPrint('ResumoCardsController: não deu para gravar $chave — $e');
    }
  }

  // ── Categorias ────────────────────────────────────────────────────────────

  /// As categorias de despesa do cliente — é delas que saem a cor, o ícone e o
  /// "Considerar em Despesas por Categoria" de cada fatia da rosca.
  ///
  /// Uma carga só: a lista não muda com o mês. Se falhar, a rosca não fica
  /// vazia: cai no modo sem lista (ver `computeDespesasPorCategoria`), e a
  /// leitura se repete sozinha.
  Future<void> carregarCategorias() => carregar();

  @override
  Future<Mostrar> ler() async {
    final lista = await _repo.doTipo(TipoDeCategoria.despesa);
    return () => categoriasDeDespesa.assignAll(lista);
  }

  /// As categorias são de quem saiu; quais cards aparecem é do aparelho.
  @override
  void limpar() {
    super.limpar();
    categoriasDeDespesa.clear();
  }

  /// A categoria pelo nome gravado no lançamento, ignorando caixa e espaço.
  Categoria? categoriaPeloNome(String nome) {
    final alvo = nome.trim().toLowerCase();
    return categoriasDeDespesa
        .firstWhereOrNull((c) => c.nome.trim().toLowerCase() == alvo);
  }

  /// Desmarca "Considerar em Despesas por Categoria" — o "Ocultar do Resumo"
  /// do menu de uma fatia. Tira a fatia da rosca na hora e grava por trás.
  Future<bool> ocultarCategoriaDoResumo(String nome) async {
    final c = categoriaPeloNome(nome);
    if (c == null || c.id == null) return false;
    final atualizada = c.copyWith(mostrarNoResumo: false);
    return mudar(
      categoriasDeDespesa,
      (atual) => [for (final x in atual) x.id == c.id ? atualizada : x],
      gravar: () => _repo.atualizar(atualizada),
      falhou: 'Não foi possível ocultar a categoria.',
    );
  }
}
