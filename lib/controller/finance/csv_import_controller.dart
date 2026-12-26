// Importar uma planilha: escolher, conferir, importar e, se for o caso, desfazer.
//
// Cada ajuste relê o arquivo inteiro. É o que garante que a prévia mostra
// exatamente o que vai ser gravado, sem um segundo caminho para manter em dia.

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/importacao_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/importacao_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';
import 'package:spendify/model/csv/natureza_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/services/leitor_de_planilha.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:uuid/uuid.dart';

enum EtapaDaImportacao { inicio, lendo, previa, gravando, pronta }

enum EstadoDaLinha { nova, jaExiste, mesFechado }

/// As contas da prévia, feitas uma vez por mudança: a planilha pode ter milhares
/// de linhas e a tela se refaz a cada toque.
class ResumoDaImportacao {
  final int marcadas;
  final int jaExistem;
  final int emMesFechado;
  final int transferencias;
  final int pagamentosDeFatura;
  final int suspeitas;
  final double receitas;
  final double despesas;
  final DateTime? de;
  final DateTime? ate;

  const ResumoDaImportacao({
    this.marcadas = 0,
    this.jaExistem = 0,
    this.emMesFechado = 0,
    this.transferencias = 0,
    this.pagamentosDeFatura = 0,
    this.suspeitas = 0,
    this.receitas = 0,
    this.despesas = 0,
    this.de,
    this.ate,
  });
}

typedef ResultadoDaImportacao = ({
  String lote,
  int importadas,
  int repetidas,
  bool esperando,
});

class CsvImportController extends GetxController {
  final _fin = FinanceRepository();
  final _repo = ImportacaoRepository();
  final _leitor = LeitorDePlanilha();

  final etapa = EtapaDaImportacao.inicio.obs;
  final carregando = false.obs;
  final progresso = 0.0.obs;

  /// O que deu errado, na frase que a pessoa lê. Fica na tela até ela agir.
  final erro = RxnString();

  final nomeArquivo = RxnString();
  Uint8List? _bytes;
  final leitura = Rxn<LeituraCsv>();
  final resumo = const ResumoDaImportacao().obs;
  final resultado = Rxn<ResultadoDaImportacao>();

  /// O formato mexido em "Ajustar leitura". Nulo, vale o que o app entendeu.
  FormatoCsv? _ajuste;
  bool get ajustado => _ajuste != null;

  /// O modelo escolhido em "Trocar".
  String? _forcado;

  /// O modelo que a pessoa mandou usar no próximo arquivo, em "Meus modelos".
  final modeloPedido = RxnString();

  /// O arquivo na mão, para o assistente de modelo não pedir outra vez.
  Uint8List? get bytes => _bytes;

  /// O modelo da pessoa de onde os ajustes partiram.
  String? _modeloDeOrigem;

  final contas = <AccountModel>[].obs;
  final cartoes = <CardModel>[].obs;

  /// `c:id` é conta, `k:id` é cartão. `k:` sem id é uma fatura ainda sem cartão.
  final destino = ''.obs;
  var _destinoEscolhido = false;

  final historico = <ImportacaoCsv>[].obs;

  /// O que já entrou antes, para não importar a mesma coisa duas vezes.
  final _marcas = <String>{};
  final _mesesFechados = <DateTime>{};
  var _categoriasUsadas = const <String, String>{};
  var _categorias = const <TipoDeCategoria, Map<String, String>>{};

  /// As decisões linha a linha, pelo número dela no arquivo.
  final _desmarcadas = <int>{};
  final _reativadas = <int>{};
  final _naturezas = <int, NaturezaCsv>{};

  /// O id do lote nasce aqui e sobrevive a uma queda: tentar de novo com o mesmo
  /// não grava em dobro.
  String? _lote;

  CardModel? get cartao => ehFatura(destino.value)
      ? cartoes.firstWhereOrNull((c) => 'k:${c.id}' == destino.value)
      : null;

  AccountModel? get conta =>
      contas.firstWhereOrNull((c) => 'c:${c.id}' == destino.value);

  /// O limite de importações do mês vem do plano, e nulo quer dizer ilimitado. A
  /// que foi desfeita não conta: ela não trouxe nada.
  bool get limiteAtingido {
    final limite = planoAtual().limiteCsvMes;
    if (limite == null) return false;
    final agora = DateTime.now();
    final inicio = DateTime(agora.year, agora.month);
    return historico
            .where((i) => !i.desfeita && !i.em.isBefore(inicio))
            .length >=
        limite;
  }

  @override
  void onInit() {
    super.onInit();
    unawaited(modelosCsv().carregar());
    carregar();
  }

  @override
  void onClose() {
    _leitor.cancelar();
    super.onClose();
  }

  Future<void>? _carga;

  Future<void> carregar() => _carga = _carregar();

  Future<void> _carregar() async {
    carregando.value = true;
    erro.value = null;
    try {
      final (lidas, lidos, feitas, marcas, fechados) = await (
        _fin.accountsWithBalance(),
        _fin.cards(),
        _repo.historico(),
        _repo.marcas(),
        _repo.mesesFechados(),
      ).wait;
      contas.value = lidas;
      cartoes.value = lidos;
      historico.value = feitas;
      _marcas
        ..clear()
        ..addAll(marcas);
      _mesesFechados
        ..clear()
        ..addAll(fechados);
      if (!_destinoEscolhido) destino.value = _destinoPadrao;
    } catch (e) {
      debugPrint('CsvImportController.carregar: $e');
      // Sem as marcas, tudo pareceria novo.
      erro.value = 'Não foi possível carregar suas contas. Confira a conexão.';
    } finally {
      carregando.value = false;
    }
    await _carregarSugestoes();
  }

  String? _contaDeImportacao;

  /// O que só melhora as sugestões: se faltar, a importação funciona igual.
  Future<void> _carregarSugestoes() async {
    try {
      final categorias = CategoriesRepository();
      final (contasDela, usadas, despesas, receitas) = await (
        AccountsRepository().contas(),
        _repo.categoriasUsadas(),
        categorias.doTipo(TipoDeCategoria.despesa),
        categorias.doTipo(TipoDeCategoria.receita),
      ).wait;
      _contaDeImportacao =
          contasDela.firstWhereOrNull((Account c) => c.padraoDeImportacao)?.id;
      _categoriasUsadas = usadas;
      Map<String, String> porNome(List<Categoria> l) =>
          {for (final c in l) normalizar(c.nome): c.nome};
      _categorias = {
        TipoDeCategoria.despesa: porNome(despesas),
        TipoDeCategoria.receita: porNome(receitas),
      };
      if (!_destinoEscolhido && leitura.value == null) {
        destino.value = _destinoPadrao;
      }
    } catch (e) {
      debugPrint('CsvImportController._carregarSugestoes: $e');
    }
  }

  String get _destinoPadrao {
    final padrao = contas.firstWhereOrNull((c) => c.id == _contaDeImportacao) ??
        contas.firstOrNull;
    if (padrao != null) return 'c:${padrao.id}';
    return cartoes.isEmpty ? '' : 'k:${cartoes.first.id}';
  }

  // ─────────────────────────────────────────────────────── o arquivo

  Future<void> escolherArquivo() async {
    final PlatformFile? arquivo;
    final Uint8List bytes;
    try {
      arquivo = await FilePicker.pickFile(
        dialogTitle: 'Escolha o extrato',
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
      if (arquivo == null) return;
      bytes = await arquivo.readAsBytes();
    } catch (e, pilha) {
      AuditLogger.registrar('importacao',
          ok: false, dados: {'fonte': 'csv', 'motivo': 'formato'});
      AuditLogger.erro(e, pilha);
      debugPrint('CsvImportController.escolherArquivo: $e');
      erro.value = 'Não consegui abrir este arquivo. Tente baixar de novo.';
      return;
    }
    await abrir(arquivo.name, bytes);
  }

  /// Lê um arquivo já em mãos.
  Future<void> abrir(String nome, Uint8List bytes) async {
    _esquecerArquivo();
    _forcado = modeloPedido.value;
    if (pareceBinario(bytes)) {
      AuditLogger.registrar('importacao',
          ok: false, dados: {'fonte': 'csv', 'motivo': 'formato'});
      erro.value = 'Este arquivo não é CSV. Se for uma planilha do Excel, abra e '
          'use "Salvar como" > CSV.';
      return;
    }
    nomeArquivo.value = nome;
    _bytes = bytes;
    etapa.value = EtapaDaImportacao.lendo;
    // Quem escolhe o arquivo depressa chega antes das contas e das marcas.
    await _carga;
    if (!identical(_bytes, bytes)) return;
    if (erro.value != null) {
      etapa.value = EtapaDaImportacao.inicio;
      return;
    }

    // "fatura-cartao-1234.csv" já diz de qual cartão é.
    final citado = cartaoPeloFinal(nome.replaceAll('_', ' '), cartoes);
    if (citado != null) {
      destino.value = 'k:${citado.id}';
      _destinoEscolhido = true;
    }

    final relogio = Stopwatch()..start();
    await _ler();
    final l = leitura.value;
    if (l != null && identical(_bytes, bytes)) {
      _registrarLeitura(l, relogio.elapsedMilliseconds);
    }
  }

  void cancelarLeitura() {
    _leitor.cancelar();
    AuditLogger.registrar('importacao',
        ok: false, dados: {'fonte': 'csv', 'motivo': 'cancelado'});
    // Cancelar um ajuste volta à prévia de antes; cancelar a primeira leitura
    // volta ao começo.
    if (leitura.value == null) {
      recomecar();
    } else {
      etapa.value = EtapaDaImportacao.previa;
    }
  }

  PedidoCsv _pedido(Uint8List bytes) => PedidoCsv(
        bytes: bytes,
        hoje: DateTime.now(),
        ajuste: _ajuste,
        modelos: modelosCsv().modelos,
        forcado: _forcado,
        destino: destino.value,
        destinos: _destinoEscolhido ? const {} : _destinosPorModelo(),
        destinosPorNome: {
          for (final c in contas) 'c:${normalizar(c.name)}': 'c:${c.id}',
          for (final c in cartoes) ...{
            'k:${normalizar(c.name)}': 'k:${c.id}',
            if (c.last4 != null) 'k:${c.last4}': 'k:${c.id}',
          },
        },
        historico: _categoriasUsadas,
        categoriasDeDespesa: _categorias[TipoDeCategoria.despesa] ?? const {},
        categoriasDeReceita: _categorias[TipoDeCategoria.receita] ?? const {},
      );

  /// Para onde cada modelo aponta: o que a pessoa guardou nele ou a conta do
  /// mesmo banco.
  Map<String, String> _destinosPorModelo() {
    bool doBanco(String banco, String? imagem, String nome) =>
        (BankCatalog.porId(imagem) ?? BankCatalog.porNome(nome))?.id == banco;
    return {
      for (final m in modelosCsv().modelos)
        if (contas.any((c) => c.id == m.contaId))
          m.id: 'c:${m.contaId}'
        else if (cartoes.any((c) => c.id == m.cartaoId))
          m.id: 'k:${m.cartaoId}',
      for (final p in modelosProntos)
        if (p.cartao)
          p.id: 'k:${(cartoes.firstWhereOrNull(
                (c) => doBanco(p.bancoId, c.imageId, c.name),
              ) ?? (cartoes.length == 1 ? cartoes.first : null))?.id ?? ''}'
        else if (contas.firstWhereOrNull(
                (c) => doBanco(p.bancoId, c.imageId, c.name))
            case final c?)
          p.id: 'c:${c.id}',
    };
  }

  Future<void> _ler() async {
    final bytes = _bytes;
    if (bytes == null) return;
    erro.value = null;
    progresso.value = 0;
    etapa.value = EtapaDaImportacao.lendo;
    try {
      final lida =
          await _leitor.ler(_pedido(bytes), progresso: (p) => progresso.value = p);
      if (lida == null || !identical(_bytes, bytes)) return;
      leitura.value = lida;
      destino.value = lida.destino;
      _resumir();
      etapa.value = EtapaDaImportacao.previa;
    } catch (e, pilha) {
      AuditLogger.registrar('importacao',
          ok: false, dados: {'fonte': 'csv', 'motivo': 'formato'});
      AuditLogger.erro(e, pilha);
      debugPrint('CsvImportController._ler: $e');
      if (leitura.value == null) {
        recomecar();
      } else {
        etapa.value = EtapaDaImportacao.previa;
      }
      erro.value = 'Não consegui ler esta planilha.';
    }
  }

  /// Só contagens: nem o nome do arquivo, nem o banco, nem o texto de uma linha
  /// saem daqui.
  void _registrarLeitura(LeituraCsv l, int ms) {
    final data = l.quantas(MotivoCsv.data);
    final valor = l.quantas(MotivoCsv.valor);
    final erros = data + valor + l.quantas(MotivoCsv.incompleta);
    AuditLogger.registrar('importacao', ok: l.entendida, ms: ms, dados: {
      'fonte': 'csv',
      'modelo': l.origem.name,
      'linhas': l.linhas.length + l.ignoradas.length,
      'linhas_com_erro': erros,
      'erros_data': data,
      'erros_valor': valor,
      'ignoradas_repetidas': resumo.value.jaExistem,
      'ignoradas_nao_financeiras': l.ignoradas.length - erros,
      if (!l.entendida) 'motivo': 'formato',
    });
  }

  // ─────────────────────────────────────────────────────── o modelo

  String get nomeDoModelo {
    final l = leitura.value;
    if (l == null) return '';
    if (ajustado) return 'Ajustado por você';
    return switch (l.origem) {
      OrigemDoModelo.usuario =>
        modelosCsv().porId(l.modeloId)?.nome ?? 'Meu modelo',
      OrigemDoModelo.pronto => modeloPronto(l.modeloId)?.nome ?? '',
      OrigemDoModelo.generico => 'Leitura automática',
    };
  }

  /// O banco do modelo pronto que reconheceu o arquivo.
  String? get bancoDoModelo => ajustado || leitura.value == null
      ? null
      : modeloPronto(leitura.value!.modeloId)?.bancoId;

  /// Usa o modelo no arquivo aberto ou, sem arquivo, no próximo.
  Future<void> usarModelo(String id) async {
    if (_bytes == null || resultado.value != null) {
      recomecar();
      modeloPedido.value = id;
    } else {
      await trocarModelo(id);
    }
  }

  /// O id de um modelo da pessoa, de um pronto ou [lerSemModelo].
  Future<void> trocarModelo(String id) {
    _forcado = id;
    _ajuste = null;
    _modeloDeOrigem = null;
    return _ler();
  }

  /// O formato em uso, com as colunas resolvidas. O resto só fica fixo se a
  /// pessoa, ou o modelo dela, fixou.
  FormatoCsv get formatoAtual {
    final l = leitura.value;
    if (l == null) return const FormatoCsv();
    final fixo = _ajuste ??
        (l.origem == OrigemDoModelo.usuario
            ? modelosCsv().porId(l.modeloId)?.formato
            : null) ??
        const FormatoCsv();
    return formatoResolvido(fixo, l);
  }

  Future<void> ajustar(FormatoCsv formato) {
    if (!ajustado && leitura.value?.origem == OrigemDoModelo.usuario) {
      _modeloDeOrigem = leitura.value!.modeloId;
    }
    _ajuste = formato;
    return _ler();
  }

  Future<void> escolherColuna(int indice, CampoCsv campo) =>
      ajustar(formatoAtual.comColuna(indice, campo));

  Future<void> desfazerAjustes() {
    _ajuste = null;
    _modeloDeOrigem = null;
    return _ler();
  }

  Future<void> escolherDestino(String novo) {
    destino.value = novo;
    _destinoEscolhido = true;
    return _ler();
  }

  /// Vale perguntar se quer guardar: o formato foi ajustado, ou ninguém o
  /// conhecia.
  bool get podeGuardarModelo {
    final l = leitura.value;
    return l != null &&
        l.entendida &&
        !_guardou.value &&
        (ajustado || l.origem == OrigemDoModelo.generico);
  }

  final _guardou = false.obs;

  /// O modelo da pessoa que os ajustes mudaram, se foi de um que ela partiu.
  ModeloCsv? get modeloAjustado => modelosCsv().porId(_modeloDeOrigem);

  String get nomeSugerido {
    final onde = cartao?.name ?? conta?.name;
    final nome = onde == null ? 'Meu extrato' : 'Extrato $onde';
    return nomeLivre(
        nome.length > tamanhoDoNome ? nome.substring(0, tamanhoDoNome) : nome,
        modelosCsv().modelos);
  }

  /// Guarda o formato em uso. Devolve o que impede, ou nulo quando guardou.
  Future<String?> guardarModelo(String nome) async {
    final l = leitura.value;
    if (l == null) return 'Escolha uma planilha antes.';
    final m = ModeloCsv.novo(
      nome: nome,
      assinatura: l.assinatura,
      formato: formatoAtual,
      contaId: conta?.id,
      cartaoId: cartao?.id,
    );
    final problema = await modelosCsv().salvar(m);
    if (problema == null) {
      _guardou.value = true;
      // Quem guardou depois de importar acabou de usar.
      if (resultado.value != null) await modelosCsv().usou(m.id, l);
    }
    return problema;
  }

  /// Os ajustes passam a valer no modelo de onde partiram.
  Future<String?> atualizarModelo() async {
    final m = modeloAjustado, l = leitura.value;
    if (m == null || l == null) return 'Este modelo não existe mais.';
    final problema = await modelosCsv()
        .salvar(m.copyWith(formato: formatoAtual, assinatura: l.assinatura));
    if (problema == null) _guardou.value = true;
    return problema;
  }

  // ─────────────────────────────────────────────────────── as linhas

  EstadoDaLinha estado(LinhaCsv l) =>
      _mesesFechados.contains(DateTime(l.data.year, l.data.month))
          ? EstadoDaLinha.mesFechado
          : _marcas.contains(l.hash) || _marcas.contains(l.hashAntiga)
              ? EstadoDaLinha.jaExiste
              : EstadoDaLinha.nova;

  bool marcada(LinhaCsv l) => switch (estado(l)) {
        EstadoDaLinha.nova => !_desmarcadas.contains(l.numero),
        EstadoDaLinha.jaExiste => _reativadas.contains(l.numero),
        EstadoDaLinha.mesFechado => false,
      };

  void marcar(LinhaCsv l, bool sim) {
    switch (estado(l)) {
      case EstadoDaLinha.nova:
        sim ? _desmarcadas.remove(l.numero) : _desmarcadas.add(l.numero);
      case EstadoDaLinha.jaExiste:
        sim ? _reativadas.add(l.numero) : _reativadas.remove(l.numero);
      case EstadoDaLinha.mesFechado:
        return;
    }
    _resumir();
  }

  NaturezaCsv natureza(LinhaCsv l) => _naturezas[l.numero] ?? l.natureza;

  /// Compra no cartão não é transferência: o banco nem aceitaria.
  bool podeSerTransferencia(LinhaCsv l) => !ehFatura(l.destino ?? destino.value);

  void contarComo(LinhaCsv l, {required bool transferencia}) {
    _naturezas[l.numero] = transferencia
        ? NaturezaCsv.transferencia
        : l.valor < 0
            ? NaturezaCsv.despesa
            : NaturezaCsv.receita;
    _resumir();
  }

  void _resumir() {
    // O que se escolheu mudou: não é mais a mesma tentativa.
    _lote = null;
    final linhas = leitura.value?.linhas ?? const <LinhaCsv>[];
    var marcadas = 0, existem = 0, fechado = 0, transferencias = 0;
    var faturas = 0, suspeitas = 0;
    var receitas = 0.0, despesas = 0.0;
    DateTime? de, ate;
    for (final l in linhas) {
      switch (estado(l)) {
        case EstadoDaLinha.jaExiste:
          existem++;
        case EstadoDaLinha.mesFechado:
          fechado++;
        case EstadoDaLinha.nova:
      }
      if (de == null || l.data.isBefore(de)) de = l.data;
      if (ate == null || l.data.isAfter(ate)) ate = l.data;
      if (!marcada(l)) continue;
      marcadas++;
      if (l.suspeita != null) suspeitas++;
      switch (natureza(l)) {
        case NaturezaCsv.transferencia:
          transferencias++;
          if (l.pagamentoDeFatura) faturas++;
        case NaturezaCsv.receita:
          receitas += l.valor.abs();
        case NaturezaCsv.despesa:
          despesas += l.valor.abs();
      }
    }
    resumo.value = ResumoDaImportacao(
      marcadas: marcadas,
      jaExistem: existem,
      emMesFechado: fechado,
      transferencias: transferencias,
      pagamentosDeFatura: faturas,
      suspeitas: suspeitas,
      receitas: receitas,
      despesas: despesas,
      de: de,
      ate: ate,
    );
  }

  // ─────────────────────────────────────────────────────── importar

  /// Por que ainda não dá para importar, ou nulo.
  String? get impedimento {
    final l = leitura.value;
    if (l == null) return 'Escolha uma planilha.';
    if (!l.entendida) return 'Diga qual coluna é a data e qual é o valor.';
    if (limiteAtingido) return 'O limite de importações do mês já foi usado.';
    if (destino.value == 'k:') {
      return cartoes.isEmpty
          ? 'Isto é uma fatura. Cadastre o cartão antes de importar.'
          : 'Escolha de qual cartão é esta fatura.';
    }
    if (resumo.value.marcadas > 10000) {
      return 'São mais de 10 mil lançamentos. Divida o arquivo em partes.';
    }
    return null;
  }

  Future<void> importar() => audited('importar_csv', () async {
        final uid = supabaseC.auth.currentUser?.id;
        final l = leitura.value;
        if (uid == null || l == null || impedimento != null) return;
        final escolhidas = l.linhas.where(marcada).toList();
        if (escolhidas.isEmpty) return;

        erro.value = null;
        etapa.value = EtapaDaImportacao.gravando;
        final lote = _lote ??= const Uuid().v4();
        final relogio = Stopwatch()..start();
        final esperando =
            !l.formato.efetivada || escolhidas.any((x) => !_podeEfetivar(x));
        // As que já existem e ficaram desmarcadas nem saem do aparelho.
        final deFora = l.linhas
            .where((x) =>
                estado(x) == EstadoDaLinha.jaExiste && !marcada(x))
            .length;
        try {
          final r = await TransactionRepository(_fin)
              .importarPlanilha(
                id: lote,
                arquivo: nomeArquivo.value ?? 'Planilha',
                modelo: nomeDoModelo,
                linhas: [
                  for (final x in escolhidas)
                    (t: _comoMovimentacao(uid, x), marcas: _marcasDe(x)),
                ],
                deFora: deFora,
              )
              .timeout(const Duration(seconds: 90));
          _marcas.addAll([for (final x in escolhidas) x.hash]);
          _lote = null;
          AuditLogger.registrar('importacao',
              ok: true,
              ms: relogio.elapsedMilliseconds,
              dados: {
                'fonte': 'csv',
                'modelo': l.origem.name,
                'linhas': l.linhas.length + l.ignoradas.length,
                'processadas': r.importadas,
                'ignoradas_repetidas': r.repetidas,
              });
          resultado.value = (
            lote: lote,
            importadas: r.importadas,
            repetidas: r.repetidas,
            esperando: esperando,
          );
          etapa.value = EtapaDaImportacao.pronta;
          if (!ajustado && l.origem == OrigemDoModelo.usuario) {
            unawaited(modelosCsv().usou(l.modeloId!, l));
          }
          unawaited(_relerHistorico());
        } catch (e) {
          AuditLogger.marcarFalha(e);
          debugPrint('CsvImportController.importar: $e');
          erro.value = _explicar(e);
          etapa.value = EtapaDaImportacao.previa;
        }
      });

  Map<String, dynamic> _marcasDe(LinhaCsv l) => {
        'marca': l.hash,
        'marca_antiga': l.hashAntiga,
        if (estado(l) == EstadoDaLinha.jaExiste) 'forcar': true,
      };

  /// `c:id` ou `k:id` de cada linha. A fatura traz também os cartões adicionais,
  /// cada um com o final dele na linha.
  String _destinoDe(LinhaCsv l) {
    if (cartao != null) {
      final adicional = cartaoPeloFinal(l.bruto, cartoes);
      if (adicional != null) return 'k:${adicional.id}';
    }
    return l.destino ?? destino.value;
  }

  /// Já valendo, só o que tem de onde sair e já aconteceu.
  bool _podeEfetivar(LinhaCsv l) =>
      _destinoDe(l).length > 2 && l.suspeita != SuspeitaCsv.dataFutura;

  TransactionModel _comoMovimentacao(String uid, LinhaCsv l) {
    final onde = _destinoDe(l);
    final id = onde.length > 2 ? onde.substring(2) : null;
    final noCartao = ehFatura(onde);
    final transferencia =
        natureza(l) == NaturezaCsv.transferencia && !noCartao;
    final efetivada = leitura.value!.formato.efetivada && _podeEfetivar(l);
    return TransactionModel(
      userId: uid,
      amount: l.valor.abs(),
      description: l.descricao,
      type: transferencia
          ? 'transfer'
          : l.valor < 0
              ? 'expense'
              : 'income',
      category: transferencia ? 'Transferência' : l.categoria,
      subcategory: transferencia ? null : l.subcategoria,
      date: l.data,
      // Uma perna só: do extrato sabe-se de onde saiu, não para onde foi.
      transferGroupId: transferencia ? const Uuid().v4() : null,
      flow: transferencia ? (l.valor < 0 ? 'out' : 'in') : null,
      accountId: noCartao ? null : id,
      cardId: noCartao ? id : null,
      paymentMethod: id == null
          ? null
          : transferencia
              ? 'transfer'
              : noCartao
                  ? 'credit'
                  : 'debit',
      notes: l.observacoes,
      tags: l.tags,
      source: 'csv',
      confirmationStatus: efetivada ? 'confirmed' : 'pending',
      settledDate: efetivada ? l.efetivacao ?? l.data : null,
    );
  }

  static String _explicar(Object e) => switch (e) {
        // O recado do próprio banco: mês fechado, conta que não existe mais.
        PostgrestException(code: 'P0001' || '42501', :final message)
            when !message.contains(' for ') =>
          message,
        PostgrestException(code: '23514', :final message)
            when !message.contains('check constraint') =>
          message,
        PostgrestException(code: 'PGRST202') =>
          'A importação ainda não foi liberada no servidor. Nada foi gravado.',
        SocketException() || TimeoutException() =>
          'A conexão caiu. Toque em Importar de novo: nada entra repetido.',
        _ => 'Não deu para importar. Toque em Importar de novo: nada entra '
            'repetido.',
      };

  // ─────────────────────────────────────────────────────── desfazer

  final desfazendo = RxnString();

  /// Tira tudo que a importação trouxe. Devolve o que deu errado, ou nulo.
  Future<String?> desfazer(String lote) async {
    if (desfazendo.value != null) return null;
    desfazendo.value = lote;
    try {
      await _repo.desfazer(lote).timeout(const Duration(seconds: 60));
      if (resultado.value?.lote == lote) recomecar();
      // As marcas do lote saíram: a mesma planilha volta a ser nova.
      await carregar();
      return null;
    } catch (e) {
      debugPrint('CsvImportController.desfazer: $e');
      final motivo = _explicar(e);
      return motivo.contains('Importar')
          ? 'Não deu para desfazer. Confira a conexão e tente de novo.'
          : motivo;
    } finally {
      desfazendo.value = null;
    }
  }

  Future<void> _relerHistorico() async {
    try {
      historico.value = await _repo.historico();
    } catch (e) {
      debugPrint('CsvImportController._relerHistorico: $e');
    }
  }

  void _esquecerArquivo() {
    _leitor.cancelar();
    _bytes = null;
    _ajuste = null;
    _forcado = null;
    _modeloDeOrigem = null;
    _guardou.value = false;
    _lote = null;
    _desmarcadas.clear();
    _reativadas.clear();
    _naturezas.clear();
    _destinoEscolhido = false;
    destino.value = _destinoPadrao;
    nomeArquivo.value = null;
    leitura.value = null;
    resultado.value = null;
    resumo.value = const ResumoDaImportacao();
    erro.value = null;
  }

  /// De volta ao "Escolher arquivo".
  void recomecar() {
    _esquecerArquivo();
    modeloPedido.value = null;
    etapa.value = EtapaDaImportacao.inicio;
  }
}
