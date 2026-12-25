// A planilha inteira, do arquivo às linhas prontas para conferir.
//
// Uma função pura: a mesma entrada dá a mesma saída, e por isso ela corre num
// isolate (lib/services/leitor_de_planilha.dart) e se repete a cada ajuste.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:spendify/model/csv/cabecalho_csv.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';
import 'package:spendify/model/csv/natureza_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';
import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/services/csv_import_service.dart';

/// Por que uma linha ficou de fora, como a pessoa lê.
enum MotivoCsv {
  incompleta('linha incompleta'),
  data('data não entendida'),
  valor('valor não entendido'),
  zero('sem valor'),
  saldo('saldo ou total'),
  naoAconteceu('recusada, estornada ou não concluída'),
  texto('texto que você pediu para ignorar'),
  fatura('pagamento de fatura');

  const MotivoCsv(this.rotulo);
  final String rotulo;
}

class LinhaIgnorada {
  final int numero;
  final MotivoCsv motivo;
  final String texto;
  const LinhaIgnorada(this.numero, this.motivo, this.texto);
}

enum SuspeitaCsv { dataFutura, valorAlto }

class LinhaCsv {
  /// A linha no arquivo, contando do 1.
  final int numero;
  final DateTime data;

  /// Negativo saiu, positivo entrou.
  final double valor;
  final String descricao;
  final NaturezaCsv natureza;
  final bool pagamentoDeFatura;
  final String categoria;
  final String? subcategoria;
  final DateTime? efetivacao;
  final List<String> tags;
  final String? observacoes;

  /// `c:id` ou `k:id`, quando a própria linha diz a conta ou o cartão.
  final String? destino;

  /// A linha crua, só na fatura: é nela que está o final do cartão adicional.
  final String bruto;

  /// Identidades da linha, para não entrar duas vezes. A antiga é a que o app
  /// gravava antes de a conta e o identificador contarem.
  final String hash;
  final String hashAntiga;
  final SuspeitaCsv? suspeita;

  const LinhaCsv({
    required this.numero,
    required this.data,
    required this.valor,
    required this.descricao,
    required this.natureza,
    required this.categoria,
    required this.hash,
    required this.hashAntiga,
    this.pagamentoDeFatura = false,
    this.subcategoria,
    this.efetivacao,
    this.tags = const [],
    this.observacoes,
    this.destino,
    this.bruto = '',
    this.suspeita,
  });
}

enum OrigemDoModelo { usuario, pronto, generico }

/// Tudo de que a leitura precisa. Vai para outro isolate: só dados.
class PedidoCsv {
  final Uint8List bytes;

  /// O que a pessoa ajustou. Presente, vale no lugar de qualquer modelo.
  final FormatoCsv? ajuste;

  /// Os modelos da pessoa, para achar o que casa.
  final List<ModeloCsv> modelos;

  /// O modelo que a pessoa escolheu em "Trocar": o id de um dela, o de um pronto
  /// ou [lerSemModelo].
  final String? forcado;

  /// Quem recebe: `c:id` é conta e `k:id` é cartão. Faz parte da identidade da
  /// linha.
  final String destino;

  /// Para onde vai cada modelo, quando a pessoa ainda não escolheu. Vale no lugar
  /// de [destino].
  final Map<String, String> destinos;

  /// As contas e os cartões dela pelo nome (`c:nome`, `k:nome`), para a planilha
  /// que diz em cada linha de onde o dinheiro saiu.
  final Map<String, String> destinosPorNome;

  /// `income|descrição` ou `expense|descrição` → a categoria que ela usou antes.
  final Map<String, String> historico;

  /// As categorias da pessoa, com o nome normalizado de chave.
  final Map<String, String> categoriasDeDespesa;
  final Map<String, String> categoriasDeReceita;
  final DateTime hoje;

  const PedidoCsv({
    required this.bytes,
    required this.hoje,
    this.ajuste,
    this.modelos = const [],
    this.forcado,
    this.destino = '',
    this.destinos = const {},
    this.destinosPorNome = const {},
    this.historico = const {},
    this.categoriasDeDespesa = const {},
    this.categoriasDeReceita = const {},
  });
}

const lerSemModelo = 'generico';

/// O arquivo é a fatura de um cartão, e o sinal segue outra regra.
bool ehFatura(String destino) => destino.startsWith('k:');

String chaveDoHistorico(String descricao, {required bool despesa}) =>
    '${despesa ? 'expense' : 'income'}|${normalizar(descricao)}';

class LeituraCsv {
  /// O formato como foi usado, sem nada em aberto.
  final FormatoCsv formato;
  final OrigemDoModelo origem;

  /// O id do modelo da pessoa ou do pronto.
  final String? modeloId;

  /// Quem recebe, como no pedido ou como o modelo sugeriu.
  final String destino;
  final List<String>? cabecalho;

  /// As primeiras linhas como estão no arquivo.
  final List<List<String>> amostra;
  final int colunas;
  final String assinatura;
  final List<LinhaCsv> linhas;
  final List<LinhaIgnorada> ignoradas;

  /// Nada negativo num extrato de conta: pode ser que o sinal esteja em outro
  /// lugar.
  final bool tudoPositivo;

  const LeituraCsv({
    required this.formato,
    required this.origem,
    required this.modeloId,
    required this.destino,
    required this.cabecalho,
    required this.amostra,
    required this.colunas,
    required this.assinatura,
    required this.linhas,
    required this.ignoradas,
    required this.tudoPositivo,
  });

  bool get entendida => formato.completo;

  int quantas(MotivoCsv m) => ignoradas.where((i) => i.motivo == m).length;

  /// Os títulos das colunas, ou "Coluna 1", "Coluna 2"…
  String titulo(int i) {
    final t = cabecalho != null && i < cabecalho!.length ? cabecalho![i] : '';
    return t.isEmpty ? 'Coluna ${i + 1}' : t;
  }
}

/// O formato para guardar ou continuar ajustando: as colunas ficam resolvidas, e o
/// resto só fica fixo se [fixo] já dizia.
FormatoCsv formatoResolvido(FormatoCsv fixo, LeituraCsv l) => fixo.copyWith(
      separador: () => l.formato.separador,
      data: () => l.formato.data,
      temCabecalho: () => l.formato.temCabecalho,
      colunas: l.formato.colunas,
    );

/// O modelo pronto que [m] copiou e ainda não viu um arquivo.
ModeloPronto? prontoDaCopia(ModeloCsv m) => _prontoDaAssinatura[m.assinatura];

/// Um texto já separado, com a tabela achada e as colunas entendidas.
class _Planilha {
  final FormatoCsv formato;
  final List<LinhaBruta> linhas;
  final Tabela tabela;
  final int colunas;
  _Planilha(this.formato, this.linhas, this.tabela, this.colunas);

  List<String>? get cabecalho => tabela.cabecalho == null ||
          tabela.cabecalho! >= linhas.length
      ? null
      : linhas[tabela.cabecalho!].celulas;

  String get assinatura =>
      assinaturaDaPlanilha(cabecalho, formato.separador!, colunas);
}

_Planilha _montar(String texto, FormatoCsv f, {int? maximo}) {
  final separador = f.separador ?? acharSeparador(texto);
  final linhas = separar(texto, separador, maximo: maximo);
  final tabela = acharTabela(linhas,
      temCabecalho: f.temCabecalho, linhasAPular: f.linhasAPular);
  final cabecalho =
      tabela.cabecalho != null && tabela.cabecalho! < linhas.length
          ? linhas[tabela.cabecalho!].celulas
          : null;
  final corpo = [
    for (var i = tabela.inicio;
        i < linhas.length && i < tabela.inicio + 40;
        i++)
      linhas[i].celulas,
  ];
  final largura = cabecalho?.length ??
      corpo.fold<int>(0, (m, l) => l.length > m ? l.length : m);

  var colunas = f.colunas;
  if (colunas.isEmpty) {
    colunas = cabecalho == null ? const {} : colunasDosTitulos(cabecalho);
    if (!FormatoCsv(colunas: colunas).completo) {
      colunas = _completar(colunas, cabecalho, corpo);
    }
  }
  return _Planilha(
    f.copyWith(
      separador: () => separador,
      temCabecalho: () => cabecalho != null,
      colunas: colunas,
    ),
    linhas,
    tabela,
    largura,
  );
}

/// O que o cabeçalho não disse, procurado dentro das células.
Map<int, CampoCsv> _completar(Map<int, CampoCsv> doTitulo,
    List<String>? cabecalho, List<List<String>> corpo) {
  final doConteudo = colunasDoConteudo(corpo);
  final tem = doTitulo.values.toSet();
  return {
    ...doConteudo.map((i, _) => MapEntry(i, CampoCsv.ignorar)),
    ...doTitulo,
    for (final MapEntry(key: i, value: campo) in doConteudo.entries)
      // Uma coluna que o título já explicou, como "Saldo", não vira valor.
      if (!tem.contains(campo) &&
          (cabecalho == null ||
              i >= cabecalho.length ||
              campoDoTitulo(cabecalho[i]) == null))
        i: campo,
  };
}

final _prontoDaAssinatura = {
  for (final p in modelosProntos) assinaturaDoPronto(p.id): p,
};

/// O arquivo lido com o formato de [m], ou nulo se não é o tipo dele. Com
/// [aForca], a pessoa escolheu o modelo e ele vale assim mesmo.
_Planilha? _montarModelo(String texto, ModeloCsv m,
    {int? maximo, bool aForca = false}) {
  final pronto = _prontoDaAssinatura[m.assinatura];
  if (pronto == null) {
    final pl = _montar(texto, m.formato, maximo: maximo);
    return aForca || pl.assinatura == m.assinatura ? pl : null;
  }
  // Cópia de um pronto: vale pelo título, porque a ordem das colunas ainda não se
  // conhece.
  final pl =
      _montar(texto, m.formato.copyWith(colunas: const {}), maximo: maximo);
  final cabecalho = pl.cabecalho;
  if (cabecalho == null || !pronto.casa(cabecalho)) return aForca ? pl : null;
  final dela = {
    for (final (i, t) in pronto.titulos.keys.indexed)
      t: m.formato.colunas[i] ?? CampoCsv.ignorar,
  };
  return _Planilha(
      pl.formato.copyWith(
          colunas: colunasDosTitulos(
              cabecalho, (t) => dela[normalizar(t)] ?? campoDoTitulo(t))),
      pl.linhas,
      pl.tabela,
      pl.colunas);
}

LeituraCsv lerPlanilha(PedidoCsv p, {void Function(double)? progresso}) {
  final base = p.ajuste;
  var (texto, codificacao) = decodificar(p.bytes, base?.codificacao);

  var origem = OrigemDoModelo.generico;
  String? modeloId;
  _Planilha? planilha;

  if (base != null) {
    planilha = _montar(texto, base);
  } else {
    final achado = _modeloDaPessoa(texto, p);
    if (achado != null) {
      origem = OrigemDoModelo.usuario;
      modeloId = achado.id;
      if (achado.formato.codificacao != null) {
        (texto, codificacao) =
            decodificar(p.bytes, achado.formato.codificacao);
      }
      planilha = _montarModelo(texto, achado, aForca: true)!;
    } else {
      planilha = _montar(texto, const FormatoCsv());
      final cabecalho = planilha.cabecalho;
      final pronto = p.forcado == lerSemModelo || cabecalho == null
          ? null
          : p.forcado == null
              ? modelosProntos.where((m) => m.casa(cabecalho)).firstOrNull
              : modeloPronto(p.forcado);
      if (pronto != null) {
        origem = OrigemDoModelo.pronto;
        modeloId = pronto.id;
        final colunas = pronto.formatoPara(cabecalho!).colunas;
        // Escolhido à mão, um modelo que não serve não pode apagar o que a
        // detecção já tinha entendido.
        if (FormatoCsv(colunas: colunas).completo) {
          planilha = _Planilha(planilha.formato.copyWith(colunas: colunas),
              planilha.linhas, planilha.tabela, planilha.colunas);
        }
      }
    }
  }
  return _interpretar(p, planilha, origem, modeloId, codificacao, progresso);
}

ModeloCsv? _modeloDaPessoa(String texto, PedidoCsv p) {
  if (p.forcado != null) {
    return p.modelos.where((m) => m.id == p.forcado).firstOrNull;
  }
  // Cada um procura a tabela do seu jeito: o que manda pular 3 linhas só casa se
  // o cabeçalho estiver na quarta.
  final casam = [
    for (final m in p.modelos)
      if (m.ativo && _montarModelo(texto, m, maximo: 80) != null) m,
  ]..sort((a, b) {
      if (a.padraoDaConta != b.padraoDaConta) return a.padraoDaConta ? -1 : 1;
      return (b.usadoEm ?? b.criadoEm).compareTo(a.usadoEm ?? a.criadoEm);
    });
  return casam.firstOrNull;
}

/// Dia ou mês primeiro, pelo que há no arquivo: só um dos dois passa de 12.
FormatoDeData _acharFormatoDaData(Iterable<String> celulas) {
  var dia = 0, mes = 0, ano = 0;
  for (final c in celulas) {
    final p = CsvImportService.partesDaData(c);
    if (p == null) continue;
    if (p.anoNaFrente) {
      ano++;
    } else if (p.a > 12) {
      dia++;
    } else if (p.b > 12) {
      mes++;
    }
  }
  if (ano > dia + mes) return FormatoDeData.anoMesDia;
  return mes > dia ? FormatoDeData.mesDiaAno : FormatoDeData.diaMesAno;
}

final _virgulaNoFim = RegExp(r',\d{1,2}\D*$');
final _pontoNoFim = RegExp(r'\.\d{1,2}\D*$');

FormatoDeNumero? _acharFormatoDoNumero(Iterable<String> celulas) {
  var virgula = 0, ponto = 0;
  for (final c in celulas) {
    if (_virgulaNoFim.hasMatch(c)) {
      virgula++;
    } else if (_pontoNoFim.hasMatch(c)) {
      ponto++;
    }
  }
  if (virgula == ponto) return null;
  return virgula > ponto
      ? FormatoDeNumero.brasileiro
      : FormatoDeNumero.americano;
}

class _Rascunho {
  final int numero;
  final DateTime data;
  double valor;
  final List<String> celulas;
  final String descricao;
  final String primeiraDescricao;
  int? tipo;
  _Rascunho(this.numero, this.data, this.valor, this.celulas, this.descricao,
      this.primeiraDescricao);
}

LeituraCsv _interpretar(PedidoCsv p, _Planilha pl, OrigemDoModelo origem,
    String? modeloId, CodificacaoCsv codificacao,
    void Function(double)? progresso) {
  final f = pl.formato;
  final destino = p.destinos[modeloId] ?? p.destino;
  final fatura = ehFatura(destino);
  final cab = pl.tabela.cabecalho;
  final corpo = pl.linhas.length <= pl.tabela.inicio
      ? const <LinhaBruta>[]
      : pl.linhas.sublist(pl.tabela.inicio);

  final posicoes = <CampoCsv, List<int>>{};
  for (final e in f.colunas.entries) {
    (posicoes[e.value] ??= []).add(e.key);
  }
  for (final l in posicoes.values) {
    l.sort();
  }
  int? em(CampoCsv c) => posicoes[c]?.first;
  String campo(List<String> l, int? i) => i == null || i >= l.length ? '' : l[i];

  final iData = em(CampoCsv.data), iValor = em(CampoCsv.valor);
  final iDebito = em(CampoCsv.debito), iCredito = em(CampoCsv.credito);
  final iTipo = em(CampoCsv.tipo);
  final iDescricoes = posicoes[CampoCsv.descricao] ?? const <int>[];

  final comecoDoCorpo = corpo.take(400);
  final formatoDaData = f.data ??
      _acharFormatoDaData(comecoDoCorpo.map((l) => campo(l.celulas, iData)));
  final formatoDoNumero = f.numero ??
      _acharFormatoDoNumero([
        for (final l in comecoDoCorpo)
          for (final i in [iValor, iDebito, iCredito])
            if (i != null) campo(l.celulas, i),
      ]);
  final usado = f.copyWith(
    codificacao: () => codificacao,
    data: () => formatoDaData,
    numero: () => formatoDoNumero,
  );

  final ignoradas = <LinhaIgnorada>[];
  final rascunhos = <_Rascunho>[];
  final ignorarTextos = [
    for (final t in f.ignorarSeContem)
      if (normalizar(t).isNotEmpty) normalizar(t),
  ];
  final colunasDeValor =
      [iValor, if (iValor == null) ...[iDebito, iCredito]].whereType<int>();
  final precisaAte = [
    iData ?? 0,
    // Débito ou crédito vazio no fim da linha some junto com o separador.
    if (colunasDeValor.isNotEmpty) colunasDeValor.reduce(min),
  ].reduce(max);

  /// Débito numa coluna e crédito em outra: a coluna diz o sinal.
  double? valorDe(List<String> l) {
    double? ler(int? i) =>
        CsvImportService.parseValor(campo(l, i), formatoDoNumero);
    if (iValor != null) return ler(iValor);
    final d = ler(iDebito), c = ler(iCredito);
    if (d == null && c == null) return null;
    return (c ?? 0).abs() - (d ?? 0).abs();
  }

  if (f.completo) {
    for (final (n, linha) in corpo.indexed) {
      if (progresso != null && n % 500 == 0) progresso(n / corpo.length * 0.7);
      final l = linha.celulas;
      void fora(MotivoCsv m) =>
          ignoradas.add(LinhaIgnorada(linha.numero, m, l.join(' | ')));

      if (l.any(ehSaldoOuTotal) ||
          cab != null && _mesmaLinha(l, pl.linhas[cab].celulas)) {
        fora(MotivoCsv.saldo);
        continue;
      }
      if (ignorarTextos.isNotEmpty) {
        final t = normalizar(l.join(' '));
        if (ignorarTextos.any(t.contains)) {
          fora(MotivoCsv.texto);
          continue;
        }
      }
      if (l.length <= precisaAte) {
        fora(MotivoCsv.incompleta);
        continue;
      }
      final data =
          CsvImportService.parseData(campo(l, iData), formatoDaData);
      if (data == null) {
        fora(MotivoCsv.data);
        continue;
      }
      final valor = valorDe(l);
      if (valor == null) {
        fora(MotivoCsv.valor);
        continue;
      }
      if (valor == 0) {
        fora(MotivoCsv.zero);
        continue;
      }
      final partes = <String>[];
      for (final i in iDescricoes) {
        final t = campo(l, i);
        if (t.isNotEmpty && !partes.contains(t)) partes.add(t);
      }
      rascunhos.add(_Rascunho(
        linha.numero,
        data,
        valor,
        l,
        partes.isEmpty ? 'Sem descrição' : partes.join(' - '),
        iDescricoes.isEmpty ? '' : campo(l, iDescricoes.first),
      )..tipo = iTipo == null ? null : sinalDoTipo(campo(l, iTipo)));
    }
  }

  // A coluna "D/C" só decide quando o valor veio sem sinal.
  final semSinal = rascunhos.every((r) => r.valor > 0);
  final usaTipo = iValor != null && semSinal;
  final comprasPositivas =
      fatura && comprasVemPositivas(rascunhos.map((r) => r.valor));

  final semRepetir = <String, int>{};
  final linhas = <LinhaCsv>[];
  final mediana = _mediana([for (final r in rascunhos) r.valor.abs()]);

  for (final (n, r) in rascunhos.indexed) {
    if (progresso != null && n % 500 == 0) {
      progresso(0.7 + n / rascunhos.length * 0.3);
    }
    void fora(MotivoCsv m) =>
        ignoradas.add(LinhaIgnorada(r.numero, m, r.celulas.join(' | ')));

    final doArquivo = r.valor;
    if (usaTipo && r.tipo == -1) r.valor = -r.valor;
    if (fatura) {
      final tipo = linhaDaFatura(r.valor, r.descricao,
          comprasPositivas: comprasPositivas);
      if (tipo == LinhaDaFatura.pagamento) {
        fora(MotivoCsv.fatura);
        continue;
      }
      r.valor =
          tipo == LinhaDaFatura.compra ? -r.valor.abs() : r.valor.abs();
    }
    if (f.inverterSinais) r.valor = -r.valor;

    if (naoAconteceu(r.celulas.join(' '), r.valor)) {
      fora(MotivoCsv.naoAconteceu);
      continue;
    }

    final despesa = r.valor < 0;
    final pagouFatura = !fatura && despesa && ehPagamentoDeFatura(r.descricao);
    final natureza = !fatura &&
            (pagouFatura || r.tipo == 0 || ehEntreContas(r.descricao))
        ? NaturezaCsv.transferencia
        : despesa
            ? NaturezaCsv.despesa
            : NaturezaCsv.receita;

    final daLinha = fatura || p.destinosPorNome.isEmpty
        ? null
        : p.destinosPorNome[
                'k:${normalizar(campo(r.celulas, em(CampoCsv.cartao)))}'] ??
            p.destinosPorNome[
                'c:${normalizar(campo(r.celulas, em(CampoCsv.conta)))}'];

    final dia = _dia(r.data);
    final centavos = r.valor.toStringAsFixed(2);
    final chave = [
      daLinha ?? destino,
      dia,
      centavos,
      normalizar(r.descricao),
      campo(r.celulas, em(CampoCsv.identificador)).trim(),
    ].join('|');
    // Duas passagens iguais no mesmo dia são duas: a segunda tem outra marca.
    final vez = semRepetir.update(chave, (v) => v + 1, ifAbsent: () => 0);

    final sub = campo(r.celulas, em(CampoCsv.subcategoria));
    final obs = campo(r.celulas, em(CampoCsv.observacoes));
    linhas.add(LinhaCsv(
      numero: r.numero,
      data: r.data,
      valor: r.valor,
      descricao: r.descricao,
      natureza: natureza,
      pagamentoDeFatura: pagouFatura,
      categoria: _categoria(p, f, r, campo(r.celulas, em(CampoCsv.categoria)),
          despesa: despesa),
      subcategoria: sub.isEmpty ? null : sub,
      efetivacao: em(CampoCsv.efetivacao) == null
          ? null
          : CsvImportService.parseData(
              campo(r.celulas, em(CampoCsv.efetivacao)), formatoDaData),
      tags: [
        for (final t in campo(r.celulas, em(CampoCsv.tags)).split(RegExp('[,;]')))
          if (t.trim().isNotEmpty) t.trim(),
      ],
      observacoes: obs.isEmpty ? null : obs,
      destino: daLinha,
      bruto: fatura ? r.celulas.join(' | ') : '',
      hash: _marca('$chave|$vez'),
      hashAntiga: _marca('$dia|${doArquivo.toStringAsFixed(2)}|'
          '${r.primeiraDescricao.toLowerCase().trim()}'),
      suspeita: r.data.isAfter(p.hoje)
          ? SuspeitaCsv.dataFutura
          : rascunhos.length >= 10 &&
                  r.valor.abs() >= 5000 &&
                  r.valor.abs() > mediana * 30
              ? SuspeitaCsv.valorAlto
              : null,
    ));
  }
  progresso?.call(1);

  return LeituraCsv(
    formato: usado,
    origem: origem,
    modeloId: modeloId,
    destino: destino,
    cabecalho: pl.cabecalho,
    amostra: [for (final l in corpo.take(5)) l.celulas],
    colunas: pl.colunas,
    assinatura: pl.assinatura,
    linhas: linhas,
    ignoradas: ignoradas..sort((a, b) => a.numero.compareTo(b.numero)),
    tudoPositivo: !fatura &&
        iValor != null &&
        !f.inverterSinais &&
        linhas.length >= 5 &&
        linhas.every((l) => l.valor > 0),
  );
}

/// Regra do modelo, coluna do arquivo, o que a pessoa já usou, nome do lugar.
/// Só vale categoria que existe na lista dela.
String _categoria(PedidoCsv p, FormatoCsv f, _Rascunho r, String doArquivo,
    {required bool despesa}) {
  final dela = despesa ? p.categoriasDeDespesa : p.categoriasDeReceita;
  final t = normalizar(r.descricao);
  for (final regra in f.regras) {
    final texto = normalizar(regra.contem);
    final nome = dela[normalizar(regra.categoria)];
    if (texto.isNotEmpty && nome != null && t.contains(texto)) return nome;
  }
  return dela[normalizar(doArquivo)] ??
      p.historico[chaveDoHistorico(r.descricao, despesa: despesa)] ??
      (despesa ? dela[normalizar(categoriaPeloNome(r.descricao) ?? '')] : null) ??
      'Outros';
}

bool _mesmaLinha(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

double _mediana(List<double> v) {
  if (v.isEmpty) return 0;
  v.sort();
  return v[v.length ~/ 2];
}

String _dia(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}'
    '${d.day.toString().padLeft(2, '0')}';

String _marca(String chave) => sha256.convert(utf8.encode(chave)).toString();
