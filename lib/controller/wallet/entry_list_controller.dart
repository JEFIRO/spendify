// O estado da tela de Receitas (e de Despesas: é a mesma tela).
//
// O mês NÃO mora aqui. Quem manda é o SelectedMonthController, o mesmo da
// tela inicial: esta lista o escuta e, quando o cliente troca o mês aqui,
// escreve lá. Assim trocar o mês num lugar troca nos dois, sem sincronismo
// manual e sem duas verdades.

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/forecast.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/services/mudancas.dart';

class EntryListController extends GetxController with LeDoBanco {
  EntryListController({
    required this.tipo,
    TransactionRepository? repo,
    FinanceRepository? fin,
    SelectedMonthController? mes,
  })  : _repo = repo ?? TransactionRepository(),
        _fin = fin ?? FinanceRepository(),
        _mes = mes ??
            (Get.isRegistered<SelectedMonthController>()
                ? Get.find<SelectedMonthController>()
                : Get.put(SelectedMonthController()));

  final TransactionType tipo;
  final TransactionRepository _repo;
  final FinanceRepository _fin;
  final SelectedMonthController _mes;

  /// Chaves das preferências de vencidas.
  static const chaveSempreVencidas = 'sempre_listar_vencidas';
  static const chaveBannerVencidas = 'banner_vencidas_oculto';

  @override
  final carregando = true.obs;
  final linhas = <TransactionModel>[].obs;

  /// As fixas que ainda não viraram linha no banco. Só para mostrar: não dá
  /// para efetivar, editar nem excluir o que ainda não existe.
  final previstas = <LancamentoPrevisto>[].obs;

  /// As que vieram de antes do mês exibido. Separadas porque é delas que o
  /// banner fala, e porque a data delas se escreve com o mês junto.
  final deOutrosMeses = <String>{}.obs;

  final sempreVencidas = true.obs;
  final bannerOculto = false.obs;

  final busca = ''.obs;
  final filtroCategoria = RxnString();
  final filtroSubcategoria = RxnString();

  DateTime get mesSelecionado => _mes.mesSelecionado.value;
  SelectedMonthController get mes => _mes;

  late final List<Worker> _ouvintes;

  @override
  void onInit() {
    super.onInit();
    _lerPreferencias();
    _ouvintes = [
      // Trocar o mês em qualquer tela recarrega esta lista.
      ever(_mes.mesSelecionado, (_) => carregar()),
      // Uma ação do cliente, aqui ou noutra tela, aparece sem esperar a rede.
      Mudancas.instancia.aoMudar(_refazer, telaAberta: true),
    ];
  }

  /// O mês vive mais que esta tela: sem soltar, a lista fechada continuaria
  /// buscando o banco a cada troca de mês.
  @override
  void onClose() {
    for (final o in _ouvintes) {
      o.dispose();
    }
    super.onClose();
  }

  /// A aba desta lista veio para a frente.
  void aFrente() => Mudancas.instancia.aFrente(_refazer);

  Future<void> _lerPreferencias() async {
    final prefs = await SharedPreferences.getInstance();
    sempreVencidas.value = prefs.getBool(chaveSempreVencidas) ?? true;
    bannerOculto.value = prefs.getBool(chaveBannerVencidas) ?? false;
    await carregar();
  }

  Future<void> definirSempreVencidas(bool valor) async {
    sempreVencidas.value = valor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chaveSempreVencidas, valor);
    await carregar();
  }

  Future<void> esconderBanner() async {
    bannerOculto.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chaveBannerVencidas, true);
  }

  // ── Carga ────────────────────────────────────────────────────────────────

  /// O que veio do banco, sem as mudanças que ainda não estão nele, e de quando
  /// é.
  var _doMes = (const <TransactionModel>[], 0);
  var _atrasadas = (const <TransactionModel>[], 0);
  var _ativas = const <RecurrenceModel>[];
  DateTime? _mesLido;
  var _reordenar = false;

  @override
  DateTime get assunto => mesSelecionado;

  @override
  Future<Mostrar> ler() async {
    final alvo = mesSelecionado;
    final (doMes, atrasadas, ativas) = await (
      datado(() => _repo.doMes(mes: alvo, tipo: tipo.valorNoBanco)),
      datado(() async => sempreVencidas.value
          ? await _repo.vencidasAntesDe(mes: alvo, tipo: tipo.valorNoBanco)
          : const <TransactionModel>[]),
      // A previsão nunca derruba a lista: se as recorrências falharem, a tela
      // segue com o que existe de fato.
      _fin
          .recurrences(onlyActive: true)
          .then((r) => r, onError: (Object _) => const <RecurrenceModel>[]),
    ).wait;

    return () {
      if (_reordenar || alvo != _mesLido) linhas.clear();
      _reordenar = false;
      _doMes = doMes;
      _atrasadas = atrasadas;
      _ativas = ativas;
      _mesLido = alvo;
      _refazer();
    };
  }

  /// Monta a lista: o que veio do banco com as mudanças da tela por cima. Não
  /// vai à rede, e por isso responde no quadro do toque.
  void _refazer() {
    final mes = _mesLido;
    if (mes == null || mes != mesSelecionado) return;

    List<TransactionModel> com(
            (List<TransactionModel>, int) lidas, bool Function(Linha) cabe) =>
        comMudancas(
          lidas.$1,
          Mudancas.instancia.depoisDe(lidas.$2),
          id: (t) => t.id,
          de: TransactionModel.fromJson,
          cabe: (l) => l['type'] == tipo.valorNoBanco && cabe(l),
        );

    final doMes = com(_doMes,
        (l) => entreDatas(l, de: mes, ate: DateTime(mes.year, mes.month + 1)));
    final atrasadas = com(
        _atrasadas,
        (l) =>
            sempreVencidas.value &&
            l['confirmation_status'] == 'pending' &&
            entreDatas(l, ate: mes));

    deOutrosMeses.assignAll({for (final t in atrasadas) t.id!});
    linhas.assignAll(_emOrdem([...atrasadas, ...doMes]));
    previstas.assignAll(previstosDoMes(
      ativas: _ativas,
      jaNoMes: doMes,
      mes: mes,
      hoje: DateTime.now(),
      tipo: tipo.valorNoBanco,
    ));
  }

  /// Da mais nova para a mais velha. Quem já está na tela não troca de lugar:
  /// efetivar muda a data da linha, e ela fugiria do dedo.
  List<TransactionModel> _emOrdem(List<TransactionModel> tudo) {
    String chave(TransactionModel t) => Mudancas.instancia.chaveDe(t.id!);
    final lugar = {
      for (final (i, t) in linhas.indexed) chave(t): i,
    };
    final ordem = tudo.where((t) => lugar.containsKey(chave(t))).toList()
      ..sort((a, b) => lugar[chave(a)]!.compareTo(lugar[chave(b)]!));
    final novas = tudo.where((t) => !lugar.containsKey(chave(t))).toList();
    // Ordenação estável: duas do mesmo dia ficam na ordem em que vieram.
    mergeSort(novas, compare: (a, b) => b.date.compareTo(a.date));
    if (ordem.isEmpty) return novas;
    for (final t in novas) {
      final onde = ordem.indexWhere((o) => o.date.isBefore(t.date));
      ordem.insert(onde < 0 ? ordem.length : onde, t);
    }
    return ordem;
  }

  /// O puxar para atualizar: relê a lista e o mês da tela inicial, e tudo volta
  /// para a ordem da data.
  Future<void> recarregarTudo() {
    _reordenar = true;
    return Future.wait([atualizar(), _mes.atualizar()]);
  }

  // ── O que a tela mostra ──────────────────────────────────────────────────

  List<TransactionModel> get visiveis {
    final termo = busca.value.trim().toLowerCase();
    return linhas.where((t) {
      if (filtroCategoria.value != null &&
          t.category != filtroCategoria.value) {
        return false;
      }
      if (filtroSubcategoria.value != null &&
          (t.subcategory ?? 'Outros') != filtroSubcategoria.value) {
        return false;
      }
      if (termo.isEmpty) return true;
      return t.description.toLowerCase().contains(termo) ||
          t.category.toLowerCase().contains(termo) ||
          (t.subcategory ?? '').toLowerCase().contains(termo);
    }).toList();
  }

  /// As previstas passam pela busca, mas não pelos filtros de categoria:
  /// elas não têm subcategoria para filtrar.
  List<LancamentoPrevisto> get previstasVisiveis {
    if (filtroCategoria.value != null || filtroSubcategoria.value != null) {
      return const [];
    }
    final termo = busca.value.trim().toLowerCase();
    if (termo.isEmpty) return previstas;
    return previstas
        .where((p) =>
            p.descricao.toLowerCase().contains(termo) ||
            p.categoria.toLowerCase().contains(termo))
        .toList();
  }

  /// A soma que vai no subtítulo: o que está listado, como está listado —
  /// previsão inclusa, senão o número não explicaria a lista.
  /// Reembolso fica de fora — ele não é receita, é devolução.
  double get total =>
      visiveis
          .where((t) => !t.isRefund)
          .fold<double>(0, (acc, t) => acc + t.amount) +
      previstasVisiveis.fold<double>(0, (acc, p) => acc + p.valor);

  bool get temPrevisao => previstasVisiveis.isNotEmpty;

  /// A previsão como lançamento de verdade, no mês exibido.
  ///
  /// É o que o gerador faria quando o dia chegasse — só que agora, porque o
  /// cliente pediu. Nasce pendente: lançar não é receber. Quem grava é a tela;
  /// depois disso a linha tem menu, detalhes e tudo o mais.
  TransactionModel lancamentoDe(LancamentoPrevisto p) =>
      _repo.ocorrenciaDe(p.recorrencia, p.data);

  bool get temVencidasDeAntes =>
      visiveis.any((t) => deOutrosMeses.contains(t.id));

  bool get mostrarBanner =>
      !bannerOculto.value && sempreVencidas.value && temVencidasDeAntes;

  bool ehDeOutroMes(TransactionModel t) => deOutrosMeses.contains(t.id);

  Situacao situacaoDa(TransactionModel t, DateTime hoje) => situacaoDe(
        confirmada: t.confirmationStatus == 'confirmed',
        vencimento: t.dueDate ?? t.date,
        hoje: hoje,
      );

  void filtrarPorCategoria(String? c) {
    filtroCategoria.value = filtroCategoria.value == c ? null : c;
  }

  void filtrarPorSubcategoria(String? s) {
    filtroSubcategoria.value = filtroSubcategoria.value == s ? null : s;
  }

  void limparFiltros() {
    filtroCategoria.value = null;
    filtroSubcategoria.value = null;
    busca.value = '';
  }
}
