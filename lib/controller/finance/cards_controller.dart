// O estado do módulo "Cartões" — um só, compartilhado pela lista, pelos
// detalhes, pelo formulário e pelo card da tela inicial.
//
// O mês NÃO mora aqui: ele mora no SelectedMonthController, o mesmo da tela
// inicial e de Contas. Este controlador só escuta. E nenhuma conta é feita
// aqui: status, saldo anterior e limite saem de model/finance/card_invoice.dart.

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/cards_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class CardsController extends GetxController {
  CardsController({
    CardsRepository? repo,
    String? Function()? sessao,
    DateTime Function()? relogio,
  })  : _repo = repo ?? CardsRepository(),
        _sessao = sessao ?? _sessaoDoSupabase,
        _relogio = relogio ?? DateTime.now;

  final CardsRepository _repo;
  final String? Function() _sessao;
  final DateTime Function() _relogio;

  static String? _sessaoDoSupabase() => supabaseC.auth.currentUser?.id;

  String? get usuarioId => _sessao();
  DateTime get hoje => soODia(_relogio());

  /// Registro único: as telas e a home pegam a mesma instância.
  static CardsController get instancia => Get.isRegistered<CardsController>()
      ? Get.find<CardsController>()
      : Get.put(CardsController(), permanent: true);

  late final SelectedMonthController mes =
      Get.isRegistered<SelectedMonthController>()
          ? Get.find<SelectedMonthController>()
          : Get.put(SelectedMonthController(), permanent: true);

  final RxList<CardModel> _todos = <CardModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;
  List<CardInvoiceModel> _faturas = const [];
  List<TransactionModel> _movimentos = const [];

  final RxBool carregando = true.obs;
  final RxBool salvando = false.obs;

  /// Verdadeiro quando a última leitura falhou. As telas só mostram o erro
  /// cheio se não houver nada carregado antes.
  final RxBool falhou = false.obs;

  /// Cresce a cada carga, para as quantias animarem.
  final RxInt geracao = 0.obs;

  DateTime get mesSelecionado => mes.mesSelecionado.value;

  @override
  void onInit() {
    super.onInit();
    // Trocar o mês e lançar em qualquer tela passam os dois por uma carga do
    // SelectedMonthController; escutar a geração dele cobre os dois casos.
    ever<int>(mes.geracao, (_) => carregar());
    carregar();
  }

  // ── Leitura ───────────────────────────────────────────────────────────────

  var _pedido = 0;

  Future<void> carregar() async {
    if (usuarioId == null) {
      carregando.value = false;
      return;
    }
    final este = ++_pedido;
    carregando.value = true;
    try {
      final r = await Future.wait<Object>([
        _repo.cartoes(),
        _repo.faturas(),
        _repo.movimentos(),
        _repo.contas(),
      ]);
      // Resposta fora de ordem: só a última carga vale.
      if (este != _pedido) return;
      _faturas = r[1] as List<CardInvoiceModel>;
      _movimentos = r[2] as List<TransactionModel>;
      contas.assignAll(r[3] as List<AccountModel>);
      _cadeias.clear();
      _todos.assignAll(r[0] as List<CardModel>);
      falhou.value = false;
      geracao.value++;
    } catch (e) {
      debugPrint('CardsController: falha ao carregar — $e');
      if (este == _pedido) falhou.value = true;
    } finally {
      if (este == _pedido) carregando.value = false;
    }
  }

  List<CardModel> get cartoes =>
      _todos.where((c) => !c.archived).toList(growable: false);
  List<CardModel> get arquivados =>
      _todos.where((c) => c.archived).toList(growable: false);
  bool get nadaCarregado => geracao.value == 0;

  CardModel? porId(String? id) =>
      id == null ? null : _todos.firstWhereOrNull((c) => c.id == id);

  CardModel? get padrao => cartoes.firstWhereOrNull((c) => c.isDefault);

  AccountModel? contaPorId(String? id) =>
      id == null ? null : contas.firstWhereOrNull((c) => c.id == id);

  /// A cadeia de faturas de cada cartão, guardada até a próxima carga: a lista
  /// pergunta por fatura, limite e previsto do mesmo cartão no mesmo quadro.
  final _cadeias = <(String, DateTime), List<FaturaDoCartao>>{};

  List<FaturaDoCartao> cadeiaDe(CardModel c) => _cadeias.putIfAbsent(
        ('${c.id}|$hoje', mesSelecionado),
        () => faturasDoCartao(c, _movimentos,
            faturas: _faturas, ate: mesSelecionado, hoje: hoje),
      );

  /// A fatura que vence no mês selecionado.
  FaturaDoCartao faturaDe(CardModel c) =>
      faturaQueVenceEm(c, cadeiaDe(c), mesSelecionado);

  /// Quando vence a fatura em que uma compra feita em [dia] cai.
  DateTime vencimentoDaCompra(CardModel c, DateTime dia) =>
      cicloDaCompra(c, dia, faturas: _faturas).vencimento;

  LimiteDoCartao limiteDe(CardModel c) =>
      computeLimit(c, _movimentos, faturas: _faturas);

  ResumoDosCartoes resumoDe(Iterable<CardModel> quais) => resumirCartoes(
        quais.map((c) => (fatura: faturaDe(c), limite: limiteDe(c))),
      );

  /// Nome já usado por outro cartão, arquivado inclusive: dois "Nubank" não se
  /// distinguem em lista nenhuma.
  bool nomeRepetido(String nome, {String? ignorandoId}) {
    final alvo = nome.trim().toLowerCase();
    return alvo.isNotEmpty &&
        _todos.any((c) =>
            c.id != ignorandoId && c.name.trim().toLowerCase() == alvo);
  }

  // ── Escrita ───────────────────────────────────────────────────────────────

  Future<bool> salvar(CardModel c) => _escrever(
        () async {
          final antes = porId(c.id);
          if (antes == null) {
            await _repo.criar(c.copyWith(sortOrder: _todos.length));
          } else {
            await _repo.atualizar(c,
                antes: antes, faturas: _faturas, movimentos: _movimentos);
          }
        },
        falha: 'Não foi possível salvar o cartão.',
        sucesso: c.id == null ? 'Cartão criado.' : 'Cartão atualizado.',
      );

  Future<bool> arquivar(CardModel c) => _escrever(
        () => _repo.arquivar(c.id!),
        falha: 'Não foi possível arquivar.',
        sucesso: '${c.name} foi arquivado.',
      );

  Future<bool> desarquivar(CardModel c) => _escrever(
        () => _repo.desarquivar(c.id!),
        falha: 'Não foi possível desarquivar.',
        sucesso: '${c.name} voltou para a lista.',
      );

  Future<bool> excluir(CardModel c) => _escrever(
        () => _repo.excluir(c.id!),
        falha: 'Não foi possível excluir. Se houver compras num mês já '
            'fechado, arquive o cartão.',
        sucesso: '${c.name} foi excluído.',
      );

  Future<void> reordenar(List<CardModel> naNovaOrdem) async {
    _todos.assignAll([
      for (var i = 0; i < naNovaOrdem.length; i++)
        naNovaOrdem[i].copyWith(sortOrder: i),
      ...arquivados,
    ]);
    await _escrever(() => _repo.reordenar(naNovaOrdem),
        falha: 'Não foi possível salvar a ordem.');
  }

  Future<bool> informarMinimo(FaturaDoCartao f, double? valor) => _escrever(
        () => _repo.informarMinimo(f, valor),
        falha: 'Não foi possível guardar o mínimo.',
      );

  /// O id nasce com a folha de pagamento e vai junto no toque: tocar duas
  /// vezes, ou repetir depois de uma queda de rede, é o mesmo pagamento.
  String novoPagamento() => const Uuid().v4();

  Future<bool> pagar({
    required String pagamentoId,
    required FaturaDoCartao fatura,
    required String contaId,
    required double valor,
    required DateTime data,
  }) =>
      _escrever(
        () => _repo.pagar(
          pagamentoId: pagamentoId,
          fatura: fatura,
          contaId: contaId,
          valor: valor,
          data: data,
        ),
        falha: 'Não foi possível pagar a fatura.',
        mexeNoDinheiro: true,
      );

  Future<bool> desfazerPagamento(String pagamentoId) => _escrever(
        () => _repo.desfazerPagamento(pagamentoId),
        falha: 'Não foi possível desfazer o pagamento.',
        mexeNoDinheiro: true,
      );

  Future<bool> _escrever(
    Future<void> Function() acao, {
    required String falha,
    String? sucesso,
    bool mexeNoDinheiro = false,
  }) async {
    if (salvando.value) return false;
    salvando.value = true;
    try {
      await acao();
      if (mexeNoDinheiro) {
        // A carga do mês puxa a deste controlador junto (ver onInit).
        await Future.wait([
          mes.carregar(),
          if (Get.isRegistered<AccountsMonthController>())
            AccountsMonthController.instancia.carregar(),
        ]);
      }
      await carregar();
      if (sucesso != null) CustomToast.successToast('Pronto', sucesso);
      return true;
    } catch (e) {
      debugPrint('CardsController: $falha — $e');
      CustomToast.errorToast('Não deu', _motivo(e) ?? falha);
      return false;
    } finally {
      salvando.value = false;
    }
  }

  /// As recusas do banco já vêm escritas para o cliente (0035 e a trava de mês
  /// fechado). O resto — rede, bug — vira a mensagem genérica da ação.
  static String? _motivo(Object e) {
    final texto = '$e';
    for (final conhecido in const [
      'Esta fatura já está paga',
      'O valor passa do que falta pagar',
      'O pagamento não pode ter data futura',
      'está fechado para edição',
    ]) {
      if (texto.contains(conhecido)) {
        return conhecido.startsWith('está')
            ? 'Há lançamentos num mês já fechado, e ele não aceita mudança.'
            : '$conhecido.';
      }
    }
    return null;
  }
}
