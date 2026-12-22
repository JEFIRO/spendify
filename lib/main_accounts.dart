// Entrada mínima para rodar só o módulo "Contas", sem subir o app inteiro
// (sem Supabase, sem autenticação).
//
//   flutter run -t lib/main_accounts.dart
//
// Os dados são os da tela do briefing: Nubank com saldo inicial −1.699,20, uma
// receita de 800,00 efetivada, outra de 800,00 prometida e uma despesa de
// 169,00 pendente. É o mesmo caso que test/account_month_test.dart afirma, de
// modo que a tela e o teste falham juntos se a regra mudar.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/mock/mock_transaction_repository.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sem isto, DateFormat com locale 'pt_BR' lança em tempo de execução.
  await initializeDateFormatting('pt_BR', null);

  Get.put(SelectedMonthController(fonte: MockTransactionRepository()),
      permanent: true);
  Get.put(
    AccountsMonthController(
      repo: _ContasDeDemonstracao(),
      sessao: () => 'demo',
    ),
    permanent: true,
  );

  runApp(const ContasApp());
}

class ContasApp extends StatelessWidget {
  const ContasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Contas',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ContasTokens.fundo,
        colorScheme: const ColorScheme.dark(
          primary: ContasTokens.azul,
          surface: ContasTokens.fundo,
        ),
      ),
      home: const ContasScreen(),
    );
  }
}

/// Repositório em memória: as mesmas operações, sem rede. Serve à
/// demonstração e deixa o módulo inteiro navegável sem sessão.
class _ContasDeDemonstracao implements AccountsRepository {
  final _contas = <Account>[
    const Account(
      id: 'c1',
      userId: 'demo',
      nome: 'Nubank',
      categoria: AccountCategory.contaCorrente,
      saldoInicial: -1699.20,
      padrao: true,
      imagemId: 'nubank',
      dadosAdicionais: 'Conta do dia a dia.',
      ordem: 0,
    ),
    const Account(
      id: 'c2',
      userId: 'demo',
      nome: 'Carteira',
      categoria: AccountCategory.carteira,
      saldoInicial: 120,
      ordem: 1,
    ),
    const Account(
      id: 'c3',
      userId: 'demo',
      nome: 'Reserva de emergência',
      categoria: AccountCategory.reserva,
      saldoInicial: 5400,
      ignorarNosTotais: true,
      ordem: 2,
    ),
  ];

  static final _mes = DateTime(DateTime.now().year, DateTime.now().month);

  final _historico = <Transaction>[
    Transaction(
      id: 't1',
      data: DateTime(_mes.year, _mes.month, 5),
      valor: 800,
      descricao: 'Salário',
      categoria: 'Salário',
      contaId: 'c1',
    ),
    Transaction(
      id: 't2',
      data: DateTime(_mes.year, _mes.month, 20),
      valor: 800,
      descricao: 'Salário (previsto)',
      categoria: 'Salário',
      pendente: true,
      contaId: 'c1',
    ),
    Transaction(
      id: 't3',
      data: DateTime(_mes.year, _mes.month, 25),
      valor: -169,
      descricao: 'Luz',
      categoria: 'Contas',
      pendente: true,
      contaId: 'c1',
    ),
    Transaction(
      id: 't4',
      data: DateTime(_mes.year, _mes.month, 8),
      valor: -60,
      descricao: 'Feira',
      categoria: 'Mercado',
      contaId: 'c2',
    ),
    Transaction(
      id: 't5',
      data: DateTime(_mes.year, _mes.month, 10),
      valor: 300,
      descricao: 'Aporte na reserva',
      categoria: 'Investimento',
      ehTransferencia: true,
      contaId: 'c3',
    ),
  ];

  @override
  Future<List<Account>> contas({bool incluirArquivadas = false}) async => [
        for (final c in _contas)
          if (incluirArquivadas || !c.arquivada) c,
      ]..sort((a, b) => a.ordem.compareTo(b.ordem));

  @override
  Future<List<Transaction>> historicoAteOFimDe(DateTime mes) async =>
      _historico;

  @override
  Future<Account> criar(Account conta) async {
    final nova = conta.copyWith(id: 'c${_contas.length + 1}');
    if (nova.padrao) _desligarPadrao(nova.id);
    _contas.add(nova);
    return nova;
  }

  @override
  Future<Account> atualizar(Account conta) async {
    final i = _contas.indexWhere((c) => c.id == conta.id);
    if (i >= 0) _contas[i] = conta;
    if (conta.padrao) _desligarPadrao(conta.id);
    return conta;
  }

  @override
  Future<void> arquivar(String id) async => _trocar(
      id, (c) => c.copyWith(arquivada: true, padrao: false));

  @override
  Future<void> desarquivar(String id) async =>
      _trocar(id, (c) => c.copyWith(arquivada: false));

  @override
  Future<void> excluir(String id) async {
    _contas.removeWhere((c) => c.id == id);
    _historico.removeWhere((t) => t.contaId == id);
  }

  @override
  Future<void> definirPadrao(String id) async {
    _desligarPadrao(id);
    _trocar(id, (c) => c.copyWith(padrao: true));
  }

  @override
  Future<void> ajustarSaldoInicial(String id, double novoSaldoInicial) async =>
      _trocar(id, (c) => c.copyWith(saldoInicial: novoSaldoInicial));

  @override
  Future<void> reordenar(List<Account> naNovaOrdem) async {
    for (var i = 0; i < naNovaOrdem.length; i++) {
      _trocar(naNovaOrdem[i].id, (c) => c.copyWith(ordem: i));
    }
  }

  void _desligarPadrao(String? exceto) {
    for (var i = 0; i < _contas.length; i++) {
      if (_contas[i].id != exceto && _contas[i].padrao) {
        _contas[i] = _contas[i].copyWith(padrao: false);
      }
    }
  }

  void _trocar(String? id, Account Function(Account) f) {
    final i = _contas.indexWhere((c) => c.id == id);
    if (i >= 0) _contas[i] = f(_contas[i]);
  }
}
