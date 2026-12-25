// O estado do módulo "Contas" — um só, compartilhado pelas quatro telas e
// pelo card "Contas" da tela inicial.
//
// O mês NÃO mora aqui: ele mora no SelectedMonthController, o mesmo da tela
// inicial. Este controlador só escuta. Trocar o mês na lista de contas, nos
// detalhes ou na home recalcula tudo pelo mesmo caminho, e por isso as telas
// não têm como divergir.

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/le_do_banco.dart';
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

class AccountsMonthController extends GetxController with LeDoBanco {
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
  @override
  final RxBool carregando = false.obs;
  final RxBool salvando = false.obs;

  /// Cresce quando chega outro mês, para o AnimatedSwitcher animar a troca
  /// mesmo quando os números coincidem.
  final RxInt geracao = 0.obs;

  /// Cresce a cada leitura que chega, mude ela os saldos ou não: o extrato
  /// mostra também o que não mexe em conta, como a compra no cartão.
  final RxInt leituras = 0.obs;

  /// A última leitura pedida pela tela falhou.
  final RxBool falhou = false.obs;
  DateTime? _mesNaTela;

  DateTime get mesSelecionado => mes.mesSelecionado.value;

  @override
  void onInit() {
    super.onInit();
    // O mês já lido aparece junto com o da tela inicial, no mesmo quadro. O que
    // se lança em qualquer tela chega pelas mudanças.
    ever<DateTime>(mes.mesSelecionado, (_) {
      falhou.value = false;
      if (refazer()) jaMostra();
      carregar();
    });
    ever<int>(mes.cargas, (_) => carregar());
    Mudancas.instancia.aoMudar(refazer);
    carregar();
  }

  // ── Leitura ───────────────────────────────────────────────────────────────

  @override
  DateTime get assunto => mesSelecionado;

  @override
  Future<void> carregar() async {
    if (usuarioId != null) await super.carregar();
  }

  @override
  Future<Mostrar> ler() async {
    final alvo = mesSelecionado;
    final (lista, linhas) =
        await (_repo.contas(), _repo.historicoAteOFimDe(alvo)).wait;
    return () {
      if (!listEquals(lista, contas)) contas.assignAll(lista);
      _mostrar(alvo, linhas);
      falhou.value = false;
      leituras.value++;
    };
  }

  @override
  void aoFalhar(Object erro) {
    falhou.value = true;
    CustomToast.errorToast('Erro', 'Não foi possível carregar as contas.');
  }

  void _mostrar(DateTime mes, List<Transaction> linhas) {
    if (!listEquals(linhas, historico)) historico.assignAll(linhas);
    if (mes == _mesNaTela) return;
    _mesNaTela = mes;
    geracao.value++;
  }

  /// O cliente mudou um lançamento, ou voltou a um mês já lido: os saldos mudam
  /// no mesmo quadro, sem rede. Falso quando o mês não está em memória.
  bool refazer() {
    final linhas = AccountsRepository.recalcular(mesSelecionado);
    if (linhas == null) return false;
    _mostrar(mesSelecionado, linhas);
    return true;
  }

  /// Esquece tudo ao sair da conta: este controlador sobrevive ao logout, e
  /// quem entrar depois não pode ver o saldo de quem saiu.
  @override
  void limpar() {
    super.limpar();
    AccountsRepository.esquecer();
    _mesNaTela = null;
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
      // Nasce no fim da ordem: conta nova não se mete no meio da lista.
      final salva = conta.id == null
          ? await _repo.criar(conta.copyWith(ordem: contas.length))
          : await _repo.atualizar(conta);
      contas.assignAll([
        for (final c in contas)
          if (c.id == salva.id)
            salva
          else
            // Padrão é uma só.
            salva.padrao ? c.copyWith(padrao: false) : c,
        if (porId(salva.id) == null) salva,
      ]);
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
    await mudar(
      contas,
      (atual) => [
        for (final c in atual)
          if (c.id != conta.id) c,
      ],
      gravar: () => _repo.arquivar(conta.id!),
      falhou: 'Não foi possível arquivar ${conta.nome}.',
      deu: () =>
          CustomToast.successToast('Pronto', '${conta.nome} foi arquivada.'),
    );
  }

  Future<void> excluir(Account conta) async {
    if (conta.id == null) return;
    await mudar(
      contas,
      (atual) => [
        for (final c in atual)
          if (c.id != conta.id) c,
      ],
      gravar: () => _repo.excluir(conta.id!),
      falhou: 'Não foi possível excluir ${conta.nome}.',
      deu: () =>
          CustomToast.successToast('Pronto', '${conta.nome} foi excluída.'),
    );
  }

  Future<void> definirPadrao(Account conta) async {
    if (conta.id == null) return;
    await mudar(
      contas,
      (atual) => [
        for (final c in atual) c.copyWith(padrao: c.id == conta.id),
      ],
      gravar: () => _repo.definirPadrao(conta.id!),
      falhou: 'Não foi possível definir a conta padrão.',
    );
  }

  /// Ajuste de saldo: o usuário diz quanto a conta tem hoje e a diferença vai
  /// para o saldo inicial. Nenhuma movimentação é inventada — é a única forma
  /// de corrigir sem sujar o extrato.
  Future<void> ajustarSaldo(Account conta, double saldoDesejado) async {
    if (conta.id == null) return;
    final diferenca = saldoDesejado - resumoDe(conta).saldoFinal;
    if (diferenca == 0) return;
    final inicial = conta.saldoInicial + diferenca;
    await mudar(
      contas,
      (atual) => [
        for (final c in atual)
          c.id == conta.id ? c.copyWith(saldoInicial: inicial) : c,
      ],
      gravar: () => _repo.ajustarSaldoInicial(conta.id!, inicial),
      falhou: 'Não foi possível ajustar o saldo de ${conta.nome}.',
      deu: () => CustomToast.successToast('Pronto', 'Saldo ajustado.'),
    );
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

  Future<void> reordenar(List<Account> naNovaOrdem) => mudar(
        contas,
        (_) => [
          for (var i = 0; i < naNovaOrdem.length; i++)
            naNovaOrdem[i].copyWith(ordem: i),
        ],
        gravar: () => _repo.reordenar(naNovaOrdem),
        falhou: 'Não foi possível salvar a ordem.',
      );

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
