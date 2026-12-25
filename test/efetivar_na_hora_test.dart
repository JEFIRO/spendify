// Efetivar e voltar para pendente não esperam a rede.
//
// É a tela de Despesas de verdade, sobre um banco de mentira que só responde
// quando o teste manda. É assim que se vê que a tela mudou antes, que o
// "Desfazer" restaura e que uma falha devolve tudo ao que era.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/settlement_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';
import 'package:spendify/widgets/app_navigation.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

const _efetivar = 'Marcar a despesa como efetivada';
const _voltarParaPendente = 'Voltar a despesa para pendente';

final _hoje = DateTime.now();
final _mesPassado = DateTime(_hoje.year, _hoje.month - 1, 10);
final _mesQueVem = DateTime(_hoje.year, _hoje.month + 1, 10);

Linha _despesa(
  String id,
  String descricao,
  DateTime vence, {
  bool efetivada = false,
  bool fixa = false,
  num valor = 100,
}) =>
    {
      'id': id,
      'user_id': usuarioDeTeste,
      'type': 'expense',
      'amount': valor,
      'category': 'Casa',
      'description': descricao,
      'date': diaNoBanco(vence),
      'due_date': diaNoBanco(vence),
      'settled_date': efetivada ? diaNoBanco(vence) : null,
      'account_id': 'conta-1',
      'recurrence_id': fixa ? 'fixa-1' : null,
      'confirmation_status': efetivada ? 'confirmed' : 'pending',
    };

/// As linhas da tabela `transactions`. As leituras filtram por elas; quem
/// escreve é o [_Efetivacao].
var _tabela = <Linha>[];

Future<http.Response> _banco(http.Request r) async {
  if (r.url.pathSegments.last != 'transactions') return jsonDe(r, const []);
  final linhas = [..._tabela];
  bool passa(Linha l) => r.url.queryParametersAll.entries.every((f) {
        final v = '${l[f.key]}';
        return f.value.every((regra) => switch (regra.split('.')) {
              ['eq', final x] => !l.containsKey(f.key) || v == x,
              ['gte', final x, ...] => v.compareTo(x.substring(0, 10)) >= 0,
              ['lt', final x, ...] => v.compareTo(x.substring(0, 10)) < 0,
              _ => true,
            });
      });
  return jsonDe(r, linhas.where(passa).toList());
}

/// Guarda cada pedido e só responde quando o teste manda.
class _Efetivacao implements SettlementGateway {
  final pedidos = <String>[];
  final _aEspera = <Completer<TransactionModel>>[];

  /// O que o banco tem quando alguém pergunta se a gravação chegou.
  TransactionModel? jaEfetivada;

  Future<TransactionModel> _pedir(String nome) {
    pedidos.add(nome);
    final c = Completer<TransactionModel>();
    _aEspera.add(c);
    return c.future;
  }

  void responder(Linha linha) =>
      _aEspera.removeAt(0).complete(TransactionModel.fromJson(linha));

  void falhar(Object erro) => _aEspera.removeAt(0).completeError(erro);

  @override
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo) =>
      _pedir('efetivar $id ${modo.name}');
  @override
  Future<TransactionModel> desfazer(String id) => _pedir('desfazer $id');
  @override
  Future<TransactionModel> refazer(String id, TransactionModel efetivada) =>
      _pedir('refazer $id');
  @override
  Future<TransactionModel?> efetivadaDe(String id) async => jaEfetivada;
  @override
  Future<TransactionModel?> pendente(String id) async => null;
}

void main() {
  late _Efetivacao banco;

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase(_banco);
  });

  setUp(() {
    banco = _Efetivacao();
    bancoDeEfetivacao = banco;
    Mudancas.instancia.limpar();
  });

  tearDown(Get.reset);

  /// Abre Despesas com estas linhas no banco.
  Future<void> abrir(WidgetTester tester, List<Linha> linhas,
      {DateTime? mes}) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
    _tabela = linhas;
    if (mes != null) {
      Get.put(SelectedMonthController()).irPara(mes);
    }
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: const TransacoesScreen(aba: DestinoApp.despesas),
    ));
    await tester.pumpAndSettle();
  }

  /// O fim do teste: a tela sai e nada fica gravando.
  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Finder textoComEspaco(String s) => find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').replaceAll('\u00A0', ' ') == s);

  testWidgets('efetivar muda a tela antes de o banco responder',
      (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);

    await tester.tap(find.byTooltip(_efetivar));
    await tester.pump();

    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    expect(find.text('Despesa efetivada'), findsOneWidget);
    expect(find.text('Desfazer'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(banco.pedidos, ['efetivar a agora']);

    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await tester.pumpAndSettle();
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    await fechar(tester);
  });

  testWidgets('"Desfazer" devolve a linha no mesmo quadro', (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    await tester.tap(find.byTooltip(_efetivar));
    await tester.pump();
    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Desfazer'));
    await tester.pump();

    expect(find.byTooltip(_efetivar), findsOneWidget);
    expect(banco.pedidos.last, 'desfazer a');
    banco.responder(_despesa('a', 'Padaria', _hoje));
    await fechar(tester);
  });

  testWidgets('"Desfazer" antes de gravar espera a vez e desfaz mesmo assim',
      (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    await tester.tap(find.byTooltip(_efetivar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desfazer'));
    await tester.pump();

    expect(find.byTooltip(_efetivar), findsOneWidget);
    expect(banco.pedidos, ['efetivar a agora'],
        reason: 'a segunda gravação espera a primeira');

    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await tester.pump();
    expect(banco.pedidos.last, 'desfazer a');
    banco.responder(_despesa('a', 'Padaria', _hoje));
    await tester.pump();
    expect(find.byTooltip(_efetivar), findsOneWidget);
    await fechar(tester);
  });

  testWidgets('se o banco recusar, a tela volta e oferece tentar de novo',
      (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    await tester.tap(find.byTooltip(_efetivar));
    await tester.pumpAndSettle();
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);

    banco.falhar(const PostgrestException(message: 'erro', code: '500'));
    await tester.pumpAndSettle();
    expect(find.byTooltip(_efetivar), findsOneWidget);
    expect(find.text('Não deu para efetivar.'), findsOneWidget);

    await tester.tap(find.text('Tentar novamente'));
    await tester.pump();
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    expect(banco.pedidos, ['efetivar a agora', 'efetivar a agora']);
    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await tester.pumpAndSettle();
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    await fechar(tester);
  });

  testWidgets('a regra do banco aparece com as palavras dele', (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    await tester.tap(find.byTooltip(_efetivar));
    await tester.pumpAndSettle();
    banco.falhar(const PostgrestException(
        message: 'O mês de 11/2026 está fechado para edição.', code: '23514'));
    await tester.pumpAndSettle();

    expect(find.byTooltip(_efetivar), findsOneWidget);
    expect(
        find.text('O mês de 11/2026 está fechado para edição.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing,
        reason: 'ele recusaria outra vez');
    await fechar(tester);
  });

  testWidgets('a resposta que se perdeu não vira erro nem grava duas vezes',
      (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    await tester.tap(find.byTooltip(_efetivar));
    await tester.pumpAndSettle();

    final gravada = _despesa('a', 'Padaria', _hoje, efetivada: true);
    banco.jaEfetivada = TransactionModel.fromJson(gravada);
    banco.falhar(const SocketException('caiu'));
    await tester.pumpAndSettle();

    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);
    expect(banco.pedidos, ['efetivar a agora']);
    await fechar(tester);
  });

  testWidgets('o segundo toque de um toque duplo não faz nada', (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje)]);
    final onde = tester.getCenter(find.byTooltip(_efetivar));
    await tester.tapAt(onde);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(onde);
    await tester.pumpAndSettle();

    expect(banco.pedidos, ['efetivar a agora']);
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await fechar(tester);
  });

  testWidgets('voltar para pendente não pergunta e tem "Desfazer"',
      (tester) async {
    await abrir(tester, [_despesa('a', 'Padaria', _hoje, efetivada: true)]);

    await tester.tap(find.byTooltip(_voltarParaPendente));
    await tester.pump();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byTooltip(_efetivar), findsOneWidget);
    expect(find.text('Despesa voltou para pendente'), findsOneWidget);
    banco.responder(_despesa('a', 'Padaria', _hoje));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Desfazer'));
    await tester.pump();
    expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
    expect(banco.pedidos, ['desfazer a', 'refazer a']);
    banco.responder(_despesa('a', 'Padaria', _hoje, efetivada: true));
    await fechar(tester);
  });

  group('"Contabilizar no mês da efetivação?"', () {
    testWidgets('abre no quadro do toque quando vence em outro mês',
        (tester) async {
      await abrir(tester, [_despesa('a', 'Dentista', _mesPassado)]);

      await tester.tap(find.byTooltip(_efetivar));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.text('Contabilizar no mês da efetivação?'), findsOneWidget);
      expect(banco.pedidos, isEmpty, reason: 'nenhuma ida ao banco');
      await fechar(tester);
    });

    testWidgets('desistir não efetiva nada', (tester) async {
      await abrir(tester, [_despesa('a', 'Dentista', _mesPassado)]);
      await tester.tap(find.byTooltip(_efetivar));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.byTooltip(_efetivar), findsOneWidget);
      expect(banco.pedidos, isEmpty);
      await fechar(tester);
    });

    testWidgets('"no vencimento" conta no mês de origem: sai desta lista',
        (tester) async {
      await abrir(tester, [
        _despesa('a', 'Dentista', _mesPassado),
        _despesa('b', 'Padaria', _hoje),
      ]);
      await tester.tap(find.byTooltip(_efetivar).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contabilizar no vencimento'));
      await tester.pumpAndSettle();

      expect(banco.pedidos, ['efetivar a vencimento']);
      expect(find.text('Dentista'), findsNothing);
      expect(find.text('Padaria'), findsOneWidget);
      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(find.text('Dentista'), findsOneWidget);
      banco.responder(_despesa('a', 'Dentista', _mesPassado, efetivada: true));
      await tester.pump();
      banco.responder(_despesa('a', 'Dentista', _mesPassado));
      await fechar(tester);
    });

    testWidgets('fixa "neste mês" troca a ocorrência, e "Desfazer" a devolve',
        (tester) async {
      await abrir(tester, [_despesa('a', 'Academia', _mesPassado, fixa: true)]);
      await tester.tap(find.byTooltip(_efetivar));
      await tester.pumpAndSettle();
      expect(find.textContaining('Como essa é uma transação fixa'),
          findsOneWidget);
      await tester.tap(find.textContaining('Contabilizar em '));
      await tester.pumpAndSettle();

      expect(banco.pedidos, ['efetivar a mover']);
      expect(find.text('Academia'), findsOneWidget);
      expect(find.byTooltip(_voltarParaPendente), findsOneWidget);

      final nova = {
        ..._despesa('nova', 'Academia', _hoje, efetivada: true),
        'due_date': diaNoBanco(_mesPassado),
        'settled_from': _despesa('a', 'Academia', _mesPassado, fixa: true),
      };
      banco.responder(nova);
      await tester.pumpAndSettle();
      expect(find.text('Academia'), findsOneWidget, reason: 'uma linha só');

      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(banco.pedidos.last, 'desfazer nova',
          reason: 'desfaz a linha que o banco criou');
      expect(find.text('Academia'), findsOneWidget);
      expect(find.byTooltip(_efetivar), findsOneWidget);
      banco.responder(_despesa('a', 'Academia', _mesPassado, fixa: true));
      await fechar(tester);
    });

    testWidgets('vence no mês que está na tela: não pergunta', (tester) async {
      await abrir(tester, [_despesa('a', 'Seguro', _mesQueVem)],
          mes: _mesQueVem);
      await tester.tap(find.byTooltip(_efetivar));
      await tester.pump();

      expect(find.byType(Dialog), findsNothing);
      expect(banco.pedidos, ['efetivar a vencimento'],
          reason: 'continua contando no mês em que o cliente a vê');
      expect(find.byTooltip(_voltarParaPendente), findsOneWidget);
      banco.responder(_despesa('a', 'Seguro', _mesQueVem, efetivada: true));
      await fechar(tester);
    });
  });

  testWidgets('os totais do mês mudam junto, sem reler nada', (tester) async {
    await abrir(tester, [
      _despesa('a', 'Padaria', _hoje, valor: 40),
      _despesa('b', 'Mercado', _hoje, valor: 60, efetivada: true),
    ]);
    final mes = Get.find<SelectedMonthController>();
    expect(mes.despesasDoMes.value, 60);
    expect(textoComEspaco('Despesas: R\$ 100,00'), findsOneWidget);

    await tester.tap(find.byTooltip(_efetivar));
    // A lista no quadro do toque; as telas de trás, uma por quadro.
    await tester.pumpAndSettle();
    expect(mes.despesasDoMes.value, 100);
    expect(mes.saldoFinal.value, mes.saldoInicial.value - 100);

    banco.falhar(const PostgrestException(message: 'erro', code: '500'));
    await tester.pumpAndSettle();
    expect(mes.despesasDoMes.value, 60, reason: 'a falha desfaz a soma');
    await fechar(tester);
  });
}
