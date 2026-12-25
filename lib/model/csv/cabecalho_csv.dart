// Onde a tabela começa e o que é cada coluna.
//
// Primeiro pelo nome no cabeçalho; sem cabeçalho, pelo que há dentro das células.

import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';
import 'package:spendify/services/csv_import_service.dart';

/// O campo que um título de coluna anuncia, ou nulo se ele não diz nada.
CampoCsv? campoDoTitulo(String titulo) {
  final t = normalizar(titulo);
  if (t.isEmpty) return null;
  bool tem(String p) => RegExp('\\b(?:$p)').hasMatch(t);
  bool eh(String p) => RegExp('^(?:$p)\$').hasMatch(t);

  if (tem('saldo|balance')) return CampoCsv.ignorar;
  if (tem('data|date|dt|dia\$')) {
    return tem('efetiva|contabil|balancete|pagamento|vencimento')
        ? CampoCsv.efetivacao
        : CampoCsv.data;
  }
  final debito = tem('deb|saida'), credito = tem('cred|entrada');
  if (debito && credito || eh('d c|dc|type') || tem('tipo|natureza')) {
    return CampoCsv.tipo;
  }
  if (tem('cartao|card')) {
    return tem('nome') ? CampoCsv.ignorar : CampoCsv.cartao;
  }
  if (debito) return CampoCsv.debito;
  if (credito) return CampoCsv.credito;
  if (tem('valor|vlr|amount|quantia|montante|value') ||
      t.endsWith('amount')) {
    return tem('us|usd|dolar') ? CampoCsv.ignorar : CampoCsv.valor;
  }
  if (tem('subcategoria')) return CampoCsv.subcategoria;
  if (tem('categoria|category')) return CampoCsv.categoria;
  if (tem('descri|histor|lancamento|titulo|title|memo|estabelecimento|detalhe|'
      'favorecido|beneficiario|merchant|transaction type|movimentacao')) {
    return CampoCsv.descricao;
  }
  if (tem('identificador|documento|docto|doc|protocolo|codigo') ||
      eh('id|.* id|id .*')) {
    return CampoCsv.identificador;
  }
  if (tem('tag|etiqueta')) return CampoCsv.tags;
  if (tem('observac|obs|nota|note|comentario')) return CampoCsv.observacoes;
  if (tem('conta|account')) return CampoCsv.conta;
  return null;
}

/// As colunas pelos títulos. Repetido, vale o primeiro; só a descrição junta
/// várias ("Histórico" e "Descrição", como o Inter manda).
Map<int, CampoCsv> colunasDosTitulos(List<String> titulos,
    [CampoCsv? Function(String) campo = campoDoTitulo]) {
  final usados = <CampoCsv>{};
  return {
    for (final (i, t) in titulos.indexed)
      i: switch (campo(t)) {
        null || CampoCsv.ignorar => CampoCsv.ignorar,
        CampoCsv.descricao => CampoCsv.descricao,
        final c => usados.add(c) ? c : CampoCsv.ignorar,
      },
  };
}

bool _serve(Map<int, CampoCsv> colunas) => FormatoCsv(colunas: colunas).completo;

/// Onde está a tabela: a linha do cabeçalho (nula se não há) e a primeira de
/// lançamento, como posições em `linhas`.
typedef Tabela = ({int? cabecalho, int inicio});

const _procuraAte = 40;

/// O cabeçalho vem depois de titular, agência e período em metade dos bancos.
Tabela acharTabela(List<LinhaBruta> linhas,
    {bool? temCabecalho, int? linhasAPular}) {
  if (linhasAPular != null) {
    // A pessoa conta as linhas do arquivo, inclusive as vazias.
    var i = linhas.indexWhere((l) => l.numero > linhasAPular);
    if (i < 0) i = linhas.length;
    return temCabecalho == false
        ? (cabecalho: null, inicio: i)
        : (cabecalho: i, inicio: i + 1);
  }
  if (temCabecalho != false) {
    for (var i = 0; i < linhas.length && i < _procuraAte; i++) {
      if (linhas[i].celulas.length > 1 &&
          _serve(colunasDosTitulos(linhas[i].celulas))) {
        return (cabecalho: i, inicio: i + 1);
      }
    }
  }
  var i = linhas.indexWhere((l) => ehLancamento(l.celulas));
  if (i < 0) i = 0;
  // A linha logo acima, com o mesmo número de colunas, é um cabeçalho que não
  // reconhecemos; dizer isso dá nome às colunas na tela.
  final acima = i > 0 &&
      linhas[i - 1].celulas.length == linhas[i].celulas.length &&
      linhas[i - 1].celulas.length > 2;
  return temCabecalho != false && (acima || temCabecalho == true)
      ? (cabecalho: i > 0 ? i - 1 : 0, inicio: i > 0 ? i : 1)
      : (cabecalho: null, inicio: i);
}

/// Tem uma célula que é data e outra que é dinheiro.
bool ehLancamento(List<String> celulas) =>
    celulas.any((c) => CsvImportService.parseData(c) != null) &&
    celulas.any(_dinheiro);

final _comCentavos = RegExp(r'[.,]\d{2}\D*$');

/// "26,04" é dinheiro; "123456" pode ser o número do documento.
bool _dinheiro(String c) =>
    _comCentavos.hasMatch(c) &&
    CsvImportService.parseData(c) == null &&
    CsvImportService.parseValor(c) != null;

/// As colunas de uma planilha sem cabeçalho.
Map<int, CampoCsv> colunasDoConteudo(List<List<String>> amostra) {
  if (amostra.isEmpty) return const {};
  final n = amostra.map((l) => l.length).reduce((a, b) => a > b ? a : b);
  int quantas(int i, bool Function(String) serve) =>
      amostra.where((l) => i < l.length && serve(l[i])).length;
  // Rodapé e linha de saldo no meio: a maioria basta.
  bool maioria(int i, bool Function(String) serve) =>
      quantas(i, serve) * 10 >= amostra.length * 6;

  final colunas = {for (var i = 0; i < n; i++) i: CampoCsv.ignorar};
  final livres = [...colunas.keys];
  void achar(CampoCsv campo, bool Function(int) serve) {
    final i = livres.where(serve).firstOrNull;
    if (i == null) return;
    colunas[i] = campo;
    livres.remove(i);
  }

  achar(CampoCsv.data,
      (i) => maioria(i, (c) => CsvImportService.parseData(c) != null));
  // A primeira de dinheiro é o valor; a segunda costuma ser o saldo.
  achar(CampoCsv.valor, (i) => maioria(i, _dinheiro));
  achar(CampoCsv.tipo, (i) => maioria(i, (c) => sinalDoTipo(c) != null));

  double letras(int i) =>
      amostra.fold(0.0, (s, l) => s + (i < l.length ? _letras(l[i]) : 0));
  livres.sort((a, b) => letras(b).compareTo(letras(a)));
  achar(CampoCsv.descricao, (i) => letras(i) > 0 && !maioria(i, _dinheiro));
  return colunas;
}

final _letra = RegExp(r'[a-zA-ZÀ-ú]');
int _letras(String s) => _letra.allMatches(s).length;

/// O que a coluna "Tipo" diz do sinal: -1 saiu, 1 entrou, 0 entre contas. Só o
/// texto inteiro vale: "Compra no crédito" não é entrada.
int? sinalDoTipo(String s) => switch (normalizar(s)) {
      'd' || 'debito' || 'deb' || 'saida' || 'despesa' || 'gasto' => -1,
      'c' || 'credito' || 'cred' || 'entrada' || 'receita' => 1,
      'transferencia' => 0,
      _ => s.trim() == '-' ? -1 : s.trim() == '+' ? 1 : null,
    };

/// O separador que faz a tabela aparecer. Contar o sinal mais comum não basta: no
/// extrato com ponto e vírgula, a vírgula dos centavos aparece tanto quanto ele.
String acharSeparador(String texto) {
  var melhor = ';', nota = -1;
  for (final s in separadoresCsv.keys) {
    final linhas = separar(texto, s, maximo: 60);
    if (linhas.isEmpty) continue;
    final t = acharTabela(linhas);
    final titulos = t.cabecalho == null
        ? 0
        : colunasDosTitulos(linhas[t.cabecalho!].celulas)
            .values
            .where((c) => c != CampoCsv.ignorar)
            .length;
    final lancamentos = linhas.where((l) => ehLancamento(l.celulas)).length;
    final colunas =
        linhas.map((l) => l.celulas.length).reduce((a, b) => a > b ? a : b);
    final esta = titulos * 20 + lancamentos * 3 + (colunas > 1 ? colunas : 0);
    if (esta > nota) (melhor, nota) = (s, esta);
  }
  return melhor;
}
