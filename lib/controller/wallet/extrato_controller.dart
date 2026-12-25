// O estado das abas Transfs e Extrato.
//
// Ele não consulta o banco: parte da leitura que o módulo Contas já fez do mês
// (AccountsMonthController). Por isso o resumo daqui é o de Contas, e abrir o
// extrato de um mês já lido não custa rede.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/services/mudancas.dart';

class ExtratoController extends GetxController {
  /// Acima disto a conta vai para outra isolate. Abaixo, a viagem custaria mais
  /// que a conta, e a tela deixaria de mudar no quadro do toque.
  static const muitos = 500;

  static ExtratoController get instancia =>
      Get.isRegistered<ExtratoController>()
          ? Get.find<ExtratoController>()
          : Get.put(ExtratoController());

  final contas = AccountsMonthController.instancia;
  SelectedMonthController get mes => contas.mes;

  final extrato = Rxn<ExtratoMensal>();
  final _transferencias = <LinhaDoExtrato>[].obs;

  /// O mês do que está na tela; nulo antes da primeira leitura.
  final mesNaTela = Rxn<DateTime>();

  /// Nulo é "Todas as contas".
  final contaId = RxnString();
  final filtro = Rx<FiltroDoExtrato>(FiltroDoExtrato.nenhum);
  final buscaDeTransferencias = ''.obs;
  final antigosPrimeiro = false.obs;

  var _lancamentos = const <TransactionModel>[];
  Object? _de;
  var _vez = 0;

  /// As contas já feitas, por mês, conta, filtro e versão dos dados.
  final _prontos = <Object, ExtratoMensal>{};

  late final List<Worker> _ouvintes;

  @override
  void onInit() {
    super.onInit();
    _ouvintes = [
      ever(mes.mesSelecionado, (_) => _refazer()),
      ever(contas.leituras, (_) => _refazer()),
      ever(contas.contas, (_) {
        _prontos.clear();
        _refazer();
      }),
      ever(contaId, (_) => _refazer()),
      ever(filtro, (_) => _refazer()),
      Mudancas.instancia.aoMudar(_refazer, telaAberta: true),
    ];
    _refazer();
  }

  @override
  void onClose() {
    for (final o in _ouvintes) {
      o.dispose();
    }
    super.onClose();
  }

  /// Uma das abas daqui veio para a frente.
  void aFrente() => Mudancas.instancia.aFrente(_refazer);

  bool get _outroMes => mesNaTela.value != mes.mesSelecionado.value;

  /// Os dois só valem quando não há o que mostrar do mês escolhido.
  bool get falhou => _outroMes && contas.falhou.value;
  bool get esperando => _outroMes && !contas.falhou.value;

  void filtrar(FiltroDoExtrato novo) {
    if (novo.busca.isEmpty && filtro.value.busca.isNotEmpty) {
      aoLimparBusca?.call();
    }
    filtro.value = novo;
  }

  void limparFiltros() => filtrar(FiltroDoExtrato.nenhum);

  /// Quem tem o campo de busca aberto esvazia o texto por aqui.
  VoidCallback? aoLimparBusca;

  Account? get conta => contas.porId(contaId.value);

  void tentarDeNovo() {
    contas.falhou.value = false;
    contas.carregar();
  }

  Future<void> atualizar() =>
      Future.wait([contas.atualizar(), mes.atualizar()]);

  List<LinhaDoExtrato> get transferencias {
    final termo = buscaDeTransferencias.value.trim().toLowerCase();
    if (termo.isEmpty) return _transferencias;
    return [
      for (final l in _transferencias)
        if (l.t.description.toLowerCase().contains(termo)) l,
    ];
  }

  double get totalTransferido =>
      transferencias.fold<int>(0, (s, l) => s + (l.t.amount * 100).round()) /
      100;

  /// As categorias e subcategorias que o mês tem, para os filtros.
  Map<String, Set<String>> get categorias {
    final todas = <String, Set<String>>{};
    for (final t in _lancamentos) {
      if (t.isTransfer) continue;
      final subs = todas[t.category] ??= {};
      if (t.subcategory case final s?) subs.add(s);
    }
    return todas;
  }

  /// As duas pernas da transferência, mesmo quando a lista só mostra uma.
  List<TransactionModel> pernasDe(TransactionModel t) => [
        for (final x in _lancamentos)
          if (x.id == t.id ||
              x.isTransfer &&
                  t.transferGroupId != null &&
                  x.transferGroupId == t.transferGroupId)
            x,
      ];

  EntradaDoExtrato? _entrada(FiltroDoExtrato filtro) {
    final alvo = mes.mesSelecionado.value;
    final historico = AccountsRepository.recalcular(alvo);
    if (historico == null) return null;
    final agora = DateTime.now();
    return EntradaDoExtrato(
      mes: alvo,
      hoje: DateTime(agora.year, agora.month, agora.day),
      contas: contas.contas.toList(),
      contaId: conta?.id,
      historico: historico,
      lancamentos: _lancamentos,
      filtro: filtro,
    );
  }

  /// O extrato sem filtro, para exportar: um arquivo pela metade teria saldos
  /// que as linhas não explicam.
  Future<ExtratoMensal?> completo() async {
    final entrada = _entrada(FiltroDoExtrato.nenhum);
    return entrada == null ? null : _calcular(entrada);
  }

  static FutureOr<ExtratoMensal> _calcular(EntradaDoExtrato e) {
    if (e.lancamentos.length > muitos) return compute(montarExtrato, e);
    return montarExtrato(e);
  }

  void _refazer() {
    final alvo = mes.mesSelecionado.value;
    final versao = (alvo, contas.leituras.value, Mudancas.instancia.versao);
    if (_de != versao) {
      _lancamentos = AccountsRepository.lancamentosDe(alvo);
      _de = versao;
    }
    final entrada = _entrada(filtro.value);
    if (entrada == null) return;

    final vez = ++_vez;
    final chave = (versao, entrada.contaId, entrada.filtro, entrada.hoje);
    void mostrar(ExtratoMensal pronto) {
      if (isClosed || vez != _vez) return;
      if (_prontos.length > 11) _prontos.remove(_prontos.keys.first);
      _prontos[chave] = pronto;
      _transferencias
          .assignAll(transferenciasDoMes(entrada.lancamentos, entrada.hoje));
      extrato.value = pronto;
      mesNaTela.value = alvo;
    }

    switch (_prontos[chave] ?? _calcular(entrada)) {
      case final ExtratoMensal pronto:
        mostrar(pronto);
      case final Future<ExtratoMensal> depois:
        depois.then(mostrar);
    }
  }
}
