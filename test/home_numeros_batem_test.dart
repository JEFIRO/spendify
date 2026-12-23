// Os números da tela inicial contam a mesma história.
//
// O caso é o de um print real: duas receitas no Nubank, uma transferência para
// a caixa e a fatura paga. O topo mostrava 1.743 e o card "Contas" 843, porque
// as contas só recarregavam ao trocar de mês e ficavam com o saldo de antes do
// último lançamento.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/month_totals.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/home/components/accounts_card.dart';

final _hoje = DateTime.now();
final _mes = DateTime(_hoje.year, _hoje.month);

/// O "banco": as duas fontes leem daqui, como no app.
class _Banco {
  var contas = <Account>[
    const Account(id: 'nu', userId: 'u', nome: 'Nubank'),
    const Account(id: 'cx', userId: 'u', nome: 'caixa'),
  ];
  var linhas = <Transaction>[];
}

class _Mes implements MonthlySource {
  _Mes(this.b);
  final _Banco b;
  @override
  DateTime get primeiroMes => DateTime(_mes.year - 1);
  @override
  DateTime get ultimoMes => DateTime(_mes.year + 1);
  @override
  Future<MesCarregado> carregar(DateTime mes) async => MesCarregado(
        saldoInicial: b.contas.fold(0, (s, c) => s + c.saldoInicial),
        transacoes: [...b.linhas],
      );
}

class _Contas implements AccountsRepository {
  _Contas(this.b);
  final _Banco b;
  @override
  Future<List<Account>> contas({bool incluirArquivadas = false}) async =>
      [...b.contas];
  @override
  Future<List<Transaction>> historicoAteOFimDe(DateTime mes) async =>
      [...b.linhas];
  @override
  Future<void> arquivar(String id) async =>
      b.contas = b.contas.where((c) => c.id != id).toList();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Categorias implements CategoriesRepository {
  @override
  dynamic noSuchMethod(Invocation i) => Future.value(<Categoria>[]);
}

Transaction _t(String id, double valor,
        {String? conta = 'nu', bool pendente = false, bool transf = false}) =>
    Transaction(
      id: id,
      data: _mes,
      valor: valor,
      descricao: id,
      categoria: 'Outros',
      pendente: pendente,
      ehTransferencia: transf,
      afetaSaldoDeConta: conta != null,
      noCartao: conta == null,
      contaId: conta,
    );

List<Transaction> _doPrint({required bool despesasPagas}) => [
      _t('salário', 1743),
      _t('extra', 1000),
      _t('sai para a caixa', -300, transf: true),
      _t('entra na caixa', 300, conta: 'cx', transf: true),
      _t('fatura', -1000, transf: true),
      _t('aluguel', -800, pendente: !despesasPagas),
      _t('leite', -100, pendente: !despesasPagas),
      _t('mercado no cartão', -1000, conta: null, pendente: true),
    ];

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  late _Banco banco;
  late SelectedMonthController mes;
  late AccountsMonthController contas;

  setUp(() async {
    banco = _Banco()..linhas = _doPrint(despesasPagas: true);
    mes = Get.put(SelectedMonthController(fonte: _Mes(banco)));
    contas = Get.put(
      AccountsMonthController(repo: _Contas(banco), sessao: () => 'u'),
    );
    await pumpEventQueue();
  });
  tearDown(() {
    Mudancas.instancia.limpar();
    Get.reset();
  });

  double saldoDe(String id) =>
      contas.resumoDe(contas.porId(id)!).saldoFinal;

  test('voltar uma despesa para pendente muda o topo e as contas juntos',
      () async {
    expect(mes.saldoFinal.value, 843);
    expect(contas.totaisDoResumo.saldoAtual, 843);

    // O que as telas de lançamento fazem: gravam e recarregam só o mês.
    banco.linhas = _doPrint(despesasPagas: false);
    await mes.carregar();
    await pumpEventQueue();

    expect(mes.saldoFinal.value, 1743);
    expect(contas.totaisDoResumo.saldoAtual, 1743);
    expect(saldoDe('nu'), 1443);
    expect(saldoDe('cx'), 300);

    expect(mes.previsto.value, 843);
    expect(contas.totaisDoResumo.saldoPrevisto, 843);

    final t = computeTotals(mes.transacoes, _mes,
        saldoDasContas: 0, saldoPrevistoDasContas: 0);
    expect(t.receitas, 2743);
  });

  test('receita nova entra na conta em que foi lançada', () async {
    final antes = saldoDe('nu');
    banco.linhas = [...banco.linhas, _t('bico', 250)];
    await mes.carregar();
    await pumpEventQueue();

    expect(saldoDe('nu'), antes + 250);
    expect(contas.totaisDoResumo.saldoAtual, mes.saldoFinal.value);
  });

  // O controlador já sabia o saldo novo e a tela não se redesenhava: por isso
  // estes olham o que está escrito nela.
  for (final (onde, tela) in [
    (
      'o card da Início',
      const SingleChildScrollView(child: CardDeContas(valoresVisiveis: true)),
    ),
    ('a tela Contas', const ContasScreen()),
  ]) {
    testWidgets('$onde mostra a despesa no toque, antes de gravar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      Get.put(ResumoCardsController(repo: _Categorias()));
      await tester.pumpWidget(GetMaterialApp(home: Material(child: tela)));
      await tester.pumpAndSettle();
      expect(find.textContaining('543,00'), findsWidgets);

      final despesa = Mudanca([
        LinhaMudada(depois: {
          'id': 'café',
          'user_id': 'u',
          'date': diaNoBanco(_mes),
          'type': 'expense',
          'amount': 1.23,
          'category': 'Outros',
          'account_id': 'nu',
          'confirmation_status': 'confirmed',
        }),
      ]);
      Mudancas.instancia.aplicar(despesa);
      await tester.pumpAndSettle();
      expect(find.textContaining('541,77'), findsWidgets);
      expect(find.textContaining('543,00'), findsNothing);

      Mudancas.instancia.descartar(despesa);
      await tester.pumpAndSettle();
      expect(find.textContaining('543,00'), findsWidgets);
    });
  }

  test('sair da conta apaga os números de quem saiu', () {
    mes.limpar();
    contas.limpar();

    expect(mes.transacoes, isEmpty);
    expect(mes.saldoFinal.value, 0);
    expect(contas.contas, isEmpty);
    expect(contas.totaisDoResumo.saldoAtual, 0);
  });

  test('resposta que chega depois de sair não traz os números de volta',
      () async {
    final noAr = Future.wait([mes.carregar(), contas.carregar()]);
    mes.limpar();
    contas.limpar();
    await noAr;
    await pumpEventQueue();

    expect(mes.transacoes, isEmpty);
    expect(contas.contas, isEmpty);
  });
}
