// A regra da edição: o formulário aberto a partir de uma linha que já
// existe tem de mostrar aquela linha, e não dizer que houve mudança quando
// ninguém mudou nada.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';

TransactionModel linha({
  String descricao = 'Mercado do mês',
  double valor = 320.50,
  String categoria = 'Mercado',
  String? subcategoria = 'Supermercado',
  String status = 'confirmed',
  DateTime? data,
  DateTime? vencimento,
  DateTime? efetivacao,
  List<String> tags = const ['casa'],
  String? observacoes = 'com a lista da geladeira',
  String? contaId = 'conta-1',
}) =>
    TransactionModel(
      id: 'id-1',
      userId: 'user-1',
      amount: valor,
      description: descricao,
      type: 'expense',
      category: categoria,
      date: data ?? DateTime(2026, 12, 10),
      accountId: contaId,
      confirmationStatus: status,
      subcategory: subcategoria,
      notes: observacoes,
      tags: tags,
      dueDate: vencimento ?? DateTime(2026, 12, 10),
      settledDate: efetivacao,
    );

EntryFormController novoFormulario() {
  final f = EntryFormController(TransactionType.expense);
  f.onInit();
  return f;
}

void main() {
  test('1) abrir para editar mostra a linha como ela está', () {
    final f = novoFormulario();
    f.carregarDe(linha(efetivacao: DateTime(2026, 12, 11)));

    expect(f.ehEdicao, isTrue);
    expect(f.descricao.text, 'Mercado do mês');
    expect(f.centavos.value, 32050);
    expect(f.valor, 320.50);
    expect(f.categoria.value?.nome, 'Mercado');
    expect(f.subcategoria.value, 'Supermercado');
    expect(f.contaId.value, 'conta-1');
    expect(f.tags, ['casa']);
    expect(f.observacoes.text, 'com a lista da geladeira');
    expect(f.efetivada.value, isTrue);
    expect(f.vencimento.value, DateTime(2026, 12, 10));
    expect(f.efetivacao.value, DateTime(2026, 12, 11));
  });

  test('2) recém-aberta, a edição não tem alterações a descartar', () {
    final f = novoFormulario();
    f.carregarDe(linha());
    expect(f.temAlteracoes, isFalse);
  });

  test('3) mexer em qualquer campo conta como alteração', () {
    for (final mexer in <void Function(EntryFormController)>[
      (f) => f.descricao.text = 'outra coisa',
      (f) => f.definirValor(10),
      (f) => f.subcategoria.value = 'Feira',
      (f) => f.contaId.value = 'conta-2',
      (f) => f.tags.add('viagem'),
      (f) => f.observacoes.text = 'nota nova',
      (f) => f.vencimento.value = DateTime(2026, 12, 20),
      (f) => f.efetivada.value = false,
      (f) => f.definirEfetivacao(DateTime(2026, 12, 19)),
    ]) {
      final f = novoFormulario();
      f.carregarDe(linha());
      mexer(f);
      expect(f.temAlteracoes, isTrue);
    }
  });

  test('4) voltar ao valor original deixa de ser alteração', () {
    final f = novoFormulario();
    f.carregarDe(linha());
    f.definirValor(10);
    expect(f.temAlteracoes, isTrue);
    f.definirValor(320.50);
    expect(f.temAlteracoes, isFalse);
  });

  test('5) a pendente abre pelo vencimento, e não por uma efetivação', () {
    final f = novoFormulario();
    f.carregarDe(linha(
      status: 'pending',
      vencimento: DateTime(2027, 1, 5),
      data: DateTime(2027, 1, 5),
    ));

    expect(f.efetivada.value, isFalse);
    expect(f.vencimento.value, DateTime(2027, 1, 5));
    // É o vencimento que decide o mês enquanto ela não for efetivada.
    expect(f.dataDoMes, DateTime(2027, 1, 5));
  });

  test('6) efetivada, é a data da efetivação que decide o mês', () {
    final f = novoFormulario();
    f.carregarDe(linha(
      vencimento: DateTime(2026, 11, 28),
      efetivacao: DateTime(2026, 12, 3),
    ));
    expect(f.dataDoMes, DateTime(2026, 12, 3));
  });

  test('7) categoria que não está mais na lista não se perde', () {
    final f = novoFormulario();
    f.carregarDe(linha(categoria: 'Dízimo'));
    expect(f.categoria.value?.nome, 'Dízimo');
    expect(f.temAlteracoes, isFalse);
  });

  test('8) sem subcategoria, assume Outros', () {
    final f = novoFormulario();
    f.carregarDe(linha(subcategoria: null));
    expect(f.subcategoria.value, 'Outros');
  });

  test('9) numa edição a série fica de fora', () {
    final f = novoFormulario();
    f.carregarDe(linha());
    expect(f.repeticao.value, Repeticao.naoRecorrente);
    expect(f.ocorrencias, 1);
    // Sem parcelamento, o valor da ocorrência é o valor cheio.
    expect(f.valorDaOcorrencia, 320.50);
  });

  test('10) sem edição, o formulário novo segue a regra antiga', () {
    final f = novoFormulario();
    expect(f.ehEdicao, isFalse);
    expect(f.temAlteracoes, isFalse);
    f.definirValor(25);
    expect(f.temAlteracoes, isTrue);
  });

  group('com cartão', () {
    TransactionModel compra({String status = 'confirmed'}) => TransactionModel(
          id: 'id-2',
          userId: 'user-1',
          amount: 90,
          description: 'Tênis',
          type: 'expense',
          category: 'Compras',
          date: DateTime(2026, 12, 21),
          dueDate: DateTime(2027, 1, 28),
          cardId: 'cartao-1',
          confirmationStatus: status,
        );

    test('11) conta e cartão se excluem, nos dois sentidos', () {
      final f = novoFormulario();
      f.escolherContaId('conta-1');
      f.escolherCartaoId('cartao-1');
      expect((f.contaId.value, f.cartaoId.value), (null, 'cartao-1'));
      expect(f.faltando, isNot(contains('conta')));

      f.escolherContaId('conta-1');
      expect((f.contaId.value, f.cartaoId.value), ('conta-1', null));
    });

    test('12) a data que vale é a da compra, não a do pagamento', () {
      final f = novoFormulario();
      f.escolherCartaoId('cartao-1');
      f.vencimento.value = DateTime(2026, 12, 3);
      expect(f.efetivada.value, isTrue);
      expect(f.dataDoMes, DateTime(2026, 12, 3));
    });

    test('13) abrir uma compra do cartão não conta como mudança', () {
      final f = novoFormulario();
      f.carregarDe(compra());
      expect(f.cartaoId.value, 'cartao-1');
      expect(f.vencimento.value, DateTime(2026, 12, 21));
      expect(f.temAlteracoes, isFalse);
      f.escolherCartaoId('cartao-2');
      expect(f.temAlteracoes, isTrue);
    });

    test('14) trocar o cartão de uma pendente não a confirma', () {
      final f = novoFormulario();
      f.carregarDe(compra(status: 'pending'));
      f.escolherCartaoId('cartao-2');
      expect(f.efetivada.value, isFalse);
    });
  });
}
