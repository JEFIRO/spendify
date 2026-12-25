// Como uma planilha está escrita: o que cada coluna é e em que formato vêm data
// e número.
//
// Um campo nulo quer dizer "descubra sozinho". É o caso comum: só fica fixo o que
// a pessoa mudou em "Ajustar leitura" ou guardou num modelo.

/// O que uma coluna da planilha pode ser.
enum CampoCsv {
  data('Data'),
  valor('Valor'),
  debito('Débito (saiu)'),
  credito('Crédito (entrou)'),
  descricao('Descrição'),
  categoria('Categoria'),
  subcategoria('Subcategoria'),
  conta('Conta'),
  cartao('Cartão'),
  tipo('Tipo (entrada ou saída)'),
  identificador('Identificador'),
  tags('Tags'),
  observacoes('Observações'),
  efetivacao('Data de efetivação'),
  ignorar('Ignorar');

  const CampoCsv(this.rotulo);
  final String rotulo;
}

enum CodificacaoCsv {
  utf8('Atual (UTF-8)'),
  latin1('Antiga (Windows)');

  const CodificacaoCsv(this.rotulo);
  final String rotulo;
}

enum FormatoDeData {
  diaMesAno('Dia/mês/ano'),
  mesDiaAno('Mês/dia/ano'),
  anoMesDia('Ano-mês-dia');

  const FormatoDeData(this.rotulo);
  final String rotulo;
}

enum FormatoDeNumero {
  brasileiro('1.234,56'),
  americano('1,234.56');

  const FormatoDeNumero(this.rotulo);
  final String rotulo;
}

/// Os separadores que o app conhece, com o nome que a pessoa lê.
const separadoresCsv = <String, String>{
  ';': 'Ponto e vírgula (;)',
  ',': 'Vírgula (,)',
  '\t': 'Tabulação',
  '|': 'Barra (|)',
};

/// "Descrição contém X" → categoria.
class RegraDeCategoria {
  final String contem;
  final String categoria;
  const RegraDeCategoria(this.contem, this.categoria);

  @override
  bool operator ==(Object other) =>
      other is RegraDeCategoria &&
      other.contem == contem &&
      other.categoria == categoria;
  @override
  int get hashCode => Object.hash(contem, categoria);
}

class FormatoCsv {
  final CodificacaoCsv? codificacao;
  final String? separador;
  final FormatoDeData? data;
  final FormatoDeNumero? numero;

  /// Quantas linhas ficam antes da tabela.
  final int? linhasAPular;
  final bool? temCabecalho;

  /// Posição da coluna → o que ela é. Vazio: pelo cabeçalho.
  final Map<int, CampoCsv> colunas;
  final bool inverterSinais;

  /// Entra já valendo, em vez de esperar em "A confirmar".
  final bool efetivada;
  final List<String> ignorarSeContem;
  final List<RegraDeCategoria> regras;

  const FormatoCsv({
    this.codificacao,
    this.separador,
    this.data,
    this.numero,
    this.linhasAPular,
    this.temCabecalho,
    this.colunas = const {},
    this.inverterSinais = false,
    this.efetivada = false,
    this.ignorarSeContem = const [],
    this.regras = const [],
  });

  bool tem(CampoCsv c) => colunas.containsValue(c);

  /// Sem data e valor não há lançamento.
  bool get completo =>
      tem(CampoCsv.data) &&
      (tem(CampoCsv.valor) || tem(CampoCsv.debito) || tem(CampoCsv.credito));

  /// A coluna [indice] passa a ser [campo]. Só a descrição pode juntar várias
  /// colunas: nas outras, a antiga dona passa a ser ignorada.
  FormatoCsv comColuna(int indice, CampoCsv campo) => copyWith(colunas: {
        for (final MapEntry(:key, :value) in colunas.entries)
          key: value == campo && campo != CampoCsv.descricao
              ? CampoCsv.ignorar
              : value,
        indice: campo,
      });

  /// `() => null` devolve o campo à detecção automática.
  FormatoCsv copyWith({
    CodificacaoCsv? Function()? codificacao,
    String? Function()? separador,
    FormatoDeData? Function()? data,
    FormatoDeNumero? Function()? numero,
    int? Function()? linhasAPular,
    bool? Function()? temCabecalho,
    Map<int, CampoCsv>? colunas,
    bool? inverterSinais,
    bool? efetivada,
    List<String>? ignorarSeContem,
    List<RegraDeCategoria>? regras,
  }) =>
      FormatoCsv(
        codificacao: codificacao == null ? this.codificacao : codificacao(),
        separador: separador == null ? this.separador : separador(),
        data: data == null ? this.data : data(),
        numero: numero == null ? this.numero : numero(),
        linhasAPular: linhasAPular == null ? this.linhasAPular : linhasAPular(),
        temCabecalho: temCabecalho == null ? this.temCabecalho : temCabecalho(),
        colunas: colunas ?? this.colunas,
        inverterSinais: inverterSinais ?? this.inverterSinais,
        efetivada: efetivada ?? this.efetivada,
        ignorarSeContem: ignorarSeContem ?? this.ignorarSeContem,
        regras: regras ?? this.regras,
      );

  Map<String, dynamic> toJson() => {
        'codificacao': codificacao?.name,
        'separador': separador,
        'data': data?.name,
        'numero': numero?.name,
        'linhas_a_pular': linhasAPular,
        'tem_cabecalho': temCabecalho,
        'colunas': {
          for (final MapEntry(:key, :value) in colunas.entries)
            '$key': value.name,
        },
        'inverter_sinais': inverterSinais,
        'efetivada': efetivada,
        'ignorar_se_contem': ignorarSeContem,
        'regras': [
          for (final r in regras)
            {'contem': r.contem, 'categoria': r.categoria},
        ],
      };

  /// Lança [FormatException] quando algo não é o que devia: o arquivo de um
  /// modelo pode vir de qualquer lugar.
  factory FormatoCsv.fromJson(Map<String, dynamic> j) {
    T? umDe<T extends Enum>(String campo, List<T> opcoes) {
      final v = j[campo];
      if (v == null) return null;
      return opcoes.firstWhere((o) => o.name == v,
          orElse: () => throw FormatException(campo));
    }

    T? opcional<T>(String campo) {
      final v = j[campo];
      if (v is T?) return v;
      throw FormatException(campo);
    }

    final separador = opcional<String>('separador');
    if (separador != null && !separadoresCsv.containsKey(separador)) {
      throw const FormatException('separador');
    }
    final pular = opcional<int>('linhas_a_pular');
    if (pular != null && (pular < 0 || pular > 1000)) {
      throw const FormatException('linhas_a_pular');
    }

    final colunas = <int, CampoCsv>{};
    (opcional<Map>('colunas') ?? const {}).forEach((k, v) {
      final i = int.tryParse('$k');
      final campo = CampoCsv.values.where((c) => c.name == v).firstOrNull;
      if (i == null || i < 0 || i > 200 || campo == null) {
        throw const FormatException('colunas');
      }
      colunas[i] = campo;
    });

    String texto(Object? v, String campo) => v is String && v.length <= 200
        ? v
        : throw FormatException(campo);

    return FormatoCsv(
      codificacao: umDe('codificacao', CodificacaoCsv.values),
      separador: separador,
      data: umDe('data', FormatoDeData.values),
      numero: umDe('numero', FormatoDeNumero.values),
      linhasAPular: pular,
      temCabecalho: opcional<bool>('tem_cabecalho'),
      colunas: colunas,
      inverterSinais: opcional<bool>('inverter_sinais') ?? false,
      efetivada: opcional<bool>('efetivada') ?? false,
      ignorarSeContem: [
        for (final t in opcional<List>('ignorar_se_contem') ?? const [])
          texto(t, 'ignorar_se_contem'),
      ],
      regras: [
        for (final r in opcional<List>('regras') ?? const [])
          if (r is Map)
            RegraDeCategoria(
                texto(r['contem'], 'regras'), texto(r['categoria'], 'regras'))
          else
            throw const FormatException('regras'),
      ],
    );
  }
}
