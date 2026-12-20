/// Parser de SMS de bancos e meios de pagamento brasileiros.
///
/// Formatos cobertos (os mais comuns em dez/2026):
///   "Compra aprovada no cartao final 1234 PADARIA SAO JOSE R$ 25,90"
///   "CAIXA: Compra aprovada MERCADO X R$ 1.234,56 em 05/12"
///   "Nubank: Voce recebeu um Pix de R$ 150,00 de Maria Silva"
///   "Pix enviado de R$ 80,00 para JOAO P. em 05/12/2026"
///   "Seu salario de R$ 4.200,00 foi creditado"
///
/// O valor segue a convencao brasileira: ponto separa milhar, virgula separa
/// centavos. `_parseValor` trata os dois formatos para nao quebrar com SMS de
/// gateway internacional, que as vezes manda 1,234.56.
class SmsTransaction {
  final String rawMessage;
  final double amount;
  final String type; // 'expense' ou 'income'
  final String merchant;
  final String category;
  final DateTime date;
  bool isSelected;

  SmsTransaction({
    required this.rawMessage,
    required this.amount,
    required this.type,
    required this.merchant,
    required this.category,
    required this.date,
    this.isSelected = true,
  });
}

class SmsParserService {
  // ── Valor ───────────────────────────────────────────────────────────────
  // Principal: R$ 25,90 / R$25,90 / RS 1.234,56 / BRL 80,00
  static final _amountRegex = RegExp(
    r'(?:r\$\s*|rs\.?\s*|brl\s*)(\d{1,3}(?:\.\d{3})*(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)',
    caseSensitive: false,
  );

  // Secundario: "valor de 80,00" / "no valor 1.200,00" / "quantia de 50"
  static final _amountKeywordRegex = RegExp(
    r'(?:valor|quantia|montante)(?:\s+(?:de|total))?\s*:?\s*(?:r\$\s*|rs\.?\s*)?'
    r'(\d{1,3}(?:\.\d{3})*(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)',
    caseSensitive: false,
  );

  // Terciario: numero logo depois do verbo da operacao
  static final _proximityRegex = RegExp(
    r'(?:aprovada|debitado|debitada|creditado|creditada|pago|paga|recebido|recebida|'
    r'enviado|enviada|sacado|transferido|gastou|cobranca\s+de)\s+'
    r'(?:de\s+|em\s+|no\s+valor\s+de\s+|r\$\s*|rs\.?\s*)?'
    r'(\d{1,3}(?:\.\d{3})*(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)',
    caseSensitive: false,
  );

  // Numeros que NAO sao valor: final do cartao, agencia, conta, CPF, protocolo.
  static final _accountOrRefPattern = RegExp(
    r'(?:final|finais|cart(?:a|ã)o|conta|c/c|ag(?:encia|ência)?\.?|cpf|cnpj|'
    r'doc|ref(?:erencia)?|protocolo|autoriza(?:cao|ção)|n[ºo°]\.?|#|terminad[oa]s?\s+em)'
    r'\s*[x*\d\.\-/]*?(\d{3,})',
    caseSensitive: false,
  );

  // ── Natureza da operacao ────────────────────────────────────────────────
  static const _debitKeywords = [
    'compra aprovada', 'compra', 'debitado', 'debitada', 'debito', 'débito',
    'pagamento', 'pago', 'paga ', 'saque', 'sacado', 'gastou', 'gasto de',
    'pix enviado', 'pix realizado', 'transferencia enviada',
    'transferência enviada', 'enviou um pix', 'voce enviou', 'você enviou',
    'cobranca', 'cobrança', 'fatura', 'boleto', 'débito automático',
    'debito automatico', 'compra no debito', 'compra no crédito',
  ];

  static const _creditKeywords = [
    'creditado', 'creditada', 'recebeu um pix', 'pix recebido',
    'voce recebeu', 'você recebeu', 'deposito', 'depósito', 'depositado',
    'estorno', 'estornado', 'salario', 'salário', 'reembolso',
    'transferencia recebida', 'transferência recebida', 'cashback',
    'rendimento', 'resgate',
  ];

  // ── Estabelecimento ─────────────────────────────────────────────────────
  // "em PADARIA X" / "no MERCADO Y" / "para Joao P." / "de Maria Silva"
  static final _merchantRegex = RegExp(
    r'(?:\bem\b|\bno\b|\bna\b|\bpara\b|\bde\b)\s+'
    r'([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9\s&\-\.\*]{2,34}?)'
    r'(?:\s+(?:em|no dia|dia|as|às|ref|valor|r\$)\b|\s*[-–,;:/]|\s*$)',
    caseSensitive: false,
  );

  // "Compra aprovada ... ESTABELECIMENTO R$ 25,90" — nome colado antes do valor
  static final _beforeAmountRegex = RegExp(
    r'([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9\s&\-\.\*]{3,34}?)\s*(?:-\s*)?r\$',
    caseSensitive: false,
  );

  // Chave Pix com e-mail: nome@dominio
  static final _pixKeyRegex = RegExp(r'\b([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9\.\-]{1,25})@[a-z]{2,}');

  static const _invalidMerchants = {
    'r\$', 'rs', 'brl', 'real', 'reais', 'seu', 'sua', 'voce', 'você',
    'conta', 'cartao', 'cartão', 'banco', 'cart', 'the', 'este', 'esta',
    'nosso', 'pix', 'ted', 'doc', 'saldo', 'valor', 'quantia', 'pagamento',
    'transacao', 'transação', 'transferencia', 'transferência', 'compra',
    'credito', 'crédito', 'debito', 'débito', 'cliente', 'ola', 'olá',
    'final', 'dia', 'hoje', 'ontem', 'agencia', 'agência', 'limite',
    'fatura', 'parcela', 'aprovada', 'aprovado', 'realizada', 'efetuada',
  };

  // ── Data ────────────────────────────────────────────────────────────────
  static final _datePatterns = [
    RegExp(r'(\d{1,2})[/\-](\d{1,2})(?:[/\-](\d{2,4}))?'), // dd/mm ou dd/mm/aaaa
    RegExp(r'(\d{1,2})\s*(?:de\s*)?(jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez)'
        r'(?:\w*)\s*(?:de\s*)?(\d{2,4})?', caseSensitive: false),
  ];

  static const _monthMap = {
    'jan': 1, 'fev': 2, 'mar': 3, 'abr': 4, 'mai': 5, 'jun': 6,
    'jul': 7, 'ago': 8, 'set': 9, 'out': 10, 'nov': 11, 'dez': 12,
  };

  // ── Estabelecimento → categoria ─────────────────────────────────────────
  static const Map<String, String> _merchantCategories = {
    // Alimentação
    'ifood': 'Alimentação', 'rappi': 'Alimentação', 'ze delivery': 'Alimentação',
    'zé delivery': 'Alimentação', 'uber eats': 'Alimentação', 'aiqfome': 'Alimentação',
    'padaria': 'Alimentação', 'restaurante': 'Alimentação', 'lanchonete': 'Alimentação',
    'pizzaria': 'Alimentação', 'churrascaria': 'Alimentação', 'cafe': 'Alimentação',
    'burger': 'Alimentação', 'mcdonald': 'Alimentação', 'bk ': 'Alimentação',
    'subway': 'Alimentação', 'starbucks': 'Alimentação', 'habib': 'Alimentação',
    'outback': 'Alimentação', 'bar ': 'Alimentação',
    // Mercado
    'supermercado': 'Mercado', 'mercado': 'Mercado', 'atacadao': 'Mercado',
    'atacadão': 'Mercado', 'assai': 'Mercado', 'assaí': 'Mercado',
    'carrefour': 'Mercado', 'pao de acucar': 'Mercado', 'pão de açúcar': 'Mercado',
    'extra': 'Mercado', 'big bompreco': 'Mercado', 'bompreco': 'Mercado',
    'hortifruti': 'Mercado', 'sacolao': 'Mercado', 'acougue': 'Mercado',
    'açougue': 'Mercado', 'tenda atacado': 'Mercado', 'dia supermercado': 'Mercado',
    // Transporte
    'uber': 'Transporte', '99app': 'Transporte', '99 tecnologia': 'Transporte',
    'cabify': 'Transporte', 'indriver': 'Transporte', 'metro': 'Transporte',
    'metrô': 'Transporte', 'bilhete unico': 'Transporte', 'bilhete único': 'Transporte',
    'riocard': 'Transporte', 'buser': 'Transporte', 'clickbus': 'Transporte',
    'estacionamento': 'Transporte', 'zona azul': 'Transporte',
    // Carro
    'posto': 'Carro', 'ipiranga': 'Carro', 'petrobras': 'Carro', 'br mania': 'Carro',
    'shell': 'Carro', 'ale combustiveis': 'Carro', 'sem parar': 'Carro',
    'conectcar': 'Carro', 'veloe': 'Carro', 'autopista': 'Carro', 'pedagio': 'Carro',
    'pedágio': 'Carro', 'oficina': 'Carro', 'detran': 'Carro', 'ipva': 'Carro',
    // Viagem
    'latam': 'Viagem', 'gol linhas': 'Viagem', 'azul linhas': 'Viagem',
    'booking': 'Viagem', 'airbnb': 'Viagem', 'decolar': 'Viagem',
    'hotel': 'Viagem', 'pousada': 'Viagem', 'cvc': 'Viagem', '123milhas': 'Viagem',
    // Compras
    'mercado livre': 'Compras', 'mercadolivre': 'Compras', 'magazine luiza': 'Compras',
    'magalu': 'Compras', 'americanas': 'Compras', 'casas bahia': 'Compras',
    'shopee': 'Compras', 'shein': 'Compras', 'aliexpress': 'Compras',
    'amazon': 'Compras', 'renner': 'Compras', 'riachuelo': 'Compras',
    'c&a': 'Compras', 'marisa': 'Compras', 'centauro': 'Compras',
    'leroy merlin': 'Compras', 'kalunga': 'Compras', 'shopping': 'Compras',
    // Assinaturas
    'netflix': 'Assinaturas', 'spotify': 'Assinaturas', 'disney': 'Assinaturas',
    'globoplay': 'Assinaturas', 'hbo': 'Assinaturas', 'max ': 'Assinaturas',
    'prime video': 'Assinaturas', 'youtube premium': 'Assinaturas',
    'deezer': 'Assinaturas', 'paramount': 'Assinaturas', 'apple.com': 'Assinaturas',
    'google one': 'Assinaturas', 'icloud': 'Assinaturas',
    // Lazer
    'cinemark': 'Lazer', 'kinoplex': 'Lazer', 'ingresso.com': 'Lazer',
    'cinepolis': 'Lazer', 'sympla': 'Lazer', 'ticketmaster': 'Lazer',
    'smart fit': 'Lazer', 'academia': 'Lazer', 'bilheteria': 'Lazer',
    // Saúde
    'drogasil': 'Saúde', 'droga raia': 'Saúde', 'raia': 'Saúde',
    'drogaria': 'Saúde', 'pacheco': 'Saúde', 'pague menos': 'Saúde',
    'farmacia': 'Saúde', 'farmácia': 'Saúde', 'unimed': 'Saúde',
    'hapvida': 'Saúde', 'amil': 'Saúde', 'bradesco saude': 'Saúde',
    'laboratorio': 'Saúde', 'hospital': 'Saúde', 'clinica': 'Saúde',
    'clínica': 'Saúde', 'dentista': 'Saúde',
    // Contas
    'enel': 'Contas', 'light servicos': 'Contas', 'cemig': 'Contas',
    'copel': 'Contas', 'coelba': 'Contas', 'celpe': 'Contas', 'cpfl': 'Contas',
    'equatorial': 'Contas', 'sabesp': 'Contas', 'cedae': 'Contas',
    'embasa': 'Contas', 'comgas': 'Contas', 'vivo': 'Contas', 'claro': 'Contas',
    'tim ': 'Contas', 'oi fibra': 'Contas', 'net servicos': 'Contas',
    'condominio': 'Contas', 'condomínio': 'Contas', 'aluguel': 'Contas',
    // Educação
    'faculdade': 'Educação', 'universidade': 'Educação', 'curso': 'Educação',
    'escola': 'Educação', 'colegio': 'Educação', 'colégio': 'Educação',
    'udemy': 'Educação', 'alura': 'Educação',
    // Instituições (sem categoria propria)
    'nubank': 'Outros', 'picpay': 'Outros', 'mercado pago': 'Outros',
    'pagbank': 'Outros', 'pagseguro': 'Outros', 'banco inter': 'Outros',
  };

  // ── Remetentes ──────────────────────────────────────────────────────────
  static const _senderBankNames = {
    'nubank': 'Nubank', 'nu': 'Nubank',
    'itau': 'Itaú', 'itaú': 'Itaú', 'bradesco': 'Bradesco',
    'santander': 'Santander', 'caixa': 'Caixa', 'cef': 'Caixa',
    'bb': 'Banco do Brasil', 'bancodobrasil': 'Banco do Brasil',
    'inter': 'Banco Inter', 'c6': 'C6 Bank', 'original': 'Banco Original',
    'next': 'Next', 'neon': 'Neon', 'picpay': 'PicPay',
    'mercadopago': 'Mercado Pago', 'pagbank': 'PagBank',
    'sicredi': 'Sicredi', 'sicoob': 'Sicoob', 'banrisul': 'Banrisul',
    'btg': 'BTG', 'safra': 'Safra', 'will': 'Will Bank',
  };

  static String? _bankFromSender(String sender) {
    final lower = sender.toLowerCase().replaceAll(RegExp(r'[^a-z0-9áéíóúâêôãõç]'), '');
    for (final entry in _senderBankNames.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return null;
  }

  // ── API ─────────────────────────────────────────────────────────────────
  static List<SmsTransaction> parseAll(List<String> messages, {String sender = ''}) {
    final results = <SmsTransaction>[];
    final seen = <String>{};

    for (final msg in messages) {
      final tx = _parse(msg, sender: sender);
      if (tx != null) {
        final key = '${tx.amount}_${tx.merchant}';
        if (!seen.contains(key)) {
          seen.add(key);
          results.add(tx);
        }
      }
    }

    results.sort((a, b) => b.date.compareTo(a.date));
    return results;
  }

  /// Converte "1.234,56" (BR) ou "1,234.56" (internacional) para double.
  static double? _parseValor(String raw) {
    var s = raw.trim();
    final ultimaVirgula = s.lastIndexOf(',');
    final ultimoPonto = s.lastIndexOf('.');

    if (ultimaVirgula > ultimoPonto) {
      // BR: ponto e milhar, virgula e centavo
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (ultimoPonto > ultimaVirgula) {
      final casas = s.length - ultimoPonto - 1;
      if (casas == 3 && ultimaVirgula == -1) {
        // "1.234" sem centavos: ponto e separador de milhar
        s = s.replaceAll('.', '');
      } else {
        s = s.replaceAll(',', '');
      }
    }
    return double.tryParse(s);
  }

  static SmsTransaction? _parse(String message, {String sender = ''}) {
    final lower = message.toLowerCase();

    // Descarta codigo de verificacao antes de qualquer coisa
    if (lower.contains('codigo') || lower.contains('código') ||
        lower.contains('token') || lower.contains('nao compartilhe') ||
        lower.contains('não compartilhe') || lower.contains('senha')) {
      return null;
    }

    final amountMatch = _amountRegex.firstMatch(lower) ??
        _amountKeywordRegex.firstMatch(lower) ??
        _proximityRegex.firstMatch(lower);

    double? amount;
    if (amountMatch != null) {
      amount = _parseValor(amountMatch.group(1)!);
    } else {
      // Sem prefixo de moeda: junta os numeros "sujos" (cartao, conta, CPF,
      // data) e pega o primeiro que sobrar.
      final sujos = <String>{};
      for (final m in _accountOrRefPattern.allMatches(lower)) {
        sujos.add(m.group(1)!);
      }
      for (final m in RegExp(r'\b(\d{1,2})[/\-](\d{1,2})[/\-](\d{2,4})\b').allMatches(lower)) {
        sujos.addAll([m.group(1)!, m.group(2)!, m.group(3)!]);
      }

      for (final m in RegExp(r'\b(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2}|\d+)\b').allMatches(lower)) {
        final bruto = m.group(1)!;
        if (sujos.contains(bruto.replaceAll(RegExp(r'[.,]'), ''))) continue;
        if (sujos.contains(bruto)) continue;
        final val = _parseValor(bruto);
        if (val == null || val <= 0 || val > 10000000) continue;
        if (bruto.replaceAll(RegExp(r'[.,]'), '').length >= 9) continue;
        amount = val;
        break;
      }
    }

    if (amount == null || amount <= 0) return null;

    final isDebit = _debitKeywords.any((k) => lower.contains(k));
    final isCredit = _creditKeywords.any((k) => lower.contains(k));
    if (!isDebit && !isCredit) return null;

    // "Pix" sozinho nao diz o sentido; so entra se houver enviado/recebido,
    // o que os blocos acima ja cobrem.
    final type = isCredit && !isDebit ? 'income' : 'expense';

    String merchant = 'Desconhecido';

    // 1. Nome colado antes do valor: "... PADARIA SAO JOSE R$ 25,90"
    final antes = _beforeAmountRegex.firstMatch(message);
    if (antes != null) {
      final bruto = antes.group(1)!.trim();
      if (!_isInvalidMerchant(bruto)) merchant = _toTitleCase(bruto);
    }

    // 2. Preposicao + nome: "em PADARIA X", "para Joao P."
    if (merchant == 'Desconhecido') {
      for (final m in _merchantRegex.allMatches(message)) {
        final bruto = m.group(1)!.trim();
        if (!_isInvalidMerchant(bruto)) {
          merchant = _toTitleCase(bruto);
          break;
        }
      }
    }

    // 3. Chave Pix em formato de e-mail
    if (merchant == 'Desconhecido') {
      final pix = _pixKeyRegex.firstMatch(message);
      if (pix != null) {
        final bruto = pix.group(1)!.trim();
        if (!_isInvalidMerchant(bruto)) merchant = _toTitleCase(bruto);
      }
    }

    // 4. Estabelecimento conhecido citado em qualquer lugar da mensagem
    if (merchant == 'Desconhecido') {
      for (final conhecido in _merchantCategories.keys) {
        if (lower.contains(conhecido)) {
          merchant = _toTitleCase(conhecido);
          break;
        }
      }
    }

    // 5. Tipo de operacao como nome
    if (merchant == 'Desconhecido') {
      if (lower.contains('saque') || lower.contains('caixa eletronico') ||
          lower.contains('caixa eletrônico')) {
        merchant = 'Saque';
      } else if (lower.contains('boleto')) {
        merchant = 'Boleto';
      } else if (lower.contains('fatura')) {
        merchant = 'Fatura do cartão';
      } else if (lower.contains('salario') || lower.contains('salário')) {
        merchant = 'Salário';
      } else if (lower.contains('estorno')) {
        merchant = 'Estorno';
      } else if (lower.contains('rendimento')) {
        merchant = 'Rendimento';
      } else if (lower.contains('pix')) {
        merchant = type == 'income' ? 'Pix recebido' : 'Pix enviado';
      } else if (lower.contains('ted') || lower.contains('transferencia') ||
          lower.contains('transferência')) {
        merchant = 'Transferência';
      } else {
        final banco = _bankFromSender(sender);
        if (banco != null) merchant = banco;
      }
    }

    final category = _inferCategory(lower, merchant.toLowerCase(), type);
    final date = _extractDate(lower) ?? DateTime.now();

    return SmsTransaction(
      rawMessage: message,
      amount: amount,
      type: type,
      merchant: merchant,
      category: category,
      date: date,
    );
  }

  static String _inferCategory(String lower, String merchantLower, String type) {
    if (type == 'income') return 'Outros';

    for (final entry in _merchantCategories.entries) {
      if (merchantLower.contains(entry.key) || lower.contains(entry.key)) {
        return entry.value;
      }
    }
    if (lower.contains('gasolina') || lower.contains('etanol') ||
        lower.contains('diesel') || lower.contains('combustivel') ||
        lower.contains('combustível')) return 'Carro';
    if (lower.contains('energia') || lower.contains('agua') ||
        lower.contains('água') || lower.contains('internet') ||
        lower.contains('telefone') || lower.contains('recarga') ||
        lower.contains('boleto') || lower.contains('fatura')) return 'Contas';
    if (lower.contains('medic') || lower.contains('consulta') ||
        lower.contains('exame') || lower.contains('plano de saude') ||
        lower.contains('plano de saúde')) return 'Saúde';
    if (lower.contains('mensalidade') || lower.contains('matricula') ||
        lower.contains('matrícula')) return 'Educação';
    if (lower.contains('passagem') || lower.contains('voo')) return 'Viagem';
    return 'Outros';
  }

  static String _toTitleCase(String s) {
    return s.trim().split(RegExp(r'\s+')).map((w) {
      if (w.isEmpty) return w;
      if (w.length <= 2) return w.toUpperCase();
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');
  }

  static bool _isInvalidMerchant(String name) {
    final lower = name.toLowerCase().trim();
    if (lower.isEmpty || lower.length < 3) return true;
    if (_invalidMerchants.contains(lower)) return true;
    // Primeira palavra sendo ruido ja desqualifica
    final primeira = lower.split(RegExp(r'\s+')).first;
    if (_invalidMerchants.contains(primeira)) return true;
    if (RegExp(r'^\d').hasMatch(lower)) return true;
    if (RegExp(r'^(xx|final|n[ºo°])').hasMatch(lower)) return true;
    // So digitos e pontuacao
    if (!RegExp(r'[A-Za-zÀ-ÿ]{3,}').hasMatch(lower)) return true;
    return false;
  }

  static DateTime? _extractDate(String lower) {
    final agora = DateTime.now();

    final m1 = _datePatterns[0].firstMatch(lower);
    if (m1 != null) {
      final dia = int.tryParse(m1.group(1)!) ?? 1;
      final mes = int.tryParse(m1.group(2)!) ?? 1;
      var ano = int.tryParse(m1.group(3) ?? '') ?? agora.year;
      if (ano < 100) ano += 2000;
      if (dia >= 1 && dia <= 31 && mes >= 1 && mes <= 12) {
        try {
          final d = DateTime(ano, mes, dia);
          // SMS sem ano que caia no futuro pertence ao ano anterior
          if (d.isAfter(agora.add(const Duration(days: 1))) && m1.group(3) == null) {
            return DateTime(ano - 1, mes, dia);
          }
          return d;
        } catch (_) {}
      }
    }

    final m2 = _datePatterns[1].firstMatch(lower);
    if (m2 != null) {
      final dia = int.tryParse(m2.group(1)!) ?? 1;
      final mes = _monthMap[m2.group(2)!.toLowerCase()] ?? 1;
      var ano = int.tryParse(m2.group(3) ?? '') ?? agora.year;
      if (ano < 100) ano += 2000;
      try {
        return DateTime(ano, mes, dia);
      } catch (_) {}
    }

    return null;
  }
}
