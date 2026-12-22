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
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/model/transaction_model.dart';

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

/// Categoria com a cara dela: nome, ícone e cor.
class CategoriaDeLancamento {
  final String nome;
  final PhosphorIconData icone;
  final Color cor;
  final List<String> subcategorias;

  const CategoriaDeLancamento(
    this.nome,
    this.icone,
    this.cor, {
    this.subcategorias = const ['Outros'],
  });
}

/// As categorias de receita não existiam no app — ele só tinha as de despesa.
/// Estas ficam aqui até virarem tabela; a de despesa continua vindo de
/// `categoryList`, para as duas telas não divergirem.
const List<CategoriaDeLancamento> categoriasDeReceita = [
  CategoriaDeLancamento('Salário', PhosphorIconsLight.wallet, Color(0xFF81C995),
      subcategorias: ['Mensal', '13º', 'Férias', 'Adiantamento', 'Outros']),
  CategoriaDeLancamento(
      'Pagamentos', PhosphorIconsLight.handCoins, Color(0xFF4DB6AC),
      subcategorias: ['Cliente', 'Freelance', 'Comissão', 'Outros']),
  CategoriaDeLancamento(
      'Investimentos', PhosphorIconsLight.trendUp, Color(0xFF64B5F6),
      subcategorias: ['Rendimento', 'Dividendos', 'Resgate', 'Outros']),
  CategoriaDeLancamento('Aluguéis', PhosphorIconsLight.house, Color(0xFFBA9BE8),
      subcategorias: ['Imóvel', 'Equipamento', 'Outros']),
  CategoriaDeLancamento(
      'Reembolsos', PhosphorIconsLight.arrowUDownLeft, Color(0xFFFFB74D),
      subcategorias: ['Despesa adiantada', 'Estorno', 'Outros']),
  CategoriaDeLancamento('Presentes', PhosphorIconsLight.gift, Color(0xFFF06292),
      subcategorias: ['Outros']),
  CategoriaDeLancamento('Vendas', PhosphorIconsLight.tag, Color(0xFF9FA8DA),
      subcategorias: ['Produto', 'Usado', 'Outros']),
  CategoriaDeLancamento(
      'Outros', PhosphorIconsLight.dotsThree, Color(0xFF90A4AE)),
];

/// Estado do formulário. GetX, como o resto do app.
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

  final categoria = Rxn<CategoriaDeLancamento>();
  final subcategoria = 'Outros'.obs;
  final contaId = Rxn<String>();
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

  int get ocorrencias => repeticao.value.repete ? vezes.value : 1;

  /// A data que manda: é ela que decide em que mês o lançamento aparece.
  DateTime get dataDoMes =>
      efetivada.value ? efetivacao.value : vencimento.value;

  bool get podeSalvar => centavos.value > 0;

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
          categoria.value != categoriasDisponiveis.first ||
          subcategoria.value != 'Outros' ||
          vencimento.value != _hoje();

  List<CategoriaDeLancamento> get categoriasDisponiveis =>
      tipo.ehReceita ? categoriasDeReceita : _categoriasDeDespesa;

  static final List<CategoriaDeLancamento> _categoriasDeDespesa = [
    for (final c in _despesaBase)
      CategoriaDeLancamento(c.$1, c.$2, AppColor.categoryColor(c.$1),
          subcategorias: c.$3),
  ];

  /// Espelha `categoryList` de utils.dart, com as subcategorias que a tela
  /// precisa. Quando as categorias virarem tabela, as duas somem juntas.
  static const List<(String, PhosphorIconData, List<String>)> _despesaBase = [
    (
      'Alimentação',
      PhosphorIconsLight.forkKnife,
      ['Restaurante', 'Delivery', 'Lanche', 'Outros']
    ),
    (
      'Mercado',
      PhosphorIconsLight.shoppingCart,
      ['Supermercado', 'Feira', 'Açougue', 'Outros']
    ),
    (
      'Transporte',
      PhosphorIconsLight.bus,
      ['Aplicativo', 'Ônibus', 'Combustível', 'Outros']
    ),
    (
      'Carro',
      PhosphorIconsLight.car,
      ['Combustível', 'Manutenção', 'Seguro', 'IPVA', 'Outros']
    ),
    (
      'Compras',
      PhosphorIconsLight.bag,
      ['Roupas', 'Casa', 'Eletrônicos', 'Outros']
    ),
    (
      'Contas',
      PhosphorIconsLight.lightning,
      ['Luz', 'Água', 'Internet', 'Telefone', 'Aluguel', 'Outros']
    ),
    (
      'Saúde',
      PhosphorIconsLight.pill,
      ['Farmácia', 'Consulta', 'Plano', 'Exames', 'Outros']
    ),
    (
      'Lazer',
      PhosphorIconsLight.filmSlate,
      ['Cinema', 'Bar', 'Streaming', 'Outros']
    ),
    (
      'Viagem',
      PhosphorIconsLight.airplane,
      ['Passagem', 'Hospedagem', 'Passeio', 'Outros']
    ),
    ('Investimentos', PhosphorIconsLight.trendUp, ['Aporte', 'Outros']),
    (
      'Educação',
      PhosphorIconsLight.graduationCap,
      ['Curso', 'Material', 'Mensalidade', 'Outros']
    ),
    (
      'Assinaturas',
      PhosphorIconsLight.receipt,
      ['Streaming', 'Software', 'Outros']
    ),
    ('Presentes', PhosphorIconsLight.gift, ['Outros']),
    ('Outros', PhosphorIconsLight.tag, ['Outros']),
  ];

  @override
  void onInit() {
    super.onInit();
    categoria.value = categoriasDisponiveis.first;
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
    tags.assignAll(t.tags);

    final vence = t.dueDate ?? t.date;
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
  CategoriaDeLancamento _acharCategoria(String nome) {
    for (final c in categoriasDisponiveis) {
      if (c.nome.toLowerCase() == nome.toLowerCase()) return c;
    }
    final ultima = categoriasDisponiveis.last;
    return CategoriaDeLancamento(nome, ultima.icone, ultima.cor);
  }

  String _retrato = '';

  String get _comoEstaAgora => [
        descricao.text.trim(),
        observacoes.text.trim(),
        centavos.value,
        categoria.value?.nome,
        subcategoria.value,
        contaId.value,
        (tags.toList()..sort()).join(','),
        vencimento.value,
        efetivada.value,
        efetivacao.value,
      ].join('|');

  /// Trocar de categoria zera a subcategoria: a lista dela é outra.
  void escolherCategoria(CategoriaDeLancamento c) {
    categoria.value = c;
    subcategoria.value = c.subcategorias.first;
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
    categoria.value = categoriasDisponiveis.first;
    subcategoria.value = 'Outros';
    tags.clear();
    errosVisiveis.clear();
  }

  /// O que falta para salvar. Vazio = pode gravar.
  List<String> get faltando {
    final f = <String>[];
    if (centavos.value <= 0) f.add('valor');
    if (contaId.value == null) f.add('conta');
    if (categoria.value == null) f.add('categoria');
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
    descricao.dispose();
    observacoes.dispose();
    super.onClose();
  }
}
