import 'package:spendify/model/finance/card_import.dart';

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

  // ── Operacao que NAO aconteceu ──────────────────────────────────────────
  // O caso que motivou esta lista: "sua transacao nao foi concluida, verifique
  // se ha saldo suficiente" virava uma despesa de R$ 8,00. A mensagem tem
  // valor, tem "transacao", e o parser lia o valor e o verbo — mas o dinheiro
  // nunca saiu da conta. Aviso de recusa nao e lancamento, e e por isso que
  // estas mensagens sao DESCARTADAS inteiras, nao convertidas em outro tipo.
  //
  // Comparadas contra o texto sem acento (`_semAcento`): o mesmo banco manda
  // "nao concluida" e "não concluída" conforme o canal.
  static const _recusaKeywords = [
    'nao foi concluida', 'nao foi concluido', 'nao concluida',
    'nao concluido', 'nao foi efetivada', 'nao foi realizada',
    'nao foi processada', 'nao foi possivel concluir',
    'nao foi possivel realizar', 'nao foi possivel processar',
    'nao autorizada', 'nao autorizado', 'nao aprovada', 'nao aprovado',
    'recusada', 'recusado', 'negada', 'negado',
    'cancelada', 'cancelado', 'cancelamento',
    'saldo insuficiente', 'saldo e insuficiente', 'sem saldo',
    'saldo suficiente', 'limite insuficiente', 'fundos insuficientes',
    'transacao invalida', 'falha na transacao', 'nao efetivada',
  ];

  /// Operacao revertida. Ela nunca pode virar despesa, mesmo quando a
  /// mensagem tambem fala em "compra" ou "pagamento": o dinheiro voltou.
  ///
  /// Sem esta regra, "Compra de R$ 25,90 estornada" caía em `isDebit` por
  /// causa de "compra" e `isCredit` por causa de "estornada", e o desempate
  /// do parser escolhia despesa — lançando de novo o gasto que o banco
  /// acabara de devolver.
  static const _estornoKeywords = [
    'estorno', 'estornada', 'estornado', 'reembolso', 'reembolsada',
    'reembolsado', 'devolucao', 'devolvida', 'devolvido',
  ];

  /// A compra foi recusada ou não se completou. É a lista acima sem os
  /// "cancelado": numa planilha, "cancelamento" costuma ser um crédito de
  /// verdade.
  static bool compraNaoAconteceu(String texto) {
    final limpo = _semAcento(texto);
    return _recusaKeywords
        .any((k) => !k.startsWith('cancel') && limpo.contains(k));
  }

  /// Sem acento e em caixa baixa, para as duas listas acima.
  static String _semAcento(String s) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';
    final sb = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = de.indexOf(ch);
      sb.write(i == -1 ? ch : para[i]);
    }
    return sb.toString();
  }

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

  /// A planilha usa as mesmas regras para sugerir a categoria.
  static Map<String, String> get categoriasPorEstabelecimento =>
      _merchantCategories;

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
  /// A mensagem veio de um remetente de serviço, e não de uma pessoa?
  ///
  /// O PRD manda processar só remetentes reconhecidos, e a razão não é só
  /// acerto do parser: é minimização. Ler a conversa da família com a escola
  /// ou com o médico para procurar "R$" é varrer a vida inteira da pessoa
  /// atrás de uma compra.
  ///
  /// Banco no Brasil manda de nome ("Nubank") ou de código curto ("24040").
  /// Pessoa manda de telefone com DDD. Então a regra é: nome conhecido passa;
  /// código curto passa; telefone NÃO passa, mesmo que a mensagem fale em
  /// dinheiro. Um Pix que um parente avisou por SMS não é extrato.
  ///
  /// Isto deixa passar o SMS de um banco que não está na lista e manda de um
  /// remetente longo e desconhecido — fica registrado como limitação, e o
  /// conserto é acrescentar o nome, não afrouxar a regra.
  static bool remetenteDeServico(String sender) {
    if (sender.trim().isEmpty) return false;
    if (_bankFromSender(sender) != null) return true;

    final so = sender.replaceAll(RegExp(r'[^0-9]'), '');
    final soDigitos = so.length == sender.replaceAll(RegExp(r'[\s\+\-\(\)]'), '').length;

    // Código curto de serviço: até 6 dígitos. Telefone brasileiro tem 10 ou
    // mais (com DDD), 12 ou 13 com o código do país.
    if (soDigitos && so.isNotEmpty) return so.length <= 6;

    // Remetente alfanumérico (nome de serviço), sem espaço: aceita. Operadora
    // e banco usam isso; pessoa, não.
    return !sender.trim().contains(' ');
  }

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

  /// Indícios de que a mensagem é golpe ou propaganda, não extrato.
  ///
  /// Descoberto por teste: "ATENCAO: debito de R$ 890,00 nao reconhecido.
  /// Cancele em www.banco-seguro.net" e "Voce ganhou R$ 500,00! Resgate
  /// agora: http://premio.co/abc" viravam lançamento. O primeiro sujava o mês
  /// do cliente com uma despesa que não existiu; e, pior que o valor errado,
  /// um golpe que entra como lançamento ganha a aparência de algo que o app
  /// reconheceu como legítimo.
  ///
  /// A regra mais forte é o link: aviso de transação de banco NÃO traz link.
  /// Golpe sempre traz, porque o link é o objetivo dele. O custo de errar é
  /// assimétrico e decide o desenho: deixar de lançar uma compra real é
  /// chato e a pessoa corrige à mão; lançar um golpe não tem conserto do
  /// lado de cá. Então na dúvida o parser recusa.
  static final _linkRegex = RegExp(
    r'(https?://|www\.|bit\.ly|tinyurl|[a-z0-9\-]+\.(com|net|br|site|co|link|info|xyz|online|app)\b)',
    caseSensitive: false,
  );

  /// Iscas: o que o golpe precisa dizer para a pessoa clicar, e o que a
  /// propaganda diz para parecer dinheiro entrando.
  static const _iscaKeywords = [
    'voce ganhou', 'resgate', 'premio', 'premiado', 'sorteio',
    'regularize', 'regularizar', 'nao reconhecido', 'nao reconhecida',
    'sera encerrada', 'sera bloqueado', 'sera bloqueada', 'foi bloqueado',
    'foi bloqueada', 'atualize seus dados', 'recadastr',
    'clique', 'acesse o link', 'evite o bloqueio', 'urgente',
    'cashback', 'aproveite', 'ate r\$', 'promocao', 'desconto de ate',
  ];

  static bool _pareceGolpeOuPropaganda(String message) {
    if (_linkRegex.hasMatch(message)) return true;
    final limpo = _semAcento(message);
    return _iscaKeywords.any(limpo.contains);
  }

  static SmsTransaction? _parse(String message, {String sender = ''}) {
    final lower = message.toLowerCase();

    // Golpe e propaganda saem antes de tudo, inclusive antes de procurar
    // valor: nada de bom vem de tentar interpretar essas mensagens.
    if (_pareceGolpeOuPropaganda(message)) return null;

    // Descarta codigo de verificacao antes de qualquer coisa
    if (lower.contains('codigo') || lower.contains('código') ||
        lower.contains('token') || lower.contains('nao compartilhe') ||
        lower.contains('não compartilhe') || lower.contains('senha')) {
      return null;
    }

    // Recusa, negativa ou cancelamento: a operacao nao aconteceu, e nenhum
    // lancamento sai daqui. Antes de procurar valor, de proposito — o valor
    // existe na mensagem e e justamente ele que nao pode virar despesa.
    final semAcento = _semAcento(message);
    if (_recusaKeywords.any(semAcento.contains)) return null;

    // Fatura do cartao fechada, vencendo ou paga: as compras dela ja entraram
    // uma a uma, e lancar o total de novo dobraria o gasto do mes.
    if (ehAvisoDeFatura(message)) return null;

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

    // Estorno manda sobre debito: "compra estornada" tem as duas palavras, e
    // sem esta linha o desempate abaixo a lancaria como despesa.
    final ehEstorno = _estornoKeywords.any(semAcento.contains);

    // "Pix" sozinho nao diz o sentido; so entra se houver enviado/recebido,
    // o que os blocos acima ja cobrem.
    final type = ehEstorno || (isCredit && !isDebit) ? 'income' : 'expense';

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
