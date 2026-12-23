// O formulário de um lançamento novo — receita ou despesa.
//
// Uma tela só serve aos dois sentidos. O que muda entre eles é o título, a
// cor de destaque e a lista de categorias; as regras são as mesmas.
//
// A regra que manda aqui vem do razão (PRODUCT.md, nº 1): o mês em que o
// lançamento aparece é o da data de EFETIVAÇÃO quando ele está efetivado, e o
// da data de VENCIMENTO quando ainda não está. É essa data que vai para a
// coluna `date`, a mesma que o cabeçalho do mês, o gráfico e a Visão geral
// leem — por isso nada mais no app precisa mudar.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/split.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

enum TransactionType { income, expense }

extension TransactionTypeX on TransactionType {
  bool get ehReceita => this == TransactionType.income;

  /// O que vai para a coluna `type` do banco.
  String get valorNoBanco => ehReceita ? 'income' : 'expense';

  String get titulo => ehReceita ? 'Nova Receita' : 'Nova Despesa';
  String get tituloDaEdicao => ehReceita ? 'Editar Receita' : 'Editar Despesa';
  String get substantivo => ehReceita ? 'Receita' : 'Despesa';

  /// 'a receita' / 'a despesa', para caber no meio de uma frase.
  String get artigoSubstantivo => ehReceita ? 'a receita' : 'a despesa';

  /// O plural que dá nome à tela de lista.
  String get plural => ehReceita ? 'Receitas' : 'Despesas';

  /// Verde da receita, coral da despesa.
  Color get destaque =>
      ehReceita ? const Color(0xFF81C995) : const Color(0xFFE57373);

  String get duplicarUltima =>
      ehReceita ? 'Duplicar última receita' : 'Duplicar última despesa';
}

/// De quanto em quanto tempo o lançamento se repete.
enum Repeticao {
  naoRecorrente,
  fixa,
  diaria,
  semanal,
  quinzenal,
  mensal,
  anual,
  parcelada
}

extension RepeticaoX on Repeticao {
  String get rotulo {
    switch (this) {
      case Repeticao.naoRecorrente:
        return 'Não recorrente';
      case Repeticao.fixa:
        return 'Fixa (todo mês)';
      case Repeticao.diaria:
        return 'Diária';
      case Repeticao.semanal:
        return 'Semanal';
      case Repeticao.quinzenal:
        return 'Quinzenal';
      case Repeticao.mensal:
        return 'Mensal';
      case Repeticao.anual:
        return 'Anual';
      case Repeticao.parcelada:
        return 'Parcelada';
    }
  }

  bool get repete => this != Repeticao.naoRecorrente;

  /// Sem fim marcado: vira conta fixa, e cada mês nasce quando chega a hora.
  bool get ehFixa => this == Repeticao.fixa;

  /// Tem número de vezes a escolher. A fixa não tem: vale até ser pausada.
  bool get temContagem => repete && !ehFixa;

  /// Em parcelada o valor digitado é o TOTAL, dividido entre as parcelas. Nas
  /// outras, é o valor de cada ocorrência.
  bool get ehParcelada => this == Repeticao.parcelada;

  String get rotuloDaContagem => ehParcelada ? 'Parcelas' : 'Repetições';

  /// Quanto andar da data de uma ocorrência até a seguinte.
  DateTime proxima(DateTime base, int indice) {
    switch (this) {
      case Repeticao.naoRecorrente:
        return base;
      case Repeticao.diaria:
        return base.add(Duration(days: indice));
      case Repeticao.semanal:
        return base.add(Duration(days: 7 * indice));
      case Repeticao.quinzenal:
        return base.add(Duration(days: 14 * indice));
      case Repeticao.fixa:
      case Repeticao.mensal:
      case Repeticao.parcelada:
        return _somaMeses(base, indice);
      case Repeticao.anual:
        return DateTime(base.year + indice, base.month, base.day);
    }
  }
}

/// Soma meses sem estourar o fim do mês: 31/01 + 1 mês vira 28/02, não 03/03.
DateTime _somaMeses(DateTime base, int meses) {
  final ano = base.year + ((base.month - 1 + meses) ~/ 12);
  final mes = (base.month - 1 + meses) % 12 + 1;
  final ultimoDia = DateTime(ano, mes + 1, 0).day;
  return DateTime(ano, mes, base.day < ultimoDia ? base.day : ultimoDia);
}

// As categorias fixas que moravam aqui viraram tabela: lib/model/finance/
// category.dart guarda o modelo, category_seed.dart a lista com que cada
// cliente começa, e CategoriesRepository busca as dele. Enquanto eram
// constantes, o "+" criava uma categoria que sumia ao fechar a tela.

class EntryFormController extends GetxController {
  EntryFormController(this.tipo);

  final TransactionType tipo;

  final descricao = TextEditingController();
  final observacoes = TextEditingController();

  /// O valor vive em centavos: digitar entra pela direita, como numa
  /// calculadora, e não há float somando errado no caminho.
  final centavos = 0.obs;

  final repeticao = Repeticao.naoRecorrente.obs;
  final vezes = 2.obs;

  final vencimento = Rx<DateTime>(_hoje());
  final efetivada = true.obs;
  final efetivacao = Rx<DateTime>(_hoje());
  final lancamento = Rx<DateTime>(DateTime.now());

  final categoria = Rxn<Categoria>();
  final subcategoria = 'Outros'.obs;

  /// As categorias do cliente, deste tipo, vindas do banco.
  ///
  /// Começa vazia e enche sozinha: a tela abre na hora e as categorias
  /// chegam logo depois, em vez de o cliente esperar o servidor para ver o
  /// campo de descrição.
  final categorias = <Categoria>[].obs;
  final carregandoCategorias = true.obs;

  /// Divisão do lançamento em várias categorias. Desligada, vale a dupla
  /// categoria/subcategoria de sempre.
  final multicategoria = false.obs;
  final partes = <ParteDaDivisao>[].obs;

  /// De onde sai: uma conta OU um cartão, nunca os dois. Quem troca um pelo
  /// outro é [escolherContaId] e [escolherCartaoId].
  final contaId = Rxn<String>();
  final cartaoId = Rxn<String>();
  bool get noCartao => cartaoId.value != null;

  final tags = <String>[].obs;

  final salvando = false.obs;

  /// A linha que esta tela está editando, quando não é um lançamento novo.
  ///
  /// A mesma tela serve aos dois casos de propósito: o que o cliente vê ao
  /// criar é exatamente o que ele vê ao corrigir, e não há um segundo
  /// formulário para manter em dia.
  TransactionModel? editando;

  bool get ehEdicao => editando != null;

  /// Campos que o usuário já tentou salvar errados, para pintar a borda só
  /// depois do primeiro Salvar — não enquanto ele ainda está preenchendo.
  final errosVisiveis = <String>{}.obs;

  static DateTime _hoje() {
    final agora = DateTime.now();
    return DateTime(agora.year, agora.month, agora.day);
  }

  double get valor => centavos.value / 100;

  /// Em parcelada, o valor digitado é o total.
  double get valorDaOcorrencia => repeticao.value.ehParcelada && vezes.value > 1
      ? valor / vezes.value
      : valor;

  int get ocorrencias => repeticao.value.temContagem ? vezes.value : 1;

  /// O dia da conta fixa. Vai até 28 porque nem todo mês tem 29, 30 ou 31.
  int get diaDaFixa => dataDoMes.day.clamp(1, 28);

  /// A data que manda: é ela que decide em que mês o lançamento aparece.
  ///
  /// No cartão só existe uma, a da compra: o dinheiro sai quando a fatura é
  /// paga, e isso é outro lançamento.
  DateTime get dataDoMes =>
      efetivada.value && !noCartao ? efetivacao.value : vencimento.value;

  void escolherContaId(String id) {
    if (noCartao) definirEfetivacao(vencimento.value);
    cartaoId.value = null;
    contaId.value = id;
    errosVisiveis.remove('conta');
  }

  void escolherCartaoId(String id) {
    if (!noCartao) vencimento.value = dataDoMes;
    // Comprou, está comprado. Numa edição a pendência continua como veio: é o
    // que o SMS, a planilha ou a conta fixa ainda esperam confirmar.
    if (!ehEdicao) efetivada.value = true;
    contaId.value = null;
    cartaoId.value = id;
    errosVisiveis.remove('conta');
  }

  bool get podeSalvar => centavos.value > 0 && problemaNaDivisao == null;

  /// Por que a divisão por categorias ainda não fecha — nulo quando fecha,
  /// e nulo também quando a divisão está desligada.
  ///
  /// Enquanto houver sobra ou excesso, salvar fica bloqueado: um lançamento
  /// que custa 300 e só explica 250 esconde cinquenta reais do relatório
  /// por categoria.
  String? get problemaNaDivisao =>
      multicategoria.value ? oQueFaltaNaDivisao(centavos.value, partes) : null;

  /// Liga e desliga a divisão.
  ///
  /// Ao ligar, a primeira parte já nasce com a categoria que estava na tela
  /// e com o valor inteiro: o estado de partida é o lançamento de sempre,
  /// e dividir é tirar dali. Ao desligar, a categoria volta a ser a da
  /// primeira parte — a que o cliente tinha antes de ligar.
  void alternarDivisao(bool ligada) {
    multicategoria.value = ligada;
    if (ligada) {
      if (partes.isEmpty && categoria.value != null) {
        partes.add(ParteDaDivisao(
          categoria: categoria.value!,
          subcategoria: subcategoria.value,
          centavos: centavos.value,
        ));
      }
      return;
    }
    final volta = aoDesligarDivisao(partes);
    if (volta != null) {
      categoria.value = volta.categoria;
      subcategoria.value = volta.subcategoria;
    }
  }

  /// Mexeu em alguma coisa? Decide se o X pede confirmação.
  bool get temAlteracoes => ehEdicao
      ? _comoEstaAgora != _retrato
      : centavos.value > 0 ||
          descricao.text.trim().isNotEmpty ||
          observacoes.text.trim().isNotEmpty ||
          tags.isNotEmpty ||
          repeticao.value.repete ||
          // A categoria já nasce escolhida; só conta como alteração quando o
          // usuário troca. Sem isso, fechar a tela recém-aberta, sem ter tocado
          // em nada, pedia confirmação para descartar.
          categoria.value?.id != _primeira?.id ||
          subcategoria.value != 'Outros' ||
          vencimento.value != _hoje();

  /// A primeira da lista — "Outros", pela ordem da semente. É com ela que o
  /// formulário nasce, e é contra ela que "tem alterações?" compara.
  Categoria? get _primeira => categorias.isEmpty ? null : categorias.first;

  /// Com que categoria o formulário nasce, quando quem abriu a tela já sabe
  /// algo sobre ela, como o ditado. Sem achado, vale a primeira.
  Categoria? Function(List<Categoria>)? categoriaInicial;

  final _categorias = CategoriesRepository();

  /// Busca as categorias do cliente. Na primeira vez de cada tipo, o
  /// repositório semeia a lista que o app já mostrava.
  Future<void> carregarCategorias() async {
    carregandoCategorias.value = true;
    await _leitura.rodar();
    carregandoCategorias.value = false;
  }

  late final _leitura = LeituraDeTela(() async {
    try {
      final lista = await _categorias.doTipo(
          tipo.ehReceita ? TipoDeCategoria.receita : TipoDeCategoria.despesa);
      if (!LeituraDeTela.superada) receberCategorias(lista);
    } catch (_) {
      // Sem rede a tela continua utilizável: o cliente digita e salva, e a
      // categoria é a que já estava. Travar o formulário seria pior.
      LeituraDeTela.falhou();
    }
  });

  /// A lista chegou: guarda e decide qual fica escolhida.
  void receberCategorias(List<Categoria> lista) {
    categorias.assignAll(lista);
    // Numa edição a categoria já veio da linha, e trocá-la aqui apagaria
    // a escolha do cliente por causa do tempo de resposta do servidor.
    if (categoria.value == null) {
      categoria.value = categoriaInicial?.call(lista) ?? _primeira;
      subcategoria.value = _primeiraSub(categoria.value);
    } else if (categoria.value!.id == null) {
      // Veio de `carregarDe` só com o nome: agora que a lista chegou, dá
      // para reencontrá-la de verdade, com id, cor, ícone e filhas.
      categoria.value = _acharCategoria(categoria.value!.nome);
    }
  }

  /// Guarda uma categoria recém-criada e a deixa escolhida.
  Future<void> adicionarCategoria(Categoria nova) async {
    final criada = await _categorias.criar(nova);
    categorias.add(criada);
    escolherCategoria(criada);
  }

  /// Guarda uma subcategoria nova dentro da mãe e a deixa escolhida.
  Future<void> adicionarSubcategoria(Subcategoria nova) async {
    final criada = await _categorias.criarSubcategoria(nova);
    final i = categorias.indexWhere((c) => c.id == criada.categoriaId);
    if (i < 0) return;
    final mae = categorias[i];
    categorias[i] = mae.copyWith(
      subcategorias: [...mae.subcategorias, criada],
    );
    if (categoria.value?.id == mae.id) categoria.value = categorias[i];
    subcategoria.value = criada.nome;
  }

  /// Com que subcategoria a categoria entra na tela.
  ///
  /// "Outros" na frente de propósito: é o que o cliente escolheria se não
  /// quisesse detalhar. Abrir "Mercado" já marcando "Açougue" — a primeira
  /// em ordem alfabética — seria o app afirmando algo que ele não disse.
  String _primeiraSub(Categoria? c) {
    if (c == null || c.subcategorias.isEmpty) return 'Outros';
    for (final s in c.subcategorias) {
      if (s.nome.toLowerCase().trim() == 'outros') return s.nome;
    }
    return c.subcategorias.first.nome;
  }

  @override
  void onInit() {
    super.onInit();
    carregarCategorias();
    // Efetivada começa ligada, então a data de efetivação acompanha o
    // vencimento enquanto o usuário não mexer nela à mão.
    ever<DateTime>(vencimento, (d) {
      if (!_efetivacaoTocada) efetivacao.value = d;
    });
  }

  bool _efetivacaoTocada = false;

  void definirEfetivacao(DateTime d) {
    _efetivacaoTocada = true;
    efetivacao.value = d;
  }

  /// Preenche o formulário com uma linha que já existe.
  ///
  /// O retrato tirado no fim é o que diz, depois, se o cliente mexeu em
  /// alguma coisa: numa edição o formulário já nasce cheio, então "tem
  /// alteração" não pode ser "tem conteúdo".
  void carregarDe(TransactionModel t) {
    editando = t;

    descricao.text = t.description;
    observacoes.text = t.notes ?? '';
    centavos.value = (t.amount * 100).round().abs();

    categoria.value = _acharCategoria(t.category);
    subcategoria.value = t.subcategory ?? 'Outros';
    contaId.value = t.accountId;
    cartaoId.value = t.cardId;
    tags.assignAll(t.tags);

    final vence = noCartao ? t.date : t.dueDate ?? t.date;
    vencimento.value = DateTime(vence.year, vence.month, vence.day);

    efetivada.value = t.confirmationStatus == 'confirmed';
    final quitou = t.settledDate ?? t.date;
    _efetivacaoTocada = true;
    efetivacao.value = DateTime(quitou.year, quitou.month, quitou.day);

    // Mexer na série é outro assunto, com outras perguntas. Aqui se edita
    // esta ocorrência.
    repeticao.value = Repeticao.naoRecorrente;

    _retrato = _comoEstaAgora;
  }

  /// Uma categoria que saiu de uma lista antiga, ou de um import, pode não
  /// estar entre as de hoje. Em vez de trocá-la por outra sem avisar — o
  /// cliente perderia a categoria só por abrir a tela —, ela entra com o
  /// nome que tem.
  Categoria _acharCategoria(String nome) {
    for (final c in categorias) {
      if (semAcento(c.nome) == semAcento(nome)) return c;
    }
    return Categoria(
      nome: nome,
      corValor: AppColor.categoryColor(nome).toARGB32(),
      tipo: tipo.ehReceita ? TipoDeCategoria.receita : TipoDeCategoria.despesa,
    );
  }

  String _retrato = '';

  String get _comoEstaAgora => [
        descricao.text.trim(),
        observacoes.text.trim(),
        centavos.value,
        categoria.value?.nome,
        subcategoria.value,
        contaId.value,
        cartaoId.value,
        (tags.toList()..sort()).join(','),
        vencimento.value,
        efetivada.value,
        efetivacao.value,
      ].join('|');

  /// Trocar de categoria zera a subcategoria: a lista dela é outra.
  void escolherCategoria(Categoria c) {
    categoria.value = c;
    subcategoria.value = _primeiraSub(c);
    errosVisiveis.remove('categoria');
  }

  void digitar(String tecla) {
    if (tecla == '<') {
      centavos.value = centavos.value ~/ 10;
    } else {
      final d = int.tryParse(tecla);
      if (d == null) return;
      // 99.999.999,99 é teto de sobra e evita estourar o int na digitação.
      if (centavos.value >= 999999999) return;
      centavos.value = centavos.value * 10 + d;
    }
    if (centavos.value > 0) errosVisiveis.remove('valor');
  }

  void definirValor(double v) {
    centavos.value = (v * 100).round().abs();
    if (centavos.value > 0) errosVisiveis.remove('valor');
  }

  void limpar() {
    descricao.clear();
    observacoes.clear();
    centavos.value = 0;
    repeticao.value = Repeticao.naoRecorrente;
    vezes.value = 2;
    vencimento.value = _hoje();
    efetivada.value = true;
    _efetivacaoTocada = false;
    efetivacao.value = _hoje();
    lancamento.value = DateTime.now();
    categoria.value = _primeira;
    subcategoria.value = _primeiraSub(_primeira);
    multicategoria.value = false;
    partes.clear();
    tags.clear();
    errosVisiveis.clear();
  }

  /// O que falta para salvar. Vazio = pode gravar.
  List<String> get faltando {
    final f = <String>[];
    if (centavos.value <= 0) f.add('valor');
    if (contaId.value == null && !noCartao) f.add('conta');
    if (categoria.value == null) f.add('categoria');
    if (problemaNaDivisao != null) f.add('divisao');
    return f;
  }

  /// Hashtags escritas nas observações viram tags, sem o usuário repetir o
  /// trabalho de escolher na lista.
  List<String> get tagsComHashtags {
    final doTexto = RegExp(r'#([\p{L}\p{N}_-]+)', unicode: true)
        .allMatches(observacoes.text)
        .map((m) => m.group(1)!)
        .toList();
    return {...tags, ...doTexto}.toList();
  }

  @override
  void onClose() {
    _leitura.encerrar();
    descricao.dispose();
    observacoes.dispose();
    super.onClose();
  }
}
