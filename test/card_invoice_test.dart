// As regras da fatura do cartão, sem banco e sem tela.
//
// O briefing pede a atribuição da fatura nos dias em volta do fechamento; o
// resto cobre o que daria prejuízo se quebrasse calado: pagar duas vezes,
// contar o saldo que rolou em dobro, ou uma parcela que some.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';

DateTime d(int ano, int mes, int dia, [int hora = 0]) =>
    DateTime(ano, mes, dia, hora);

CardModel cartao({
  String id = 'c',
  int fecha = 20,
  int vence = 28,
  double? limite = 1000,
  String? last4,
  bool ignorar = false,
  bool arquivado = false,
}) =>
    CardModel(
      id: id,
      userId: 'u',
      name: 'Cartão $id',
      creditLimit: limite,
      closingDay: fecha,
      dueDay: vence,
      last4: last4,
      ignoreInTotals: ignorar,
      archived: arquivado,
    );

CardInvoiceModel gravada(String id, DateTime ref, DateTime fecha, DateTime vence,
        {String cartao = 'c', double? minimo}) =>
    CardInvoiceModel(
      id: id,
      userId: 'u',
      cardId: cartao,
      referenceMonth: ref,
      closingDate: fecha,
      dueDate: vence,
      minimumPayment: minimo,
    );

var _n = 0;

TransactionModel compra(
  double valor,
  DateTime data, {
  String? fatura,
  String cartao = 'c',
  String tipo = 'expense',
  String categoria = 'Compras',
  bool pendente = false,
  int? parcela,
  int? de,
  String? serie,
}) =>
    TransactionModel(
      id: 't${_n++}',
      userId: 'u',
      amount: valor,
      description: 'Compra',
      type: tipo,
      category: categoria,
      date: data,
      cardId: cartao,
      cardInvoiceId: fatura,
      confirmationStatus: pendente ? 'pending' : 'confirmed',
      installmentNumber: parcela,
      installmentsTotal: de,
      installmentPurchaseId: serie,
    );

TransactionModel pagamento(double valor, DateTime data, String fatura) =>
    TransactionModel(
      id: 'p${_n++}',
      userId: 'u',
      amount: valor,
      description: 'Pagamento de fatura',
      type: 'transfer',
      category: 'Transferência',
      date: data,
      accountId: 'conta',
      cardInvoiceId: fatura,
      transferGroupId: 'g$_n',
      flow: 'out',
      source: 'invoice_payment',
    );

void main() {
  group('a fatura de uma compra', () {
    final c = cartao(fecha: 20, vence: 28);

    test('antes do fechamento entra na fatura que fecha no mês', () {
      expect(invoiceFor(c, d(2026, 5, 19)).fechamento, d(2026, 5, 20));
    });

    test('no dia do fechamento ainda entra, a qualquer hora', () {
      expect(invoiceFor(c, d(2026, 5, 20)).fechamento, d(2026, 5, 20));
      expect(invoiceFor(c, d(2026, 5, 20, 23)).fechamento, d(2026, 5, 20));
    });

    test('no dia seguinte vai para a próxima', () {
      expect(invoiceFor(c, d(2026, 5, 21)).fechamento, d(2026, 6, 20));
    });

    test('a regra do dia do fechamento é configurável', () {
      expect(invoiceFor(c, d(2026, 5, 20), noDiaEntra: false).fechamento,
          d(2026, 6, 20));
      expect(invoiceFor(c, d(2026, 5, 19), noDiaEntra: false).fechamento,
          d(2026, 5, 20));
    });

    test('depois do fechamento de dezembro cai em janeiro do outro ano', () {
      final f = invoiceFor(c, d(2026, 12, 21));
      expect(f.referencia, d(2027, 1, 1));
      expect(f.vencimento, d(2027, 1, 28));
    });
  });

  group('vencimento', () {
    test('dia maior que o do fechamento vence no mesmo mês', () {
      expect(cicloDaReferencia(cartao(fecha: 5, vence: 15), d(2026, 5, 1))
          .vencimento, d(2026, 5, 15));
    });

    test('dia menor vence no mês seguinte ao do fechamento', () {
      expect(cicloDaReferencia(cartao(fecha: 27, vence: 5), d(2026, 12, 1))
          .vencimento, d(2027, 1, 5));
    });

    test('dia igual também vence no mês seguinte', () {
      expect(cicloDaReferencia(cartao(fecha: 10, vence: 10), d(2026, 5, 1))
          .vencimento, d(2026, 6, 10));
    });

    test('dias 29 a 31 em mês curto usam o último dia', () {
      final c = cartao(fecha: 31, vence: 30);
      final fev = cicloDaReferencia(c, d(2027, 2, 1));
      expect(fev.fechamento, d(2027, 2, 28));
      expect(fev.vencimento, d(2027, 3, 30));
      expect(cicloDaReferencia(c, d(2028, 2, 1)).fechamento, d(2028, 2, 29),
          reason: 'ano bissexto');
      expect(cicloDaReferencia(c, d(2027, 1, 1)).vencimento, d(2027, 2, 28));
      expect(invoiceFor(c, d(2027, 2, 28)).fechamento, d(2027, 2, 28));
      expect(invoiceFor(c, d(2027, 3, 1)).fechamento, d(2027, 3, 31));
    });

    test('a fatura do mês é a que VENCE nele', () {
      final c = cartao(fecha: 27, vence: 5);
      expect(cicloQueVenceEm(c, d(2027, 1, 1)).fechamento, d(2026, 12, 27));
      expect(
          cicloQueVenceEm(cartao(fecha: 5, vence: 15), d(2027, 1, 1)).fechamento,
          d(2027, 1, 5));
    });

    test('o melhor dia de compra é o seguinte ao fechamento', () {
      final f = cicloDaReferencia(cartao(fecha: 31, vence: 10), d(2026, 12, 1));
      expect(f.melhorDiaDeCompra, d(2027, 1, 1));
      expect(invoiceFor(cartao(fecha: 31, vence: 10), f.melhorDiaDeCompra)
          .referencia, d(2027, 1, 1));
    });
  });

  group('status', () {
    final c = cartao(fecha: 20, vence: 28);
    final f = gravada('f5', d(2026, 5, 1), d(2026, 5, 20), d(2026, 5, 28));
    FaturaDoCartao em(DateTime hoje, List<TransactionModel> txs) =>
        computeInvoice(c, txs, d(2026, 5, 1), faturas: [f], hoje: hoje);
    final txs = [compra(300, d(2026, 5, 10), fatura: 'f5')];

    test('aberta até o dia do fechamento, inclusive', () {
      expect(em(d(2026, 5, 19), txs).status, StatusDaFatura.aberta);
      expect(em(d(2026, 5, 20, 22), txs).status, StatusDaFatura.aberta);
    });

    test('fechada do dia seguinte até o dia do vencimento, inclusive', () {
      expect(em(d(2026, 5, 21), txs).status, StatusDaFatura.fechada);
      expect(em(d(2026, 5, 28, 23), txs).status, StatusDaFatura.fechada);
    });

    test('vencida no dia seguinte ao vencimento', () {
      expect(em(d(2026, 5, 29), txs).status, StatusDaFatura.vencida);
    });

    test('paga quando o pagamento cobre o total, mesmo atrasado', () {
      final pagas = [...txs, pagamento(300, d(2026, 5, 30), 'f5')];
      final r = em(d(2026, 6, 1), pagas);
      expect(r.status, StatusDaFatura.paga);
      expect(r.aPagar, 0);
    });

    test('parcial quando cobre só um pedaço', () {
      final r = em(d(2026, 5, 25), [...txs, pagamento(100, d(2026, 5, 24), 'f5')]);
      expect(r.status, StatusDaFatura.parcial);
      expect(r.aPagar, closeTo(200, 0.001));
    });

    test('fatura vazia nunca vence', () {
      final r = em(d(2026, 7, 1), const []);
      expect(r.status, StatusDaFatura.fechada);
      expect(r.podePagar, isFalse);
    });

    test('centavos somados em ponto flutuante não impedem o "paga"', () {
      final r = em(d(2026, 5, 25), [
        for (var i = 0; i < 10; i++)
          compra(0.1, d(2026, 5, 10), fatura: 'f5'),
        pagamento(1, d(2026, 5, 24), 'f5'),
      ]);
      expect(r.status, StatusDaFatura.paga);
    });
  });

  group('o que sobrou passa para a próxima', () {
    final c = cartao(fecha: 20, vence: 28);
    final mai = gravada('f5', d(2026, 5, 1), d(2026, 5, 20), d(2026, 5, 28));
    final jun = gravada('f6', d(2026, 6, 1), d(2026, 6, 20), d(2026, 6, 28));
    final base = [
      compra(300, d(2026, 5, 10), fatura: 'f5'),
      compra(50, d(2026, 6, 10), fatura: 'f6'),
    ];
    FaturaDoCartao ver(int mes, List<TransactionModel> txs, DateTime hoje) =>
        computeInvoice(c, txs, d(2026, mes, 1), faturas: [mai, jun], hoje: hoje);

    test('pagamento parcial rola o restante', () {
      final txs = [...base, pagamento(100, d(2026, 5, 25), 'f5')];
      final r = ver(6, txs, d(2026, 6, 1));
      expect(r.saldoAnterior, closeTo(200, 0.001));
      expect(r.total, closeTo(250, 0.001));
    });

    test('fechada e ainda no prazo não rola: vai ser paga nela mesma', () {
      expect(ver(6, base, d(2026, 5, 25)).saldoAnterior, 0);
    });

    test('vencida sem pagamento rola inteira', () {
      expect(ver(6, base, d(2026, 5, 29)).saldoAnterior, closeTo(300, 0.001));
    });

    test('desfazer o pagamento é só tirá-lo da lista', () {
      final pago = pagamento(300, d(2026, 5, 25), 'f5');
      expect(ver(5, [...base, pago], d(2026, 5, 26)).status,
          StatusDaFatura.paga);
      final desfeito = ver(5, base, d(2026, 5, 26));
      expect(desfeito.status, StatusDaFatura.fechada);
      expect(desfeito.aPagar, closeTo(300, 0.001));
    });

    test('depois que a próxima fecha, o restante só se paga nela', () {
      final txs = [...base, pagamento(100, d(2026, 5, 25), 'f5')];
      final hoje = d(2026, 6, 22);
      expect(ver(5, txs, hoje).aPagar, 0);
      expect(ver(5, txs, hoje).rolou, isTrue);
      expect(ver(6, txs, hoje).aPagar, closeTo(250, 0.001));
    });

    test('pagar a próxima inteira quita também a que rolou', () {
      final txs = [...base, pagamento(350, d(2026, 6, 25), 'f6')];
      final hoje = d(2026, 6, 26);
      expect(ver(6, txs, hoje).status, StatusDaFatura.paga);
      expect(ver(5, txs, hoje).status, StatusDaFatura.paga);
      expect(ver(5, txs, hoje).aPagar, 0);
    });

    test('o saldo atravessa um mês sem compra nenhuma', () {
      final r = computeInvoice(
        c,
        [compra(300, d(2026, 5, 10), fatura: 'f5')],
        d(2026, 7, 1),
        faturas: [mai],
        hoje: d(2026, 7, 5),
      );
      expect(r.saldoAnterior, closeTo(300, 0.001));
    });

    test('crédito de estorno maior que a fatura também passa', () {
      final txs = [
        compra(100, d(2026, 5, 10), fatura: 'f5'),
        compra(130, d(2026, 5, 12), fatura: 'f5', tipo: 'income'),
        compra(50, d(2026, 6, 10), fatura: 'f6'),
      ];
      final r = ver(6, txs, d(2026, 6, 22));
      expect(r.saldoAnterior, closeTo(-30, 0.001));
      expect(r.aPagar, closeTo(20, 0.001));
    });
  });

  group('composição da fatura', () {
    test('compras, parcelas, encargos e estornos ficam separados', () {
      final c = cartao();
      final f = gravada('f5', d(2026, 5, 1), d(2026, 5, 20), d(2026, 5, 28));
      final r = computeInvoice(
        c,
        [
          compra(100, d(2026, 5, 2), fatura: 'f5'),
          compra(40, d(2026, 5, 3), fatura: 'f5', parcela: 3, de: 10),
          compra(7, d(2026, 5, 4), fatura: 'f5', categoria: 'Juros e multas'),
          compra(25, d(2026, 5, 5), fatura: 'f5', tipo: 'income'),
          compra(999, d(2026, 5, 6), fatura: 'f5', pendente: true),
        ],
        d(2026, 5, 1),
        faturas: [f],
        hoje: d(2026, 5, 10),
      );
      expect(r.compras, 100);
      expect(r.parcelas, 40);
      expect(r.encargos, 7);
      expect(r.estornos, 25);
      expect(r.total, closeTo(122, 0.001));
      expect(r.aConfirmar, 999, reason: 'a confirmar aparece e não soma');
      expect(r.lancamentos, hasLength(5));
    });

    test('compra sem fatura gravada entra pela data', () {
      final r = computeInvoice(cartao(), [compra(80, d(2026, 5, 21))],
          d(2026, 6, 1), hoje: d(2026, 5, 22));
      expect(r.total, 80);
    });

    test('lançamento de outro cartão não entra', () {
      final r = computeInvoice(
          cartao(), [compra(80, d(2026, 5, 10), cartao: 'outro')],
          d(2026, 5, 1), hoje: d(2026, 5, 12));
      expect(r.total, 0);
    });

    test('o mínimo informado vem da fatura gravada', () {
      final f = gravada('f5', d(2026, 5, 1), d(2026, 5, 20), d(2026, 5, 28),
          minimo: 45);
      final r = computeInvoice(cartao(), const [], d(2026, 5, 1),
          faturas: [f], hoje: d(2026, 5, 12));
      expect(r.minimo, 45);
    });
  });

  group('compra parcelada', () {
    test('uma por fatura, em faturas seguidas', () {
      final fila = ciclosDasParcelas(
          cartao(fecha: 20, vence: 28), d(2026, 11, 21), 3);
      expect(fila.map((c) => c.vencimento),
          [d(2026, 12, 28), d(2027, 1, 28), d(2027, 2, 28)]);
    });

    test('mês curto não junta duas parcelas na mesma fatura', () {
      final fila =
          ciclosDasParcelas(cartao(fecha: 28, vence: 10), d(2027, 1, 31), 4);
      expect(fila.map((c) => c.referencia).toSet(), hasLength(4));
      expect(fila.first.referencia, d(2027, 2, 1));
      expect(fila[1].referencia, d(2027, 3, 1));
    });

    test('as futuras aparecem como previsto e tomam o limite', () {
      final c = cartao();
      final txs = [
        for (var i = 0; i < 3; i++)
          compra(100, d(2026, 5 + i, 10), parcela: i + 1, de: 3, serie: 's'),
      ];
      final cadeia =
          faturasDoCartao(c, txs, ate: d(2026, 5, 1), hoje: d(2026, 5, 12));
      final maio = faturaQueVenceEm(c, cadeia, d(2026, 5, 1));
      expect(maio.total, 100);
      expect(parcelasSeguintes(cadeia, maio).map((p) => p.valor), [100, 100]);
      expect(computeLimit(c, txs).usado, 300);
    });
  });

  group('limite', () {
    final f = gravada('f5', d(2026, 5, 1), d(2026, 5, 20), d(2026, 5, 28));

    test('soma compras e parcelas, tira estornos e pagamentos', () {
      final l = computeLimit(
        cartao(limite: 1000),
        [
          compra(500, d(2026, 5, 2), fatura: 'f5'),
          compra(50, d(2026, 5, 3), fatura: 'f5', tipo: 'income'),
          compra(80, d(2026, 5, 3), fatura: 'f5', pendente: true),
          pagamento(100, d(2026, 5, 25), 'f5'),
        ],
        faturas: [f],
      );
      expect(l.usado, closeTo(350, 0.001));
      expect(l.disponivel, closeTo(650, 0.001));
      expect(l.fracao, closeTo(0.35, 0.0001));
    });

    test('pagar a fatura inteira devolve o limite', () {
      final l = computeLimit(
        cartao(),
        [
          compra(500, d(2026, 5, 2), fatura: 'f5'),
          pagamento(500, d(2026, 5, 25), 'f5'),
        ],
        faturas: [f],
      );
      expect(l.usado, 0);
      expect(l.disponivel, 1000);
    });

    test('cartão estourado passa de 100%', () {
      final l = computeLimit(cartao(limite: 100), [compra(150, d(2026, 5, 2))]);
      expect(l.fracao, 1.5);
      expect(l.disponivel, -50);
    });

    test('sem limite informado não há fração', () {
      final l = computeLimit(cartao(limite: null), [compra(150, d(2026, 5, 2))]);
      expect(l.informado, isFalse);
      expect(l.fracao, 0);
    });

    test('o resumo ignora quem está fora dos totais', () {
      ({FaturaDoCartao fatura, LimiteDoCartao limite}) item(
              CardModel c, double usado) =>
          (
            fatura: computeInvoice(
                c, [compra(usado, d(2026, 5, 2), cartao: c.id!)],
                d(2026, 5, 1), hoje: d(2026, 5, 3)),
            limite: LimiteDoCartao(total: c.creditLimit, usado: usado),
          );
      final r = resumirCartoes([
        item(cartao(id: 'a', limite: 1000), 100),
        item(cartao(id: 'b', limite: null), 40),
        item(cartao(id: 'x', limite: 9000, ignorar: true), 700),
        item(cartao(id: 'y', limite: 9000, arquivado: true), 700),
      ]);
      expect(r.faturas, 140);
      expect(r.limite, 1000);
      expect(r.disponivel, 900,
          reason: 'o uso do cartão sem limite não come o limite dos outros');
    });
  });

  group('quando os dias do cartão mudam', () {
    final hoje = d(2026, 12, 22);

    test('a compra não entra em fatura que fechou antes dela', () {
      // Fechava dia 5 e passou para o dia 27: a fatura de dezembro já fechou.
      final dez =
          gravada('dez', d(2026, 12, 1), d(2026, 12, 5), d(2026, 12, 15));
      final c = cicloDaCompra(cartao(fecha: 27, vence: 5), d(2026, 12, 22),
          faturas: [dez]);
      expect(c.faturaId, isNull);
      expect(c.referencia, d(2027, 1, 1));
    });

    test('não nascem duas faturas vencendo no mesmo mês', () {
      // Fechava 27/vencia 5 e passou para 5/15: janeiro já tem a de 5/jan.
      final dez =
          gravada('dez', d(2026, 12, 1), d(2026, 12, 27), d(2027, 1, 5));
      final c = cicloDaCompra(cartao(fecha: 5, vence: 15), d(2026, 12, 29),
          faturas: [dez]);
      expect(c.vencimento, d(2027, 2, 15));
    });

    test('compra que ainda cabe na fatura gravada fica nela', () {
      final dez =
          gravada('dez', d(2026, 12, 1), d(2026, 12, 27), d(2027, 1, 5));
      final c = cicloDaCompra(cartao(fecha: 5, vence: 15), d(2026, 12, 23),
          faturas: [dez]);
      expect(c.faturaId, 'dez');
    });

    test('as abertas são refeitas e as fechadas ficam', () {
      final nov =
          gravada('nov', d(2026, 11, 1), d(2026, 11, 27), d(2026, 12, 5));
      final dez =
          gravada('dez', d(2026, 12, 1), d(2026, 12, 27), d(2027, 1, 5));
      final antiga = compra(10, d(2026, 11, 20), fatura: 'nov');
      final cedo = compra(20, d(2026, 12, 3), fatura: 'dez');
      final tarde = compra(30, d(2026, 12, 20), fatura: 'dez');
      final plano = replanejarFaturas(
        cartao(fecha: 5, vence: 15),
        faturas: [nov, dez],
        txs: [antiga, cedo, tarde],
        hoje: hoje,
      );
      expect(plano, hasLength(1), reason: 'nenhuma nasce já vencida');
      expect(plano.single.ciclo.fechamento, d(2027, 1, 5));
      expect(plano.single.lancamentos, [cedo.id, tarde.id]);
    });

    test('parcelas continuam uma por fatura', () {
      final fs = [
        gravada('a', d(2026, 12, 1), d(2026, 12, 27), d(2027, 1, 5)),
        gravada('b', d(2027, 1, 1), d(2027, 1, 27), d(2027, 2, 5)),
        gravada('c3', d(2027, 2, 1), d(2027, 2, 27), d(2027, 3, 5)),
      ];
      final txs = [
        compra(1, d(2026, 12, 10), fatura: 'a', parcela: 1, de: 3, serie: 's'),
        compra(1, d(2027, 1, 10), fatura: 'b', parcela: 2, de: 3, serie: 's'),
        compra(1, d(2027, 2, 10), fatura: 'c3', parcela: 3, de: 3, serie: 's'),
      ];
      final plano = replanejarFaturas(cartao(fecha: 5, vence: 15),
          faturas: fs, txs: txs, hoje: hoje);
      expect(plano.map((p) => p.lancamentos), [
        [txs[0].id],
        [txs[1].id],
        [txs[2].id],
      ]);
      expect(plano.first.ciclo.fechamento, d(2027, 1, 5));
    });

    test('fatura aberta que já recebeu pagamento não se mexe', () {
      final dez =
          gravada('dez', d(2026, 12, 1), d(2026, 12, 27), d(2027, 1, 5));
      final plano = replanejarFaturas(
        cartao(fecha: 5, vence: 15),
        faturas: [dez],
        txs: [
          compra(30, d(2026, 12, 20), fatura: 'dez'),
          pagamento(10, d(2026, 12, 21), 'dez'),
        ],
        hoje: hoje,
      );
      expect(plano, isEmpty);
    });
  });

  group('reconhecer o cartão pelo final', () {
    test('lê as formas que os bancos usam', () {
      for (final (texto, final4) in [
        ('Compra aprovada no cartao final 1234 PADARIA R\$ 25,90', '1234'),
        ('Cartão terminado em 9876: compra de R\$ 10,00', '9876'),
        ('Compra no cartao de credito 4321 aprovada', '4321'),
        ('NUBANK **** 5555 compra R\$ 12,00', '5555'),
        ('gastei 50 reais no cartão final 1 mercado', null),
        ('valor final 1234,56 na padaria', null),
        ('Pix recebido de R\$ 1.234,00', null),
      ]) {
        expect(finalDoCartao(texto), final4, reason: texto);
      }
    });

    test('só escolhe quando há um candidato', () {
      final a = cartao(id: 'a', last4: '1234');
      final b = cartao(id: 'b', last4: '9999');
      final gemeo = cartao(id: 'g', last4: '1234');
      const sms = 'Compra no cartao final 1234 de R\$ 10,00';
      expect(cartaoPeloFinal(sms, [a, b])?.id, 'a');
      expect(cartaoPeloFinal(sms, [b]), isNull);
      expect(cartaoPeloFinal(sms, [a, gemeo]), isNull);
    });
  });
}
