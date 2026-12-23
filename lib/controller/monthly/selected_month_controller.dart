// Fonte única de verdade do mês selecionado.
//
// O cabeçalho só lê e escreve `mesSelecionado` aqui; o gráfico, o resumo e a
// lista de transações leem o mesmo controlador. Trocar o mês num lugar só é
// impossível por construção: quem muda o mês chama `irPara`, e todo mundo
// reage ao mesmo `Rx`.
//
// GetX porque é o que o projeto inteiro já usa (controller por feature).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:spendify/model/monthly/daily_spots.dart';
import 'package:spendify/data/repositories/monthly_ledger_repository.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/leitura_adiantada.dart';
import 'package:spendify/services/mudancas.dart';

/// Um ponto da linha de saldo: a transação e o saldo logo depois dela.
class SelectedMonthController extends GetxController with LeDoBanco {
  /// Sem fonte explicita, usa o ledger real. A entrada de demonstracao
  /// injeta o mock.
  SelectedMonthController({MonthlySource? fonte})
      : _fonte = fonte ?? MonthlyLedgerRepository();

  final MonthlySource _fonte;

  @visibleForTesting
  MonthlySource get fonte => _fonte;

  // ── Estado ───────────────────────────────────────────────────────────────

  final Rx<DateTime> mesSelecionado = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  ).obs;

  /// O mês da última seta tocada. A barra mostra este: ela responde no quadro do
  /// toque, e os números do mês vêm no seguinte.
  late final Rx<DateTime> mesPedido = mesSelecionado.value.obs;

  @override
  final RxBool carregando = false.obs;
  final RxList<Transaction> transacoes = <Transaction>[].obs;
  final RxList<PontoDoEixo> pontos = <PontoDoEixo>[].obs;

  /// O trecho tracejado do futuro, quando há lançamento previsto. Vazio
  /// quando não há nada prometido.
  final RxList<FlSpot> pontosPrevistos = <FlSpot>[].obs;

  final RxDouble saldoInicial = 0.0.obs;
  final RxDouble saldoFinal = 0.0.obs;
  final RxDouble previsto = 0.0.obs;

  /// Totais do mês para o bloco de resumo da home.
  final RxDouble receitasDoMes = 0.0.obs;
  final RxDouble despesasDoMes = 0.0.obs;

  /// Dia destacado por um toque no gráfico. A lista rola até ele e o
  /// pinta por alguns instantes.
  final RxnString destacada = RxnString();

  /// Cresce quando chega outro mês. O AnimatedSwitcher usa como chave para
  /// animar a troca mesmo quando os números coincidem; no mesmo mês, o que
  /// mudou conta do valor antigo ao novo.
  final RxInt geracao = 0.obs;
  DateTime? _mesNaTela;
  DateTime? _hojeNaTela;

  /// Cresce quando alguém pede para reler o mês que já estava lido. Contas e
  /// Cartões releem junto.
  final RxInt cargas = 0.obs;
  DateTime? _mesLido;

  // ── Limites de navegação ─────────────────────────────────────────────────

  DateTime get primeiroMes => _fonte.primeiroMes;
  DateTime get ultimoMes => _fonte.ultimoMes;

  bool get podeVoltar => mesPedido.value.isAfter(primeiroMes);
  bool get podeAvancar => mesPedido.value.isBefore(ultimoMes);

  // ── Ciclo de vida ────────────────────────────────────────────────────────

  @override
  void onInit() {
    super.onInit();
    // O controlador é um só e vive enquanto o app vive: os ouvintes também.
    Mudancas.instancia.aoMudar(_recalcular);
    ever(geracao, (_) => _adiantarDaquiAPouco());
    carregar();
  }

  Timer? _adiantar;

  /// Com o mês na tela e o dedo parado, os vizinhos são lidos; depois deles, as
  /// telas mais usadas.
  void _adiantarDaquiAPouco() {
    _adiantar?.cancel();
    if (CacheDeLeitura.atual == null) return;
    _adiantar = Timer(LeituraAdiantada.espera, () async {
      final mes = mesSelecionado.value;
      await LeituraAdiantada.vizinhosDe(
        mes,
        ler: _fonte.carregar,
        cabe: (m) => !m.isBefore(primeiroMes) && !m.isAfter(ultimoMes),
        aindaVale: () => mes == mesSelecionado.value,
      );
      await LeituraAdiantada.telas();
    });
  }

  // ── Ações ────────────────────────────────────────────────────────────────

  void voltarUmMes() => _pedir(-1);

  void avancarUmMes() => _pedir(1);

  bool _aCaminho = false;

  /// Vários toques antes do quadro sair são uma troca só: a do último.
  void _pedir(int passo) {
    if (passo < 0 ? !podeVoltar : !podeAvancar) return;
    final de = mesPedido.value;
    mesPedido.value = DateTime(de.year, de.month + passo);
    if (_aCaminho) return;
    _aCaminho = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _aCaminho = false;
        irPara(mesPedido.value);
      })
      ..scheduleFrame();
  }

  /// Único caminho para trocar de mês. Normaliza para o primeiro dia e
  /// respeita os limites.
  void irPara(DateTime mes) {
    var alvo = DateTime(mes.year, mes.month);
    if (alvo.isBefore(primeiroMes)) alvo = primeiroMes;
    if (alvo.isAfter(ultimoMes)) alvo = ultimoMes;
    mesPedido.value = alvo;
    if (alvo == mesSelecionado.value) return;
    mesSelecionado.value = alvo;
    destacada.value = null;
    // O mês que já foi lido aparece neste mesmo quadro; a leitura só confere.
    if (_recalcular()) jaMostra();
    audited('trocar_de_mes', carregar);
  }

  void destacar(String? id) => destacada.value = id;

  // ── Carga e cálculo ──────────────────────────────────────────────────────

  @override
  DateTime get assunto => mesSelecionado.value;

  /// Esquece tudo ao sair da conta: este controlador sobrevive ao logout, e
  /// quem entrar depois não pode ver os números de quem saiu.
  @override
  void limpar() {
    super.limpar();
    _adiantar?.cancel();
    LeituraAdiantada.esquecer();
    if (_fonte case final MesRecalculavel fonte) fonte.esquecer();
    _mesNaTela = null;
    transacoes.clear();
    pontos.clear();
    pontosPrevistos.clear();
    saldoInicial.value = 0;
    saldoFinal.value = 0;
    previsto.value = 0;
    receitasDoMes.value = 0;
    despesasDoMes.value = 0;
    destacada.value = null;
    carregando.value = false;
  }

  @override
  Future<Mostrar> ler() async {
    final mes = mesSelecionado.value;
    final carregado = await _fonte.carregar(mes);
    return () {
      final deNovo = mes == _mesLido && !LeituraDeTela.silenciosa;
      _mesLido = mes;
      _aplicar(mes, carregado);
      if (deNovo) cargas.value++;
    };
  }

  /// O cliente mudou um lançamento, ou voltou a um mês já lido: ele se refaz no
  /// mesmo quadro, com o que está em memória. Falso quando não está.
  bool _recalcular() {
    if (_fonte case final MesRecalculavel fonte) {
      final mes = mesSelecionado.value;
      final refeito = fonte.recalcular(mes);
      if (refeito == null) return false;
      _aplicar(mes, refeito);
      return true;
    }
    return false;
  }

  /// A linha inteira de um lançamento que alguma tela do mês mostra, para os
  /// detalhes abrirem com ela.
  Linha? linhaDe(String id) => switch (_fonte) {
        final MesRecalculavel fonte => fonte.linhaDe(id),
        _ => null,
      };

  void _aplicar(DateTime mes, MesCarregado carregado) {
    final lista = carregado.transacoes.toList()
      ..sort((a, b) => a.data.compareTo(b.data));
    final inicial = carregado.saldoInicial;
    final agora = DateTime.now();

    // Reler e achar tudo igual não redesenha nada.
    final hoje = DateTime(agora.year, agora.month, agora.day);
    if (mes == _mesNaTela &&
        hoje == _hojeNaTela &&
        inicial == saldoInicial.value &&
        listEquals(lista, transacoes)) {
      return;
    }
    _hojeNaTela = hoje;

    // Linha do gráfico: um ponto por dia com movimentação, somando o dia.
    // A regra mora numa função pura, testada em test/daily_spots_test.dart.
    // A curva toca só nas datas marcadas no eixo. `hoje` entra explícito
    // para a regra ficar testável.
    final novosPontos = buildPoints(lista, inicial, mes, agora);
    final novosPrevistos = buildPrevistoSpots(lista, inicial, mes, agora);

    // Saldo final = saldo do último ponto desenhado. Mês sem movimentação
    // nenhuma fecha com o que abriu.
    final corrente =
        novosPontos.isEmpty ? inicial : novosPontos.last.saldo;

    // Previsto = saldo final + o que ainda vai mexer em conta neste mês.
    final somaPendentes = lista
        .where((t) => t.pendente && t.afetaSaldoDeConta)
        .fold<double>(0, (acc, t) => acc + t.valor);

    // Receitas e despesas do mês, para o bloco de resumo da home. Transferência
    // fica de fora dos dois: ela só move dinheiro de lugar.
    final entradas = lista
        .where((t) => !t.pendente && t.valor > 0 && !t.ehTransferencia)
        .fold<double>(0, (acc, t) => acc + t.valor);
    final saidas = lista
        .where((t) => !t.pendente && t.valor < 0 && !t.ehTransferencia)
        .fold<double>(0, (acc, t) => acc + t.valor.abs());

    transacoes.assignAll(lista);
    pontos.assignAll(novosPontos);
    pontosPrevistos.assignAll(novosPrevistos);
    saldoInicial.value = inicial;
    saldoFinal.value = corrente;
    previsto.value = corrente + somaPendentes;
    receitasDoMes.value = entradas;
    despesasDoMes.value = saidas;
    if (mes != _mesNaTela) {
      _mesNaTela = mes;
      geracao.value++;
    }
  }

  /// Transações agrupadas por dia, do mais recente para o mais antigo, com as
  /// de cada dia também em ordem decrescente de horário.
  List<MapEntry<DateTime, List<Transaction>>> get porDia {
    final mapa = <DateTime, List<Transaction>>{};
    for (final t in transacoes) {
      final dia = DateTime(t.data.year, t.data.month, t.data.day);
      mapa.putIfAbsent(dia, () => []).add(t);
    }
    final chaves = mapa.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in chaves)
        MapEntry(d, mapa[d]!..sort((a, b) => b.data.compareTo(a.data))),
    ];
  }
}
