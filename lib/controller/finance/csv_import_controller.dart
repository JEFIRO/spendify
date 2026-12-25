import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/services/csv_import_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:spendify/controller/plan_controller.dart';

class CsvImportController extends GetxController {
  final _fin = FinanceRepository();

  final carregando = false.obs;
  final importando = false.obs;

  final nomeArquivo = RxnString();
  final cabecalho = <String>[].obs;
  final linhasBrutas = <List<String>>[].obs;
  final mapa = const CsvMapa().obs;
  final linhas = <CsvLinha>[].obs;

  final contas = <AccountModel>[].obs;
  final contaId = RxnString();

  /// O extrato pode ser a fatura de um cartão. Preenchido, manda no lugar da
  /// conta.
  final cartoes = <CardModel>[].obs;
  final cartaoId = RxnString();

  CardModel? get cartao =>
      cartoes.firstWhereOrNull((c) => c.id == cartaoId.value);

  void escolherConta(String id) {
    cartaoId.value = null;
    contaId.value = id;
  }

  void escolherCartao(String id) => cartaoId.value = id;

  /// Quantas importações o cliente já fez neste mês.
  final importacoesNoMes = 0.obs;

  /// Hashes que já entraram antes, para não importar a mesma coisa duas vezes.
  final _jaImportados = <String>{};

  List<CsvLinha> get validas => linhas.where((l) => l.valida).toList();
  List<CsvLinha> get invalidas => linhas.where((l) => !l.valida).toList();
  List<CsvLinha> get novas =>
      validas.where((l) => !_jaImportados.contains(l.hash)).toList();

  /// As linhas da fatura com o que cada uma é. Vazio num extrato de conta.
  List<({CsvLinha linha, LinhaDaFatura tipo})> get _daFatura {
    if (cartao == null) return const [];
    final positivas = comprasVemPositivas(validas.map((l) => l.valor!));
    return [
      for (final l in novas)
        (
          linha: l,
          tipo: linhaDaFatura(l.valor!, l.descricao,
              comprasPositivas: positivas),
        ),
    ];
  }

  /// Pagamentos de fatura que a planilha do cartão traz e que não entram.
  int get pagamentosDeFora =>
      _daFatura.where((x) => x.tipo == LinhaDaFatura.pagamento).length;

  int get repetidas => validas.length - novas.length;

  /// O limite de importações do mês vem do plano, não de um número aqui.
  ///
  /// Antes era `>= 1` fixo: o critério 5 passava por coincidência, porque
  /// todo mundo era tratado como plano grátis — inclusive quem paga. Agora
  /// `null` quer dizer ilimitado, e é diferente de zero.
  bool get limiteAtingido {
    final limite = planoAtual().limiteCsvMes;
    if (limite == null) return false;
    return importacoesNoMes.value >= limite;
  }

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final agora = DateTime.now();
      final inicio = DateTime(agora.year, agora.month, 1);
      final (lidas, lidos, feitas, hashes) = await (
        _fin.accountsWithBalance(),
        _fin.cards(),
        supabaseC
            .from('csv_imports')
            .select('id')
            .gte('imported_at', inicio.toIso8601String()),
        supabaseC.from('sms_imported_hashes').select('sms_hash'),
      ).wait;
      contas.value = lidas;
      contaId.value = contas.isEmpty ? null : contas.first.id;
      cartoes.value = lidos;
      importacoesNoMes.value = feitas.length;
      _jaImportados
        ..clear()
        ..addAll([
          for (final h in hashes)
            if (h['sms_hash'] != null) h['sms_hash'] as String,
        ]);
    } catch (e) {
      debugPrint('CsvImportController.carregar: $e');
    } finally {
      carregando.value = false;
    }
  }

  /// Escolhe a planilha e já interpreta o que der.
  Future<void> escolherArquivo() async {
    try {
      final arquivo = await FilePicker.pickFile(
        dialogTitle: 'Escolha o extrato',
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
      if (arquivo == null) return;

      final relogio = Stopwatch()..start();
      final conteudo = _decodificar(await arquivo.readAsBytes());
      nomeArquivo.value = arquivo.name;
      // "fatura-cartao-1234.csv" já diz de qual cartão é.
      cartaoId.value =
          cartaoPeloFinal(arquivo.name.replaceAll('_', ' '), cartoes)?.id;
      final lidas = CsvImportService.ler(conteudo);
      if (lidas.isEmpty) {
        CustomToast.errorToast('Vazio', 'A planilha não tem linhas.');
        return;
      }

      linhasBrutas.value = lidas;
      cabecalho.value = lidas.first;
      mapa.value = CsvImportService.sugerirColunas(lidas.first);
      reinterpretar();
      _registrarLeitura(relogio.elapsedMilliseconds);

      if (!mapa.value.completo) {
        CustomToast.errorToast('Diga quais são as colunas',
            'Não reconheci o cabeçalho desta planilha.');
      }
    } catch (e, pilha) {
      AuditLogger.registrar('importacao',
          ok: false, dados: {'fonte': 'csv', 'motivo': 'formato'});
      AuditLogger.erro(e, pilha);
      debugPrint('CsvImportController.escolherArquivo: $e');
      CustomToast.errorToast('Erro', 'Não consegui abrir a planilha.');
    }
  }

  /// Só contagens: nem o nome do arquivo nem o texto de uma linha saem daqui.
  void _registrarLeitura(int ms) {
    int com(String problema) =>
        linhas.where((l) => l.problema == problema).length;
    AuditLogger.registrar('importacao',
        ok: mapa.value.completo,
        ms: ms,
        dados: {
          'fonte': 'csv',
          'linhas': linhas.length,
          'linhas_com_erro': invalidas.length,
          'erros_data': com(CsvImportService.dataNaoEntendida),
          'erros_valor': com(CsvImportService.valorNaoEntendido),
          'ignoradas_repetidas': repetidas,
          if (!mapa.value.completo) 'motivo': 'formato',
        });
  }

  /// Extrato de banco brasileiro costuma vir em Latin-1, não em UTF-8.
  /// Lido como UTF-8, "Alimentação" chega quebrado — ou não chega.
  static String _decodificar(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  void escolherColuna(String campo, int? indice) {
    mapa.value = switch (campo) {
      'data' => mapa.value.copyWith(data: indice),
      'valor' => mapa.value.copyWith(valor: indice),
      _ => mapa.value.copyWith(descricao: indice),
    };
    reinterpretar();
  }

  void reinterpretar() {
    linhas.value =
        CsvImportService.interpretar(linhasBrutas, mapa.value);
  }

  /// Grava tudo como **pendente**.
  ///
  /// A prévia editável que o PRD pede é a tela "A confirmar": lá cada linha
  /// pode ser ajustada ou descartada antes de valer. Duplicar aquilo aqui
  /// seria manter duas telas com a mesma regra, e a hora de errar é quando
  /// as duas discordam.
  Future<void> importar() => audited('importar_csv', () async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;

    if (limiteAtingido) {
      final p = planoAtual().plano.value;
      CustomToast.errorToast(
          'Limite do plano ${p.nome}',
          p.limiteCsvMes == 1
              ? 'Você já importou uma planilha este mês.'
              : 'Você já importou ${p.limiteCsvMes} planilhas este mês.');
      return;
    }

    final aEnviar = novas;
    if (aEnviar.isEmpty) {
      CustomToast.errorToast('Nada novo', 'Tudo nesta planilha já entrou.');
      return;
    }

    importando.value = true;
    try {
      final linhas = _comoMovimentacoes(uid, aEnviar);
      if (linhas.isEmpty) {
        CustomToast.errorToast('Nada a importar',
            'A planilha só tem pagamentos de fatura. Registre-os em "Pagar '
            'fatura", na tela do cartão.');
        return;
      }
      await TransactionRepository(_fin).importar(linhas);

      // Daqui em diante as linhas já estão no banco. Se o resto falhar, tentar
      // de novo não pode gravar tudo outra vez.
      final marcas = {for (final l in aEnviar) l.hash};
      _jaImportados.addAll(marcas);

      await (
        // Marca os hashes para a próxima importação não repetir. Duas linhas
        // iguais na planilha são duas movimentações com uma marca só.
        supabaseC.from('sms_imported_hashes').upsert([
          for (final m in marcas) {'user_id': uid, 'sms_hash': m},
        ], onConflict: 'user_id,sms_hash', ignoreDuplicates: true),
        supabaseC.from('csv_imports').insert({
          'user_id': uid,
          'file_name': nomeArquivo.value,
          'row_count': linhas.length,
        }),
      ).wait;

      importacoesNoMes.value += 1;

      CustomToast.successToast('Esperando você',
          '${linhas.length} foram para "A confirmar". '
          'Nada entrou no saldo ainda.');
      limpar();
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('CsvImportController.importar: $e');
      CustomToast.errorToast('Erro ao importar', e.toString());
    } finally {
      importando.value = false;
    }
  });

  List<TransactionModel> _comoMovimentacoes(
      String uid, List<CsvLinha> aEnviar) {
    TransactionModel linha(CsvLinha l,
            {required bool despesa, String? conta, String? cartao}) =>
        TransactionModel(
          userId: uid,
          amount: l.valor!.abs(),
          description: l.descricao,
          type: despesa ? 'expense' : 'income',
          category: 'Outros',
          date: l.data!,
          accountId: conta,
          cardId: cartao,
          paymentMethod: cartao != null
              ? 'credit'
              : conta == null
                  ? null
                  : 'debit',
          source: 'csv',
          confirmationStatus: 'pending',
        );

    final escolhido = cartao;
    if (escolhido == null) {
      return [
        for (final l in aEnviar)
          // O sinal do extrato diz o que é: negativo saiu, positivo entrou.
          linha(l, despesa: l.valor! < 0, conta: contaId.value),
      ];
    }
    return [
      for (final x in _daFatura)
        if (x.tipo != LinhaDaFatura.pagamento)
          linha(
            x.linha,
            despesa: x.tipo == LinhaDaFatura.compra,
            // A fatura traz também os cartões adicionais, cada um com o final
            // dele na linha.
            cartao: (cartaoPeloFinal(x.linha.bruto, cartoes) ?? escolhido).id,
          ),
    ];
  }

  void limpar() {
    nomeArquivo.value = null;
    cabecalho.clear();
    linhasBrutas.clear();
    linhas.clear();
    mapa.value = const CsvMapa();
  }
}
