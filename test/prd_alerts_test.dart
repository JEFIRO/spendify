import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/services/prd_alerts_service.dart';

void main() {
  final agora = DateTime(2026, 12, 10, 8);

  CardModel cartao({String id = 'c1', String nome = 'Nubank', int fecha = 20, int vence = 27}) =>
      CardModel(id: id, userId: 'u', name: nome, closingDay: fecha, dueDay: vence);

  CardInvoiceModel fatura({
    String card = 'c1',
    InvoiceStatus status = InvoiceStatus.open,
    int diaVenc = 27,
  }) =>
      CardInvoiceModel(
        userId: 'u',
        cardId: card,
        referenceMonth: DateTime(2026, 12),
        closingDate: DateTime(2026, 12, 20),
        dueDate: DateTime(2026, 12, diaVenc),
        status: status,
      );

  RecurrenceModel fixa({String id = 'r1', int dia = 25, bool ativa = true, String tipo = 'expense'}) =>
      RecurrenceModel(
        id: id, userId: 'u', description: 'Aluguel', amount: 1800,
        type: tipo, dayOfMonth: dia, startDate: DateTime(2026, 1, 1), active: ativa,
      );

  group('condições do PRD', () {
    test('avisa 3 dias antes do vencimento da fatura', () {
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: {}, cartoes: [cartao()], faturas: [fatura()]);
      final v = a.firstWhere((x) => x.chave.startsWith('fatura-vence'));
      expect(v.quando, DateTime(2026, 12, 24, 9));
      expect(v.corpo, contains('Nubank'));
    });

    test('fatura paga não gera aviso', () {
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: {}, cartoes: [cartao()],
          faturas: [fatura(status: InvoiceStatus.paid)]);
      expect(a.where((x) => x.chave.startsWith('fatura-vence')), isEmpty);
    });

    test('o fechamento avisa NO dia, não antes', () {
      // Antecipar diria à pessoa para correr e comprar agora, que é o oposto
      // do que o aviso serve.
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: {}, cartoes: [cartao(fecha: 20)]);
      final f = a.firstWhere((x) => x.chave.startsWith('fatura-fecha'));
      expect(f.quando, DateTime(2026, 12, 20, 9));
    });

    test('conta fixa inativa ou receita não vira aviso', () {
      final a = PrdAlertsService.calcular(agora: agora, prefs: {}, recorrencias: [
        fixa(id: 'r1', ativa: false),
        fixa(id: 'r2', tipo: 'income'),
        fixa(id: 'r3'),
      ]);
      final chaves = a.map((x) => x.chave).where((k) => k.startsWith('fixa'));
      expect(chaves.length, 1);
      expect(chaves.first, contains('r3'));
    });

    test('encerramento do mês cai no último dia', () {
      final a = PrdAlertsService.calcular(agora: agora, prefs: {});
      final e = a.firstWhere((x) => x.chave.startsWith('encerrar'));
      expect(e.quando, DateTime(2026, 12, 31, 19));
    });

    test('mês já encerrado não cobra encerramento', () {
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: {}, mesEncerrado: true);
      expect(a.where((x) => x.chave.startsWith('encerrar')), isEmpty);
    });

    test('reunião avisa na véspera', () {
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: {}, reuniao: DateTime(2026, 12, 18, 15));
      final r = a.firstWhere((x) => x.chave.startsWith('reuniao'));
      expect(r.quando, DateTime(2026, 12, 17, 9));
    });
  });

  group('respeitar o desligamento', () {
    test('cada alerta desligado some, e só ele', () {
      final a = PrdAlertsService.calcular(
        agora: agora,
        prefs: {'vencimento_contas': false},
        cartoes: [cartao()],
        faturas: [fatura()],
        recorrencias: [fixa()],
      );
      expect(a.where((x) => x.chave.contains('vence')), isEmpty);
      expect(a.where((x) => x.chave.startsWith('fatura-fecha')), isNotEmpty,
          reason: 'desligar vencimento não pode desligar fechamento');
    });

    test('tudo desligado não agenda nada', () {
      final a = PrdAlertsService.calcular(
        agora: agora,
        prefs: {
          'vencimento_contas': false,
          'fechamento_fatura': false,
          'encerramento_mes': false,
          'reuniao': false,
        },
        cartoes: [cartao()],
        faturas: [fatura()],
        recorrencias: [fixa()],
        reuniao: DateTime(2026, 12, 18),
      );
      expect(a, isEmpty);
    });

    test('preferência ausente = ligado (o padrão da tabela)', () {
      final a = PrdAlertsService.calcular(
          agora: agora, prefs: const {}, cartoes: [cartao()]);
      expect(a, isNotEmpty);
    });
  });

  group('sem duplicatas', () {
    test('calcular duas vezes dá os mesmos ids', () {
      List<int> ids() => PrdAlertsService.calcular(
            agora: agora, prefs: {}, cartoes: [cartao()],
            faturas: [fatura()], recorrencias: [fixa()],
          ).map((x) => x.id).toList();
      expect(ids(), ids());
    });

    test('eventos diferentes não colidem', () {
      final a = PrdAlertsService.calcular(
        agora: agora, prefs: {},
        cartoes: [cartao(id: 'c1', nome: 'Nubank'), cartao(id: 'c2', nome: 'Inter', fecha: 15)],
      );
      final ids = a.map((x) => x.id).toSet();
      expect(ids.length, a.length);
    });
  });

  group('bordas de calendário', () {
    test('dia 31 em fevereiro vira o último dia, não março', () {
      final a = PrdAlertsService.calcular(
        agora: DateTime(2027, 2, 1),
        prefs: {},
        cartoes: [CardModel(id: 'c', userId: 'u', name: 'X', closingDay: 31, dueDay: 31)],
      );
      final f = a.firstWhere((x) => x.chave.startsWith('fatura-fecha'));
      expect(f.quando, DateTime(2027, 2, 28, 9));
    });

    test('ano bissexto dá 29 de fevereiro', () {
      final a = PrdAlertsService.calcular(
        agora: DateTime(2028, 2, 1),
        prefs: {},
        cartoes: [CardModel(id: 'c', userId: 'u', name: 'X', closingDay: 31, dueDay: 31)],
      );
      final f = a.firstWhere((x) => x.chave.startsWith('fatura-fecha'));
      expect(f.quando, DateTime(2028, 2, 29, 9));
    });

    test('nada no passado é agendado', () {
      final a = PrdAlertsService.calcular(
        agora: DateTime(2026, 12, 28),
        prefs: {},
        cartoes: [cartao(fecha: 20)], // já fechou dia 20
      );
      expect(a.where((x) => x.chave.startsWith('fatura-fecha')), isEmpty);
      for (final x in a) {
        expect(x.quando.isAfter(DateTime(2026, 12, 28)), isTrue);
      }
    });

    test('a lista sai em ordem de data', () {
      final a = PrdAlertsService.calcular(
        agora: agora, prefs: {}, cartoes: [cartao()],
        faturas: [fatura()], recorrencias: [fixa()],
      );
      for (var i = 1; i < a.length; i++) {
        expect(a[i].quando.isBefore(a[i - 1].quando), isFalse);
      }
    });
  });

  group('o que o profissional respondeu', () {
    setUpAll(() => initializeDateFormatting('pt_BR', null));

    MonthClosure mes(ClosureStatus s, {DateTime? revisado, DateTime? aprovado}) =>
        MonthClosure(
            id: 'f1',
            userId: 'u',
            month: DateTime(2026, 11),
            status: s,
            reviewedAt: revisado,
            approvedAt: aprovado);

    List<String> chaves(MonthClosure f, [Map<String, bool> prefs = const {}]) =>
        PrdAlertsService.novidades(agora: agora, prefs: prefs, fechamentos: [f])
            .map((a) => a.chave)
            .toList();

    test('complementação pedida vira aviso, e um segundo pedido é outro', () {
      final um = chaves(mes(ClosureStatus.changesRequested,
          revisado: DateTime(2026, 12, 5)));
      final dois = chaves(mes(ClosureStatus.changesRequested,
          revisado: DateTime(2026, 12, 9)));
      expect(um, hasLength(1));
      expect(dois, hasLength(1));
      expect(um, isNot(dois));
    });

    test('relatório liberado vira aviso, menos o de meses atrás', () {
      expect(
          chaves(mes(ClosureStatus.approved, aprovado: DateTime(2026, 12, 9))),
          hasLength(1));
      expect(chaves(mes(ClosureStatus.approved, aprovado: DateTime(2026, 9, 9))),
          isEmpty);
    });

    test('desligado não avisa, e mês aberto ou em revisão também não', () {
      expect(
          chaves(mes(ClosureStatus.changesRequested,
              revisado: DateTime(2026, 12, 5)), {'pedido_complemento': false}),
          isEmpty);
      expect(
          chaves(mes(ClosureStatus.approved, aprovado: DateTime(2026, 12, 9)),
              {'relatorio_liberado': false}),
          isEmpty);
      expect(chaves(mes(ClosureStatus.open)), isEmpty);
      expect(chaves(mes(ClosureStatus.submitted)), isEmpty);
    });

    test('a próxima reunião é a marcada mais cedo que ainda não passou', () {
      Meeting m(String id, DateTime quando, [String status = 'scheduled']) =>
          Meeting(
              id: id,
              professionalId: 'p',
              clientId: 'c',
              scheduledAt: quando,
              status: status);
      final boa = DateTime(2026, 12, 15, 14);
      expect(
          PrdAlertsService.proximaReuniao([
            m('a', DateTime(2026, 12, 20)),
            m('b', boa),
            m('c', DateTime(2026, 12, 11), 'cancelled'),
            m('d', DateTime(2026, 12, 1)),
          ], agora),
          boa);
      expect(PrdAlertsService.proximaReuniao(const [], agora), isNull);
    });
  });
}
