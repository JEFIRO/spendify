// A conta como as telas de "Contas" a conhecem.
//
// `AccountModel` (model/finance_models.dart) continua sendo o espelho cru da
// tabela, usado por metas, dívidas e pela view de saldo. Esta classe é o
// modelo de domínio do módulo: ela carrega também o que o formulário pede —
// imagem, cheque especial, agrupamento, número, chaves e ordem — e sabe
// converter para o `Map` que o Supabase aceita.
//
// Por que um modelo separado em vez de inchar `AccountModel`: o resto do app
// monta `AccountModel` em dez lugares com construtor const e três campos. Um
// construtor de dezesseis campos obrigatórios quebraria todos eles.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance_models.dart';

/// Categoria da conta: o par cor + ícone que o card e o avatar usam, e o
/// rótulo que aparece como subtítulo ("Conta Corrente").
///
/// As cinco primeiras são fixas; o "+" do formulário cria outras, que viajam
/// gravadas na própria linha da conta (nome, cor, ícone). Assim o usuário cria
/// uma categoria sem que o banco precise de uma tabela nova — e sem que o
/// `check (kind in ...)` da 0004 precise mudar.
@immutable
class AccountCategory {
  final String nome;
  final Color cor;
  final IconData icone;

  /// Para qual `kind` da tabela esta categoria aponta. É o campo que a view
  /// `account_balances` e as outras telas continuam lendo.
  final AccountKind kind;

  const AccountCategory({
    required this.nome,
    required this.cor,
    required this.icone,
    required this.kind,
  });

  static const outros = AccountCategory(
    nome: 'Outros',
    cor: Color(0xFF9AA0A6),
    icone: PhosphorIconsLight.bank,
    kind: AccountKind.other,
  );

  static const carteira = AccountCategory(
    nome: 'Carteira',
    cor: Color(0xFF4DD0E1),
    icone: PhosphorIconsLight.wallet,
    kind: AccountKind.cash,
  );

  static const contaCorrente = AccountCategory(
    nome: 'Conta Corrente',
    cor: Color(0xFF81C995),
    icone: PhosphorIconsLight.bank,
    kind: AccountKind.checking,
  );

  static const investimento = AccountCategory(
    nome: 'Investimento',
    cor: Color(0xFF8AB4F8),
    icone: PhosphorIconsLight.bank,
    kind: AccountKind.investment,
  );

  static const reserva = AccountCategory(
    nome: 'Reserva de emergência',
    cor: Color(0xFF81C995),
    icone: PhosphorIconsLight.piggyBank,
    kind: AccountKind.savings,
  );

  /// Na ordem em que o menu do formulário as mostra.
  static const padroes = <AccountCategory>[
    outros,
    carteira,
    contaCorrente,
    investimento,
    reserva,
  ];

  /// Ícones oferecidos quando o usuário cria a própria categoria. Um conjunto
  /// pequeno e de uma família só — nada de glifo solto.
  static const iconesDisponiveis = <IconData>[
    PhosphorIconsLight.bank,
    PhosphorIconsLight.wallet,
    PhosphorIconsLight.piggyBank,
    PhosphorIconsLight.chartLineUp,
    PhosphorIconsLight.vault,
    PhosphorIconsLight.coins,
    PhosphorIconsLight.handCoins,
    PhosphorIconsLight.currencyCircleDollar,
  ];

  static const coresDisponiveis = <Color>[
    Color(0xFF9AA0A6),
    Color(0xFF4DD0E1),
    Color(0xFF81C995),
    Color(0xFF8AB4F8),
    Color(0xFFFDD663),
    Color(0xFFE57373),
    Color(0xFFC58AF9),
    Color(0xFF5F7F8F),
  ];

  /// Reconstrói a categoria a partir da linha. Sem `category_name` gravado
  /// (contas criadas antes da 0024), cai na categoria padrão do `kind`.
  factory AccountCategory.fromRow(Map<String, dynamic> j, AccountKind kind) {
    final nome = (j['category_name'] as String?)?.trim();
    if (nome == null || nome.isEmpty) return AccountCategory.doKind(kind);

    final corHex = j['category_color'] as String?;
    final iconeCodigo = j['category_icon'] as String?;
    final base = AccountCategory.doKind(kind);

    return AccountCategory(
      nome: nome,
      cor: _corDeHex(corHex) ?? base.cor,
      icone: _iconeDeCodigo(iconeCodigo) ?? base.icone,
      kind: kind,
    );
  }

  static AccountCategory doKind(AccountKind k) => switch (k) {
        AccountKind.checking => contaCorrente,
        AccountKind.cash => carteira,
        AccountKind.investment => investimento,
        AccountKind.savings => reserva,
        AccountKind.other => outros,
      };

  static Color? _corDeHex(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final limpo = hex.replaceFirst('#', '');
    final valor = int.tryParse(limpo.length == 6 ? 'FF$limpo' : limpo, radix: 16);
    return valor == null ? null : Color(valor);
  }

  /// O ícone é gravado como `codePoint`. Só resolve para um ícone da lista
  /// oferecida: um `codePoint` arbitrário vindo do banco não vira IconData
  /// solto (o tree-shaking de ícones remove o que não é constante).
  static IconData? _iconeDeCodigo(String? codigo) {
    final ponto = int.tryParse(codigo ?? '');
    if (ponto == null) return null;
    for (final i in iconesDisponiveis) {
      if (i.codePoint == ponto) return i;
    }
    return null;
  }

  String get corHex =>
      '#${(cor.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  bool operator ==(Object other) =>
      other is AccountCategory &&
      other.nome == nome &&
      other.cor.toARGB32() == cor.toARGB32() &&
      other.icone.codePoint == icone.codePoint;

  @override
  int get hashCode => Object.hash(nome, cor.toARGB32(), icone.codePoint);
}

@immutable
class Account {
  final String? id;
  final String userId;
  final String nome;
  final AccountCategory categoria;

  /// O saldo com que a conta entrou no app. É a base do "Saldo Inicial" que
  /// `computeAccountMonth` acumula mês a mês.
  final double saldoInicial;

  /// Limite do cheque especial. Saldo negativo até este limite não é alerta.
  final double chequeEspecial;

  /// Identificador da instituição escolhida no Seletor de Imagem (ver
  /// `view/accounts/bank_catalog.dart`), ou null.
  final String? imagemId;

  /// Caminho de uma imagem própria, quando o usuário trouxe a dele.
  final String? imagemPath;

  /// Conta "mãe", quando esta é agrupada dentro de outra (várias contas do
  /// mesmo banco).
  final String? agrupadaEmId;

  final String? numero;
  final String? dadosAdicionais;

  final bool padrao;
  final bool padraoDeImportacao;
  final bool exibirNoResumo;
  final bool paraInvestimentos;
  final bool ignorarNosTotais;
  final bool arquivada;

  /// Posição em "Configurar ordem". Menor primeiro.
  final int ordem;

  const Account({
    this.id,
    required this.userId,
    required this.nome,
    this.categoria = AccountCategory.contaCorrente,
    this.saldoInicial = 0,
    this.chequeEspecial = 0,
    this.imagemId,
    this.imagemPath,
    this.agrupadaEmId,
    this.numero,
    this.dadosAdicionais,
    this.padrao = false,
    this.padraoDeImportacao = false,
    this.exibirNoResumo = true,
    this.paraInvestimentos = false,
    this.ignorarNosTotais = false,
    this.arquivada = false,
    this.ordem = 0,
  });

  factory Account.fromJson(Map<String, dynamic> j) {
    final kind = AccountKind.values.firstWhere(
      (k) => k.name == (j['kind'] ?? 'checking'),
      orElse: () => AccountKind.other,
    );
    return Account(
      id: j['id'] as String?,
      userId: j['user_id'] as String,
      nome: (j['name'] as String?) ?? '',
      categoria: AccountCategory.fromRow(j, kind),
      saldoInicial: _num(j['initial_balance']),
      chequeEspecial: _num(j['overdraft_limit']),
      imagemId: j['image_id'] as String?,
      imagemPath: j['image_path'] as String?,
      agrupadaEmId: j['grouped_in_id'] as String?,
      numero: j['account_number'] as String?,
      dadosAdicionais: j['notes'] as String?,
      padrao: j['is_default'] as bool? ?? false,
      padraoDeImportacao: j['is_import_default'] as bool? ?? false,
      exibirNoResumo: j['show_in_summary'] as bool? ?? true,
      paraInvestimentos: j['is_investment'] as bool? ?? false,
      ignorarNosTotais: j['ignore_in_totals'] as bool? ?? false,
      arquivada: j['archived'] as bool? ?? false,
      ordem: (j['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  static double _num(dynamic v) => v == null ? 0.0 : (v as num).toDouble();

  Map<String, dynamic> toRow() => {
        'user_id': userId,
        'name': nome.trim(),
        'kind': categoria.kind.name,
        'initial_balance': saldoInicial,
        'overdraft_limit': chequeEspecial,
        'image_id': imagemId,
        'image_path': imagemPath,
        'category_name': categoria.nome,
        'category_color': categoria.corHex,
        'category_icon': '${categoria.icone.codePoint}',
        'grouped_in_id': agrupadaEmId,
        'account_number': _vazioVirauNulo(numero),
        'notes': _vazioVirauNulo(dadosAdicionais),
        'is_default': padrao,
        'is_import_default': padraoDeImportacao,
        'show_in_summary': exibirNoResumo,
        'is_investment': paraInvestimentos,
        'ignore_in_totals': ignorarNosTotais,
        'archived': arquivada,
        'sort_order': ordem,
      };

  static String? _vazioVirauNulo(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  Account copyWith({
    String? id,
    String? nome,
    AccountCategory? categoria,
    double? saldoInicial,
    double? chequeEspecial,
    String? imagemId,
    bool limparImagemId = false,
    String? imagemPath,
    bool limparImagemPath = false,
    String? agrupadaEmId,
    bool limparAgrupamento = false,
    String? numero,
    String? dadosAdicionais,
    bool? padrao,
    bool? padraoDeImportacao,
    bool? exibirNoResumo,
    bool? paraInvestimentos,
    bool? ignorarNosTotais,
    bool? arquivada,
    int? ordem,
  }) =>
      Account(
        id: id ?? this.id,
        userId: userId,
        nome: nome ?? this.nome,
        categoria: categoria ?? this.categoria,
        saldoInicial: saldoInicial ?? this.saldoInicial,
        chequeEspecial: chequeEspecial ?? this.chequeEspecial,
        imagemId: limparImagemId ? null : (imagemId ?? this.imagemId),
        imagemPath: limparImagemPath ? null : (imagemPath ?? this.imagemPath),
        agrupadaEmId:
            limparAgrupamento ? null : (agrupadaEmId ?? this.agrupadaEmId),
        numero: numero ?? this.numero,
        dadosAdicionais: dadosAdicionais ?? this.dadosAdicionais,
        padrao: padrao ?? this.padrao,
        padraoDeImportacao: padraoDeImportacao ?? this.padraoDeImportacao,
        exibirNoResumo: exibirNoResumo ?? this.exibirNoResumo,
        paraInvestimentos: paraInvestimentos ?? this.paraInvestimentos,
        ignorarNosTotais: ignorarNosTotais ?? this.ignorarNosTotais,
        arquivada: arquivada ?? this.arquivada,
        ordem: ordem ?? this.ordem,
      );

  /// As duas primeiras letras significativas do nome, para o avatar sem logo.
  /// Mesma regra do catálogo de bancos: "Reserva de emergência" vira "RE",
  /// não "RD".
  String get iniciais => iniciaisDe(nome);
}

/// As iniciais de um nome, ignorando "Banco", "de", "do" e companhia — senão
/// "Reserva de emergência" viraria "RD". Mora aqui porque conta e instituição
/// usam a mesma regra, e duas regras diferentes dariam dois avatares para o
/// mesmo nome.
String iniciaisDe(String nome) {
  const ruido = {'banco', 'de', 'do', 'da', 'dos', 'das', 'e', 's', 'a'};
  final partes =
      nome.split(RegExp(r'[\s\-\.]+')).where((p) => p.isNotEmpty).toList();
  final uteis = partes.where((p) => !ruido.contains(p.toLowerCase())).toList();
  final base = uteis.isEmpty ? partes : uteis;
  if (base.isEmpty) return '?';
  if (base.length == 1) {
    final p = base.first;
    return (p.length == 1 ? p : p.substring(0, 2)).toUpperCase();
  }
  return (base[0][0] + base[1][0]).toUpperCase();
}
