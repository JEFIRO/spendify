// O que o cliente costuma abrir em seguida, lido enquanto ele olha o Início.
//
// Só vai à rede o que ainda não está guardado, e uma tela de cada vez, para não
// disputar a conexão com a que está na frente.

import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/data/repositories/advice_repository.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/plan_repository.dart';
import 'package:spendify/data/repositories/report_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/folga.dart';

abstract final class LeituraAdiantada {
  static String? get _usuario => supabaseC.auth.currentUser?.id;

  /// De quem já foram lidas as telas nesta abertura do app.
  static String? _feitoPara;

  /// Quanto esperar depois que um mês aparece. Na abertura, o próprio Início
  /// ainda está lendo.
  static Duration get espera => _feitoPara == null
      ? const Duration(seconds: 3)
      : const Duration(milliseconds: 400);

  /// Ao sair da conta: quem entrar, mesmo que seja a mesma pessoa, começa com o
  /// aparelho vazio.
  static void esquecer() => _feitoPara = null;

  /// Os meses ao lado de [mes], para a próxima seta responder no toque. [ler] é
  /// como o cabeçalho lê um mês. Para se o cliente já foi para outro.
  static Future<void> vizinhosDe(
    DateTime mes, {
    required Future<void> Function(DateTime) ler,
    required bool Function(DateTime) cabe,
    required bool Function() aindaVale,
  }) async {
    final lancamentos = TransactionRepository();
    for (final passo in const [-1, 1]) {
      final vizinho = DateTime(mes.year, mes.month + passo);
      if (!cabe(vizinho)) continue;
      if (_usuario == null || !aindaVale()) return;
      await CacheDeLeitura.adiantar(() => (
            ler(vizinho),
            AccountsRepository().historicoAteOFimDe(vizinho),
            // Despesas e Receitas trazem também o que venceu antes do mês.
            lancamentos.vencidasAntesDe(mes: vizinho, tipo: 'expense'),
            lancamentos.vencidasAntesDe(mes: vizinho, tipo: 'income'),
          ).wait);
    }
  }

  /// As telas mais abertas, da mais usada para a menos. Uma vez por abertura do
  /// app; no fim, o que está guardado há muito tempo sai do disco.
  static Future<void> telas() async {
    final usuario = _usuario;
    if (usuario == null || usuario == _feitoPara) return;
    _feitoPara = usuario;

    final hoje = DateTime.now();
    final mes = DateTime(hoje.year, hoje.month);
    final lancamentos = TransactionRepository();
    final financas = FinanceRepository();
    final fechamentos = MonthClosureRepository();
    final conselhos = AdviceRepository();

    for (final ler in <Future<Object?> Function()>[
      // Despesas e Receitas.
      () => (
            lancamentos.vencidasAntesDe(mes: mes, tipo: 'expense'),
            lancamentos.vencidasAntesDe(mes: mes, tipo: 'income'),
            financas.recurrences(),
          ).wait,
      // O formulário de lançar.
      () => (
            CategoriesRepository().doTipo(TipoDeCategoria.receita),
            lancamentos.tagsUsadas(),
          ).wait,
      // A confirmar.
      lancamentos.pending,
      // Contas fixas e Dívidas.
      () => (
            financas.recurrences(onlyActive: false),
            financas.debts(onlyActive: false),
          ).wait,
      // Relatório e Fechamento do mês.
      () => (
            PlanRepository().meu(),
            ReportRepository().doMes(mes),
            fechamentos.doMes(mes),
            fechamentos.historico(),
          ).wait,
      // Meu plano.
      () => (conselhos.minhasRecomendacoes(), conselhos.minhasReunioes()).wait,
    ]) {
      // Quem está tocando na tela tem a vez.
      await Folga.esperar(const Duration(milliseconds: 700));
      if (_usuario != usuario) return;
      await CacheDeLeitura.adiantar(ler);
    }
    await CacheDeLeitura.atual?.arrumar();
  }
}
