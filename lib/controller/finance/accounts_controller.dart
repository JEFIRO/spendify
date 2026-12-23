// Contas do cliente — item 1 das Semanas 3-4.
//
// O saldo nunca é somado aqui: vem pronto da view account_balances, que o
// deriva do ledger. É o que impede o número da tela de divergir do extrato.

import 'package:get/get.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class AccountsController extends GetxController with LeDoBanco {
  final _repo = FinanceRepository();

  final RxList<AccountModel> contas = <AccountModel>[].obs;
  @override
  final RxBool carregando = false.obs;

  double get saldoTotal =>
      contas.fold<double>(0, (soma, c) => soma + (c.balance ?? 0));

  /// Como a view respondeu, e de quando é.
  final _lidas = <AccountModel>[].obs;
  var _lidoEm = 0;
  Worker? _mudancas;

  @override
  void onInit() {
    super.onInit();
    _mudancas = Mudancas.instancia.aoMudar(_refazer);
    ever(_lidas, (_) => _refazer());
    carregar();
  }

  @override
  void onClose() {
    _mudancas?.dispose();
    super.onClose();
  }

  void _refazer() {
    final mudancas = Mudancas.instancia.depoisDe(_lidoEm);
    contas.assignAll(_lidas.map((c) => c.comSaldo(mudancas)));
  }

  @override
  Future<Mostrar> ler() async {
    final (lidas, em) = await datado(_repo.accountsWithBalance);
    return () {
      _lidoEm = em;
      _lidas.assignAll(lidas);
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível carregar as contas.');

  Future<void> criar({
    required String nome,
    required AccountKind tipo,
    required double saldoInicial,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || nome.trim().isEmpty) return;

    final nova = AccountModel(
      id: const Uuid().v4(),
      userId: userId,
      name: nome.trim(),
      kind: tipo,
      initialBalance: saldoInicial,
      balance: saldoInicial,
    );
    await mudar(
      _lidas,
      // Na ordem em que o banco devolve.
      (atual) => carteiraPorUltimo(
          [...atual, nova]..sort((a, b) => b.name.compareTo(a.name))),
      gravar: () => _repo.createAccount(nova),
      falhou: 'Não foi possível criar a conta.',
      deu: () => CustomToast.successToast('Pronto', 'Conta criada.'),
    );
  }

  /// Arquiva em vez de apagar. As movimentações continuam apontando para a
  /// conta, então apagá-la deixaria o extrato sem origem — e o saldo
  /// histórico sem explicação.
  Future<void> arquivar(AccountModel conta) async {
    if (conta.id == null) return;
    await mudar(
      _lidas,
      (atual) => [
        for (final c in atual)
          if (c.id != conta.id) c,
      ],
      gravar: () => _repo.archiveAccount(conta.id!),
      falhou: 'Não foi possível arquivar ${conta.name}.',
      deu: () =>
          CustomToast.successToast('Pronto', '${conta.name} foi arquivada.'),
    );
  }
}
