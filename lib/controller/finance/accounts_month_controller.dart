// O estado do módulo "Contas" — um só, compartilhado pelas quatro telas e
// pelo card "Contas" da tela inicial.
//
// O mês NÃO mora aqui: ele mora no SelectedMonthController, o mesmo da tela
// inicial. Este controlador só escuta. Trocar o mês na lista de contas, nos
// detalhes ou na home recalcula tudo pelo mesmo caminho, e por isso as telas
// não têm como divergir.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/main.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class AccountsMonthController extends GetxController {
  AccountsMonthController({
    AccountsRepository? repo,
    String? Function()? sessao,
  })  : _repo = repo ?? AccountsRepository(),
        _sessao = sessao ?? _sessaoDoSupabase;

  final AccountsRepository _repo;

  /// De onde sai o id do usuário. Injetável para a entrada de demonstração
  /// (`lib/main_accounts.dart`) poder rodar o módulo sem Supabase.
  final String? Function() _sessao;

  static String? _sessaoDoSupabase() => supabaseC.auth.currentUser?.id;

  String? get usuarioId => _sessao();

  /// Registro único: as telas e a home pegam a mesma instância.
  static AccountsMonthController get instancia =>
      Get.isRegistered<AccountsMonthController>()
          ? Get.find<AccountsMonthController>()
          : Get.put(AccountsMonthController(), permanent: true);

  late final SelectedMonthController mes =
      Get.isRegistered<SelectedMonthController>()
          ? Get.find<SelectedMonthController>()
          : Get.put(SelectedMonthController(), permanent: true);

  final RxList<Account> contas = <Account>[].obs;
  final RxList<Transaction> historico = <Transaction>[].obs;
  final RxBool carregando = false.obs;
  final RxBool salvando = false.obs;

  /// Cresce quando chega outro mês, para o AnimatedSwitcher animar a troca
  /// mesmo quando os números coincidem.
  final RxInt geracao = 0.obs;

  DateTime get mesSelecionado => mes.mesSelecionado.value;

  @override
  void onInit() {
    super.onInit();
    // Trocar o mês passa por uma carga do SelectedMonthController, e o que se
    // lança em qualquer tela chega pelas mudanças. Escutar só o mês deixava o
    // card "Contas" com o saldo de antes do lançamento enquanto o topo já
    // mostrava o novo.
    ever<int>(mes.cargas, (_) => carregar());
    ever<int>(Mudancas.instancia.versao, (_) => _refazer());
    carregar();
  }

  // ── Leitura ───────────────────────────────────────────────────────────────

  /// Ordem das cargas: uma resposta atrasada não pode cobrir uma mais nova.
  var _pedidos = 0;
  var _aplicado = 0;

  /// O histórico como veio do banco, até o fim de qual mês e de quando ele é.
  var _lido = const <Transaction>[];
  DateTime? _mesLido;
  var _lidoEm = 0;

  Future<void> carregar() async {
    if (usuarioId == null) return;
    carregando.value = true;
    final alvo = mesSelecionado;
    final pedido = ++_pedidos;
    final em = Mudancas.instancia.agora();
    try {
      final lista = await _repo.contas();
      final linhas = await _repo.historicoAteOFimDe(alvo);

      // Guarda contra resposta fora de ordem: se o mês mudou enquanto a carga
      // estava no ar, o resultado é descartado.
      if (alvo != mesSelecionado || pedido < _aplicado) return;
      _aplicado = pedido;

      final outroMes = _mesLido != alvo;
      contas.assignAll(lista);
      _lido = linhas;
      _mesLido = alvo;
      _lidoEm = em;
      historico.assignAll(_comMudancas());
      if (outroMes) geracao.value++;
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao carregar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar as contas.');
    } finally {
      carregando.value = false;
    }
  }

  List<Transaction> _comMudancas() {
    final mes = _mesLido!;
    final fim = DateTime(mes.year, mes.month + 1);
    return comMudancas(
      _lido,
      Mudancas.instancia.depoisDe(_lidoEm),
      id: (t) => t.id,
      de: (l) => AccountsRepository.movimentacao(l)!,
      cabe: (l) => l['account_id'] != null && entreDatas(l, ate: fim),
    );
  }

  /// O cliente mudou um lançamento: os saldos mudam no mesmo quadro, sem rede.
  void _refazer() {
    if (_mesLido != null) historico.assignAll(_comMudancas());
  }

  /// Depois de mexer numa conta, o topo da home também muda: saldo inicial e
  /// arquivamento entram no saldo consolidado que ele mostra.
  Future<void> _recarregarTudo() =>
      Future.wait([carregar(), mes.carregar()]);

  /// Esquece tudo ao sair da conta: este controlador sobrevive ao logout, e
  /// quem entrar depois não pode ver o saldo de quem saiu.
  void limpar() {
    _aplicado = ++_pedidos;
    _mesLido = null;
    contas.clear();
    historico.clear();
    geracao.value++;
  }

  /// O mês de uma conta. Todas as telas passam por aqui.
  AccountMonthSummary resumoDe(Account conta) =>
      computeAccountMonth(conta, historico, mesSelecionado);

  /// Consolidado de todas as contas — o que o bottom sheet mostra.
  AccountsMonthTotals get totais =>
      computeAccountsMonth(contas, historico, mesSelecionado);

  /// Consolidado do card "Contas" da tela inicial: só as contas com "Exibir na
  /// tela de Resumo" ligado.
  AccountsMonthTotals get totaisDoResumo => computeAccountsMonth(
        contas.where((c) => c.exibirNoResumo).toList(),
        historico,
        mesSelecionado,
      );

  /// Soma dos saldos finais — o subtítulo da AppBar da lista.
  double get somaDosSaldosFinais => totais.saldoAtual;

  Account? get contaPadrao => contas.firstWhereOrNull((c) => c.padrao);

  Account? porId(String? id) =>
      id == null ? null : contas.firstWhereOrNull((c) => c.id == id);

  /// A conta como ela está agora na lista — a tela de detalhes guarda só o id
  /// para não mostrar um retrato velho depois de uma edição.
  Account? atualizada(Account conta) => porId(conta.id);

  /// Nome já usado por outra conta. A validação do formulário usa isto.
  bool nomeRepetido(String nome, {String? ignorandoId}) {
    final alvo = nome.trim().toLowerCase();
    if (alvo.isEmpty) return false;
    return contas.any(
      (c) => c.id != ignorandoId && c.nome.trim().toLowerCase() == alvo,
    );
  }

  // ── Escrita ───────────────────────────────────────────────────────────────

  Future<bool> salvar(Account conta) async {
    if (usuarioId == null || conta.nome.trim().isEmpty) return false;

    salvando.value = true;
    try {
      if (conta.id == null) {
        // Nasce no fim da ordem: conta nova não se mete no meio da lista.
        await _repo.criar(conta.copyWith(ordem: contas.length));
      } else {
        await _repo.atualizar(conta);
      }
      await _recarregarTudo();
      CustomToast.successToast(
        'Pronto',
        conta.id == null ? 'Conta criada.' : 'Conta atualizada.',
      );
      return true;
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao salvar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível salvar a conta.');
      return false;
    } finally {
      salvando.value = false;
    }
  }

  Future<void> arquivar(Account conta) async {
    if (conta.id == null) return;
    try {
      await _repo.arquivar(conta.id!);
      await _recarregarTudo();
      CustomToast.successToast('Pronto', '${conta.nome} foi arquivada.');
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao arquivar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível arquivar.');
    }
  }

  Future<void> excluir(Account conta) async {
    if (conta.id == null) return;
    try {
      await _repo.excluir(conta.id!);
      await _recarregarTudo();
      CustomToast.successToast('Pronto', '${conta.nome} foi excluída.');
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao excluir — $e');
      CustomToast.errorToast('Erro', 'Não foi possível excluir a conta.');
    }
  }

  Future<void> definirPadrao(Account conta) async {
    if (conta.id == null) return;
    try {
      await _repo.definirPadrao(conta.id!);
      await carregar();
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao definir padrão — $e');
      CustomToast.errorToast('Erro', 'Não foi possível definir a conta padrão.');
    }
  }

  /// Ajuste de saldo: o usuário diz quanto a conta tem hoje e a diferença vai
  /// para o saldo inicial. Nenhuma movimentação é inventada — é a única forma
  /// de corrigir sem sujar o extrato.
  Future<void> ajustarSaldo(Account conta, double saldoDesejado) async {
    if (conta.id == null) return;
    final resumo = resumoDe(conta);
    final diferenca = saldoDesejado - resumo.saldoFinal;
    if (diferenca == 0) return;
    try {
      await _repo.ajustarSaldoInicial(
        conta.id!,
        conta.saldoInicial + diferenca,
      );
      await _recarregarTudo();
      CustomToast.successToast('Pronto', 'Saldo ajustado.');
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao ajustar saldo — $e');
      CustomToast.errorToast('Erro', 'Não foi possível ajustar o saldo.');
    }
  }

  /// Transferência entre contas próprias. Duas pernas, uma linha cada, feitas
  /// pelo repositório de transações — não é receita nem despesa, e por isso
  /// não passa pelo formulário de lançamento.
  void transferir(
    BuildContext context, {
    required String deId,
    required String paraId,
    required double valor,
    required DateTime data,
  }) {
    try {
      final pernas = TransactionRepository().pernasDaTransferencia(
        fromAccountId: deId,
        toAccountId: paraId,
        amount: valor,
        date: data,
      );
      final linhas = [
        for (final p in pernas) LinhaMudada(depois: p.toLinha()),
      ];
      mudarNaHora(
        context,
        'salvar',
        linhas,
        gravar: () =>
            audited('transferir', () => TransactionRepository().gravar(linhas)),
        feito: 'Transferência registrada',
        falhou: 'Não foi possível transferir.',
      );
    } on ArgumentError catch (e) {
      CustomToast.errorToast('Não deu', e.message.toString());
    }
  }

  Future<void> reordenar(List<Account> naNovaOrdem) async {
    contas.assignAll([
      for (var i = 0; i < naNovaOrdem.length; i++)
        naNovaOrdem[i].copyWith(ordem: i),
    ]);
    try {
      await _repo.reordenar(naNovaOrdem);
    } catch (e) {
      debugPrint('AccountsMonthController: falha ao reordenar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível salvar a ordem.');
      await carregar();
    }
  }

  /// Movimentações da conta dentro do mês, da mais recente para a mais antiga
  /// — o que o ícone de lista do card abre.
  List<Transaction> movimentacoesDe(Account conta) {
    final inicio = DateTime(mesSelecionado.year, mesSelecionado.month);
    final fim = DateTime(mesSelecionado.year, mesSelecionado.month + 1);
    return historico
        .where((t) =>
            t.contaId == conta.id &&
            !t.data.isBefore(inicio) &&
            t.data.isBefore(fim))
        .toList()
      ..sort((a, b) => b.data.compareTo(a.data));
  }
}
