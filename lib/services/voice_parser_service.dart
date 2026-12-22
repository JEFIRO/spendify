/// Interpreta uma frase ditada em português e extrai valor, categoria e
/// descrição.
///
/// Exemplos que funcionam:
///   "cinquenta reais no iFood"
///   "gastei 120 de gasolina no posto"
///   "paguei 1.250,00 do aluguel"
///   "recebi 4 mil de salário"
///   "35 pila no uber"
class VoiceParseResult {
  final double? amount;
  final String? category;
  final String? description;
  final String type; // 'expense' ou 'income'

  /// Confiança do casamento da categoria (0.0–1.0). Null quando não achou.
  final double? categoryConfidence;

  const VoiceParseResult({
    this.amount,
    this.category,
    this.description,
    this.type = 'expense',
    this.categoryConfidence,
  });
}

class VoiceParserService {
  static const _incomeKeywords = [
    'recebi', 'receber', 'recebido', 'ganhei', 'ganho', 'entrou',
    'salario', 'salário', 'caiu o salario', 'caiu o salário',
    'pagamento recebido', 'me pagou', 'me pagaram', 'cliente pagou',
    'freela', 'freelance', 'bico', 'comissao', 'comissão',
    'estorno', 'estornado', 'reembolso', 'cashback', 'devolveram',
    'bonus', 'bônus', 'premio', 'prêmio', 'decimo terceiro',
    'décimo terceiro', 'ferias', 'férias', 'aposentadoria', 'pensao',
    'pensão', 'aluguel recebido', 'dividendo', 'rendimento', 'lucro',
    'vendi', 'venda',
  ];

  static const Map<String, List<String>> _categoryKeywords = {
    'Alimentação': [
      'comida', 'comi', 'comer', 'almoço', 'almoco', 'almocei',
      'janta', 'jantar', 'jantei', 'café da manhã', 'cafe da manha',
      'lanche', 'lanchei', 'refeição', 'refeicao', 'marmita',
      'restaurante', 'lanchonete', 'padaria', 'pizzaria', 'hamburgueria',
      'churrascaria', 'cafeteria', 'sorveteria', 'bar', 'boteco',
      'ifood', 'rappi', 'aiqfome', 'zé delivery', 'ze delivery',
      'delivery', 'pizza', 'hamburguer', 'hambúrguer', 'lanche',
      'açaí', 'acai', 'salgado', 'coxinha', 'pastel', 'sorvete',
      'café', 'cafe', 'cerveja', 'chopp', 'refrigerante', 'suco',
      'mcdonalds', 'burger king', 'subway', 'bobs', 'habibs',
      'outback', 'starbucks', 'spoleto', 'giraffas',
    ],
    'Mercado': [
      'mercado', 'supermercado', 'feira', 'sacolão', 'sacolao',
      'hortifruti', 'quitanda', 'açougue', 'acougue', 'mercearia',
      'compras do mês', 'compras do mes', 'rancho',
      'carrefour', 'atacadão', 'atacadao', 'assaí', 'assai',
      'pão de açúcar', 'pao de acucar', 'extra', 'bompreço', 'bompreco',
      'tenda', 'dia a dia', 'arroz', 'feijão', 'feijao', 'leite',
      'ovos', 'pão', 'carne', 'frango', 'verdura', 'legume', 'fruta',
      'detergente', 'sabão em pó', 'sabao em po', 'papel higiênico',
      'papel higienico', 'limpeza',
    ],
    'Transporte': [
      'transporte', 'uber', '99', 'noventa e nove', 'cabify', 'indriver',
      'taxi', 'táxi', 'corrida', 'ônibus', 'onibus', 'busão', 'busao',
      'metrô', 'metro', 'trem', 'barca', 'vlt', 'brt',
      'passagem', 'bilhete único', 'bilhete unico', 'riocard',
      'vale transporte', 'van', 'lotação', 'lotacao', 'mototaxi',
      'moto táxi', 'buser', 'clickbus', 'rodoviária', 'rodoviaria',
      'estacionamento', 'zona azul',
    ],
    'Carro': [
      'carro', 'veículo', 'veiculo', 'moto', 'automóvel', 'automovel',
      'gasolina', 'álcool', 'alcool', 'etanol', 'diesel', 'combustível',
      'combustivel', 'abasteci', 'abastecer', 'posto', 'ipiranga',
      'shell', 'petrobras', 'br mania', 'gnv',
      'pedágio', 'pedagio', 'sem parar', 'conectcar', 'veloe',
      'oficina', 'mecânico', 'mecanico', 'revisão', 'revisao',
      'troca de óleo', 'troca de oleo', 'pneu', 'bateria',
      'lavagem', 'lava jato', 'ipva', 'licenciamento', 'multa',
      'seguro do carro', 'detran',
    ],
    'Contas': [
      'conta', 'contas', 'boleto', 'fatura', 'taxa', 'tarifa',
      'luz', 'energia', 'conta de luz', 'enel', 'cemig', 'copel',
      'coelba', 'cpfl', 'equatorial', 'light',
      'água', 'agua', 'conta de água', 'conta de agua', 'sabesp',
      'cedae', 'embasa', 'gás', 'gas', 'botijão', 'botijao', 'comgás',
      'internet', 'wifi', 'fibra', 'telefone', 'celular', 'recarga',
      'plano de celular', 'vivo', 'claro', 'tim', 'oi', 'net',
      'aluguel', 'condomínio', 'condominio', 'iptu', 'prestação',
      'prestacao', 'parcela', 'financiamento', 'empréstimo',
      'emprestimo', 'seguro',
    ],
    'Saúde': [
      'saúde', 'saude', 'médico', 'medico', 'consulta', 'dentista',
      'hospital', 'clínica', 'clinica', 'posto de saúde',
      'exame', 'laboratório', 'laboratorio', 'raio x', 'ultrassom',
      'remédio', 'remedio', 'medicamento', 'farmácia', 'farmacia',
      'drogaria', 'drogasil', 'droga raia', 'pacheco', 'pague menos',
      'plano de saúde', 'plano de saude', 'unimed', 'hapvida', 'amil',
      'psicólogo', 'psicologo', 'terapia', 'fisioterapia',
      'academia', 'smart fit', 'personal', 'suplemento', 'whey',
      'óculos', 'oculos', 'oftalmologista', 'vacina',
    ],
    'Compras': [
      'comprei', 'compra', 'compras', 'loja', 'shopping',
      'roupa', 'roupas', 'camisa', 'calça', 'calca', 'tênis', 'tenis',
      'sapato', 'sandália', 'sandalia', 'bolsa', 'mochila',
      'mercado livre', 'shopee', 'shein', 'aliexpress', 'amazon',
      'magalu', 'magazine luiza', 'americanas', 'casas bahia',
      'renner', 'riachuelo', 'c&a', 'marisa', 'centauro', 'zara',
      'celular novo', 'notebook', 'eletrônico', 'eletronico',
      'presente', 'perfume', 'maquiagem', 'cosmético', 'cosmetico',
      'móvel', 'movel', 'leroy merlin', 'eletrodoméstico',
      'eletrodomestico',
    ],
    'Lazer': [
      'lazer', 'cinema', 'filme', 'show', 'festa', 'balada',
      'teatro', 'museu', 'parque', 'ingresso', 'cinemark', 'kinoplex',
      'sympla', 'jogo', 'game', 'steam', 'playstation', 'xbox',
      'passeio', 'rolê', 'role', 'churrasco', 'praia', 'clube',
    ],
    'Viagem': [
      'viagem', 'viajei', 'passagem aérea', 'passagem aerea',
      'voo', 'avião', 'aviao', 'latam', 'gol', 'azul',
      'hotel', 'pousada', 'hostel', 'airbnb', 'booking', 'decolar',
      'cvc', '123milhas', 'hospedagem', 'bagagem', 'excursão',
      'excursao', 'turismo',
    ],
    'Educação': [
      'educação', 'educacao', 'escola', 'colégio', 'colegio',
      'faculdade', 'universidade', 'mensalidade', 'matrícula',
      'matricula', 'curso', 'aula', 'professor', 'apostila',
      'livro', 'material escolar', 'caderno', 'udemy', 'alura',
      'inglês', 'ingles', 'pós graduação', 'pos graduacao',
    ],
    'Assinaturas': [
      'assinatura', 'mensalidade do app', 'netflix', 'spotify',
      'disney', 'globoplay', 'hbo', 'max', 'prime video',
      'youtube premium', 'deezer', 'paramount', 'apple', 'icloud',
      'google one', 'chatgpt', 'canva',
    ],
    'Investimentos': [
      'investimento', 'investi', 'apliquei', 'aplicação', 'aplicacao',
      'tesouro direto', 'cdb', 'lci', 'lca', 'ação', 'acoes', 'ações',
      'fundo', 'fii', 'bolsa', 'bitcoin', 'cripto', 'poupança',
      'poupanca', 'previdência', 'previdencia',
    ],
    'Presentes': [
      'presente', 'presentei', 'aniversário', 'aniversario',
      'natal', 'dia das mães', 'dia das maes', 'dia dos pais',
      'lembrancinha', 'doação', 'doacao', 'doei', 'dízimo', 'dizimo',
      'oferta', 'vaquinha',
    ],
  };

  // Palavras-número em português
  static const _unidades = {
    'zero': 0, 'um': 1, 'uma': 1, 'dois': 2, 'duas': 2, 'tres': 3,
    'três': 3, 'quatro': 4, 'cinco': 5, 'seis': 6, 'sete': 7,
    'oito': 8, 'nove': 9, 'dez': 10, 'onze': 11, 'doze': 12,
    'treze': 13, 'quatorze': 14, 'catorze': 14, 'quinze': 15,
    'dezesseis': 16, 'dezessete': 17, 'dezoito': 18, 'dezenove': 19,
  };

  static const _dezenas = {
    'vinte': 20, 'trinta': 30, 'quarenta': 40, 'cinquenta': 50,
    'cinquënta': 50, 'sessenta': 60, 'setenta': 70, 'oitenta': 80,
    'noventa': 90,
  };

  static const _centenas = {
    'cem': 100, 'cento': 100, 'duzentos': 200, 'trezentos': 300,
    'quatrocentos': 400, 'quinhentos': 500, 'seiscentos': 600,
    'setecentos': 700, 'oitocentos': 800, 'novecentos': 900,
  };

  static const _multiplicadores = {
    'mil': 1000, 'milhao': 1000000, 'milhão': 1000000,
    'milhoes': 1000000, 'milhões': 1000000,
  };

  /// "duzentos e cinquenta" → "250"
  static String _palavrasParaDigitos(String input) {
    final tokens = input.toLowerCase().split(RegExp(r'[\s,\-]+'));
    double atual = 0;
    double total = 0;
    var achou = false;

    for (final t in tokens) {
      if (_unidades.containsKey(t)) {
        atual += _unidades[t]!;
        achou = true;
      } else if (_dezenas.containsKey(t)) {
        atual += _dezenas[t]!;
        achou = true;
      } else if (_centenas.containsKey(t)) {
        atual += _centenas[t]!;
        achou = true;
      } else if (_multiplicadores.containsKey(t)) {
        final m = _multiplicadores[t]!;
        total += (atual == 0 ? 1 : atual) * m;
        atual = 0;
        achou = true;
      }
    }
    total += atual;

    if (achou && total > 0) {
      final todas = [
        ..._unidades.keys,
        ..._dezenas.keys,
        ..._centenas.keys,
        ..._multiplicadores.keys,
      ].join('|');
      final padrao = RegExp(
        r'\b(?:' + todas + r')(?:\s+(?:e\s+)?(?:' + todas + r'))*\b',
        caseSensitive: false,
      );
      final m = padrao.firstMatch(input);
      if (m == null) return input;

      // "2 mil" chegava aqui e saía "2 1000": o multiplicador era convertido
      // sozinho e o regex de valor depois lia só o "2". Quando há algarismo
      // imediatamente antes, a conversão por extenso não é da conta dele —
      // o sufixo `mil` do regex de valor resolve, e melhor.
      final antes = input.substring(0, m.start);
      if (RegExp(r'\d\s*$').hasMatch(antes)) return input;

      return input.replaceRange(m.start, m.end, total.toInt().toString());
    }
    return input;
  }

  /// "1.250,00" → 1250.0 · "50,90" → 50.9 · "1250" → 1250.0
  static double? _parseValor(String raw) {
    var s = raw.trim();
    final ultimaVirgula = s.lastIndexOf(',');
    final ultimoPonto = s.lastIndexOf('.');

    if (ultimaVirgula > ultimoPonto) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (ultimoPonto > ultimaVirgula) {
      final casas = s.length - ultimoPonto - 1;
      if (casas == 3 && ultimaVirgula == -1) {
        s = s.replaceAll('.', '');
      } else {
        s = s.replaceAll(',', '');
      }
    }
    return double.tryParse(s);
  }

  static int _editDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    var anterior = List<int>.generate(b.length + 1, (i) => i);
    var atual = List<int>.filled(b.length + 1, 0);

    for (var i = 0; i < a.length; i++) {
      atual[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final custo = a[i] == b[j] ? 0 : 1;
        atual[j + 1] = [
          atual[j] + 1,
          anterior[j + 1] + 1,
          anterior[j] + custo,
        ].reduce((x, y) => x < y ? x : y);
      }
      final tmp = anterior;
      anterior = atual;
      atual = tmp;
    }
    return anterior[b.length];
  }

  /// Casamento tolerante a erro de transcrição, só para palavra única.
  static bool _fuzzyMatch(List<String> inputWords, String keyword) {
    if (keyword.contains(' ')) return false; // multipalavra vai no contains()
    if (keyword.length < 4) return false;
    for (final w in inputWords) {
      if (w.length < 3) continue;
      final dist = _editDistance(w, keyword);
      final limite = keyword.length >= 6 ? 2 : 1;
      if (dist <= limite) return true;
    }
    return false;
  }

  static VoiceParseResult parse(String text) {
    final preprocessado = _palavrasParaDigitos(text.toLowerCase().trim());
    final lower = preprocessado.toLowerCase().trim();
    final inputWords = lower.split(RegExp(r'[\s,]+'));

    final isIncome = _incomeKeywords.any((k) => lower.contains(k));

    // Valor: "50", "R$ 50", "50 reais", "50,90", "1.250,00", "2 mil", "35 pila"
    double? amount;
    final amountRegex = RegExp(
      r'(?:r\$\s*|rs\.?\s*)?'
      // A primeira alternativa exige PELO MENOS um grupo de milhar. Com
      // `(?:\.\d{3})*` ela aceitava zero grupos e então `\d{1,3}` casava só
      // os três primeiros dígitos: "1500" virava "150" e "dois mil reais"
      // chegava como R$ 200,00 — dez vezes menos, sem nenhum aviso.
      r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)'
      r'\s*(mil|k|milh(?:ao|ão|oes|ões))?'
      r'(?:\s*(?:reais|real|pila|conto|contos|pau|mangos?))?',
      caseSensitive: false,
    );
    final match = amountRegex.firstMatch(lower);
    if (match != null) {
      amount = _parseValor(match.group(1)!);
      final sufixo = match.group(2)?.toLowerCase();
      if (sufixo == 'mil' || sufixo == 'k') {
        amount = (amount ?? 0) * 1000;
      } else if (sufixo != null && sufixo.startsWith('milh')) {
        amount = (amount ?? 0) * 1000000;
      }
    }

    // Categoria: substring vale mais, fuzzy de palavra única vale menos
    String? category;
    double melhorScore = 0;
    _categoryKeywords.forEach((cat, keywords) {
      double score = 0;
      for (final k in keywords) {
        if (lower.contains(k)) {
          score += 1 + (k.length / 20);
        } else if (_fuzzyMatch(inputWords, k)) {
          score += 0.6;
        }
      }
      if (score > melhorScore) {
        melhorScore = score;
        category = cat;
      }
    });

    const minScore = 1.0;
    const maxScore = 5.0;
    double? confidence;
    if (melhorScore >= minScore) {
      confidence = (melhorScore / maxScore).clamp(0.0, 1.0);
    } else {
      category = null;
    }

    // Descrição: tira as palavras de função e os números
    final stopWords = {
      'no', 'na', 'nos', 'nas', 'em', 'de', 'do', 'da', 'dos', 'das',
      'com', 'por', 'para', 'pra', 'pro', 'ao', 'aos', 'um', 'uma',
      'os', 'as', 'que', 'foi', 'era', 'meu', 'minha', 'eu', 'me',
      'gastei', 'gasto', 'paguei', 'pagar', 'pago', 'comprei',
      'recebi', 'ganhei', 'reais', 'real', 'pila', 'conto', 'contos',
      'mil', 'milhao', 'milhão', 'hoje', 'ontem', 'agora',
    };
    final tokens = lower
        .split(RegExp(r'[\s,]+'))
        .where((w) => w.length > 1)
        .where((w) => !stopWords.contains(w))
        .where((w) => !RegExp(r'^\d').hasMatch(w))
        .toList();
    final description = tokens.isNotEmpty
        ? tokens.take(4).map((w) => w[0].toUpperCase() + w.substring(1)).join(' ')
        : null;

    return VoiceParseResult(
      amount: amount,
      category: category,
      description: description,
      type: isIncome ? 'income' : 'expense',
      categoryConfidence: confidence,
    );
  }
}
