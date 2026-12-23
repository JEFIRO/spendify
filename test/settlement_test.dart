// Os cinco casos que a efetivação não pode errar.
//
// O banco fica de fora: a decisão é pura, e a execução é checada contra um
// gateway de mentira que imita o que as funções do Postgres fazem. Assim o
// teste cobre o contrato — o que entra, o que sai, o que volta no desfazer —
// sem depender de rede.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/data/repositories/settlement_repository.dart';

/// Imita settle_transaction/unsettle_transaction em memória, com a mesma
/// semântica: 'mover' apaga a origem, cria outra linha e guarda a apagada.
class BancoDeMentira implements SettlementGateway {
  BancoDeMentira(this.hoje, List<TransactionModel> linhas) {
    for (final l in linhas) {
      this.linhas[l.id!] = l;
    }
  }

  final DateTime hoje;
  final linhas = <String, TransactionModel>{};
  final _apagadas = <String, TransactionModel>{};
  var _proximoId = 1000;

  @override
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo) async {
    final origem = linhas[id]!;
    final vencimento = origem.dueDate ?? origem.date;

    if (modo == ModoDeEfetivacao.mover) {
      linhas.remove(id);
      final novoId = 'nova-${_proximoId++}';
      final nova = TransactionModel(
        id: novoId,
        userId: origem.userId,
        amount: origem.amount,
        description: origem.description,
        type: origem.type,
        category: origem.category,
        subcategory: origem.subcategory,
        tags: origem.tags,
        notes: origem.notes,
        date: hoje,
        dueDate: vencimento,
        settledDate: hoje,
        accountId: origem.accountId,
        confirmationStatus: 'confirmed',
      );
      linhas[novoId] = nova;
      _apagadas[novoId] = origem;
      return nova;
    }

    final quando = modo == ModoDeEfetivacao.vencimento ? vencimento : hoje;
    final nova = origem.copyWith(
      date: quando,
      confirmationStatus: 'confirmed',
    );
    // copyWith carrega settledDate adiante; aqui ela passa a valer.
    final comData = TransactionModel(
      id: nova.id,
      userId: nova.userId,
      amount: nova.amount,
      description: nova.description,
      type: nova.type,
      category: nova.category,
      subcategory: nova.subcategory,
      tags: nova.tags,
      notes: nova.notes,
      date: quando,
      dueDate: vencimento,
      settledDate: quando,
      accountId: nova.accountId,
      confirmationStatus: 'confirmed',
    );
    linhas[id] = comData;
    return comData;
  }

  @override
  Future<TransactionModel> desfazer(String id) async {
    final apagada = _apagadas.remove(id);
    if (apagada != null) {
      linhas.remove(id);
      linhas[apagada.id!] = apagada;
      return apagada;
    }
    final atual = linhas[id]!;
    final volta = TransactionModel(
      id: atual.id,
      userId: atual.userId,
      amount: atual.amount,
      description: atual.description,
      type: atual.type,
      category: atual.category,
      subcategory: atual.subcategory,
      tags: atual.tags,
      notes: atual.notes,
      date: atual.dueDate ?? atual.date,
      dueDate: atual.dueDate,
      accountId: atual.accountId,
      confirmationStatus: 'pending',
    );
    linhas[id] = volta;
    return volta;
  }

  @override
  Future<TransactionModel> refazer(
          String id, TransactionModel efetivada) async =>
      linhas[id] = efetivada;

  @override
  Future<TransactionModel?> efetivadaDe(String id) async =>
      linhas[id]?.confirmationStatus == 'confirmed' ? linhas[id] : null;

  @override
  Future<TransactionModel?> pendente(String id) async =>
      linhas[id]?.confirmationStatus == 'pending' ? linhas[id] : null;
}

TransactionModel _receita({
  required String id,
  required DateTime vencimento,
}) =>
    TransactionModel(
      id: id,
      userId: 'u1',
      amount: 800,
      description: 'Salário Q',
      type: 'income',
      category: 'Salário',
      subcategory: 'Mensal',
      date: vencimento,
      dueDate: vencimento,
      accountId: 'conta-1',
      confirmationStatus: 'pending',
    );

void main() {
  final hoje = DateTime(2026, 12, 21);
  final dezembro = DateTime(2026, 12);

  group('situação', () {
    test('vencida e não confirmada é atrasada', () {
      expect(
        situacaoDe(
            confirmada: false, vencimento: DateTime(2026, 11, 28), hoje: hoje),
        Situacao.atrasada,
      );
      expect(
        diasDeAtraso(vencimento: DateTime(2026, 11, 28), hoje: hoje),
        23,
      );
    });

    test('vence hoje ainda é pendente, não atrasada', () {
      expect(
        situacaoDe(confirmada: false, vencimento: hoje, hoje: hoje),
        Situacao.pendente,
      );
      expect(diasDeAtraso(vencimento: hoje, hoje: hoje), 0);
    });

    test('confirmada é efetivada, mesmo vencida', () {
      expect(
        situacaoDe(
            confirmada: true, vencimento: DateTime(2026, 1, 1), hoje: hoje),
        Situacao.efetivada,
      );
    });
  });

  group('decisão', () {
    test('1) vencimento no mês de hoje efetiva direto', () {
      final plano = decidirEfetivacao(
        vencimento: DateTime(2026, 12, 13),
        hoje: hoje,
        ehFixa: true,
      );
      expect(plano, isA<EfetivarDireto>());
      expect((plano as EfetivarDireto).modo, ModoDeEfetivacao.agora);
    });

    test('2) vencimento em outro mês pergunta antes', () {
      final plano = decidirEfetivacao(
        vencimento: DateTime(2026, 11, 28),
        hoje: hoje,
        ehFixa: true,
      );
      expect(plano, isA<PerguntarOndeContabilizar>());
      final p = plano as PerguntarOndeContabilizar;
      expect(p.mesDeVencimento, DateTime(2026, 11));
      expect(p.mesSelecionado, dezembro);
      expect(p.modoDoMesCorrente, ModoDeEfetivacao.mover);
    });

    test('vencimento no mês da tela não pergunta, e conta nesse mês', () {
      // Era o buraco: a receita de Janeiro, aberta em Janeiro, efetivada no
      // modo "agora" ia parar em Dezembro sem ninguém perguntar nada. Sem
      // pergunta, ela tem de ficar onde o cliente a vê.
      final plano = decidirEfetivacao(
        vencimento: DateTime(2027, 1, 5),
        hoje: hoje,
        ehFixa: true,
        mesNaTela: DateTime(2027, 1),
      );
      expect(plano, isA<EfetivarDireto>());
      expect((plano as EfetivarDireto).modo, ModoDeEfetivacao.vencimento);
    });

    test('vencimento em mês futuro, com outro mês na tela, pergunta', () {
      final plano = decidirEfetivacao(
        vencimento: DateTime(2027, 1, 5),
        hoje: hoje,
        ehFixa: true,
        mesNaTela: dezembro,
      );
      expect(plano, isA<PerguntarOndeContabilizar>());
      expect((plano as PerguntarOndeContabilizar).mesDeVencimento,
          DateTime(2027, 1));
    });

    test('fora de uma série, contabilizar no mês corrente não move nada', () {
      final plano = decidirEfetivacao(
        vencimento: DateTime(2026, 11, 28),
        hoje: hoje,
        ehFixa: false,
      ) as PerguntarOndeContabilizar;
      expect(plano.modoDoMesCorrente, ModoDeEfetivacao.agora);
    });
  });

  group('execução', () {
    test('3) "contabilizar no vencimento" conta no mês de origem', () async {
      final vencimento = DateTime(2026, 11, 28);
      final banco = BancoDeMentira(hoje, [
        _receita(id: 'a', vencimento: vencimento),
      ]);

      final r = await banco.efetivar('a', ModoDeEfetivacao.vencimento);

      expect(r.id, 'a', reason: 'nada foi movido');
      expect(r.confirmationStatus, 'confirmed');
      expect(r.settledDate, vencimento);
      expect(
        mesContabilizado(
            modo: ModoDeEfetivacao.vencimento,
            vencimento: vencimento,
            hoje: hoje),
        DateTime(2026, 11),
      );
      expect(banco.linhas.length, 1);
    });

    test('4) "contabilizar no mês" em fixa tira a ocorrência e cria a nova',
        () async {
      final vencimento = DateTime(2026, 11, 28);
      final banco = BancoDeMentira(hoje, [
        _receita(id: 'a', vencimento: vencimento),
      ]);

      final r = await banco.efetivar('a', ModoDeEfetivacao.mover);

      expect(banco.linhas.containsKey('a'), isFalse,
          reason: 'a ocorrência de novembro saiu');
      expect(r.id, isNot('a'));
      expect(r.settledDate, hoje);
      expect(r.dueDate, vencimento, reason: 'a origem continua registrada');
      expect(r.amount, 800);
      expect(r.description, 'Salário Q');
      expect(r.subcategory, 'Mensal');
      expect(
        mesContabilizado(
            modo: ModoDeEfetivacao.mover, vencimento: vencimento, hoje: hoje),
        dezembro,
      );
      expect(banco.linhas.length, 1);
    });

    test('5) desfazer devolve tudo ao que era', () async {
      final vencimento = DateTime(2026, 11, 28);
      final banco = BancoDeMentira(hoje, [
        _receita(id: 'a', vencimento: vencimento),
      ]);

      final movida = await banco.efetivar('a', ModoDeEfetivacao.mover);
      final volta = await banco.desfazer(movida.id!);

      expect(volta.id, 'a', reason: 'a ocorrência voltou com o id que tinha');
      expect(volta.confirmationStatus, 'pending');
      expect(volta.date, vencimento);
      expect(banco.linhas.containsKey(movida.id), isFalse,
          reason: 'a linha criada sumiu junto');
      expect(banco.linhas.length, 1);
    });

    test('desfazer uma efetivação simples volta para pendente', () async {
      final vencimento = DateTime(2026, 12, 13);
      final banco = BancoDeMentira(hoje, [
        _receita(id: 'b', vencimento: vencimento),
      ]);

      await banco.efetivar('b', ModoDeEfetivacao.agora);
      final volta = await banco.desfazer('b');

      expect(volta.confirmationStatus, 'pending');
      expect(volta.settledDate, isNull);
      expect(volta.date, vencimento, reason: 'volta para a data de vencimento');
    });
  });
}
