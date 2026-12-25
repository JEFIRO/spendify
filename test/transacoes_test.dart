// Transações por inteiro: as quatro abas, a gaveta, o mês e o Extrato, sobre um
// banco de mentira. Nenhum dado daqui é de alguém.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/wallet/entry_list_controller.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/extrato_linha.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';
import 'package:spendify/widgets/app_navigation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';
import 'apoio/transacoes_de_mentira.dart';

/// Os destinos da gaveta de verdade, sem o cabeçalho dela.
class _Gaveta extends StatelessWidget {
  const _Gaveta();

  @override
  Widget build(BuildContext context) => Drawer(
        child: ValueListenableBuilder(
          valueListenable: destinoAtual,
          builder: (_, atual, __) => Column(
            children: [
              for (final d in gruposDaGaveta[1].destinos)
                Expanded(
                  child: ListTile(
                    selected: d == atual,
                    title: Text(d.rotulo),
                    onTap: () => aoTocarNoDestino(context, d),
                  ),
                ),
            ],
          ),
        ),
      );
}

String _limpo(String? s) => (s ?? '').replaceAll('\u00A0', ' ');

Finder _texto(String s) => find.byWidgetPredicate(
    (w) => w is Text && _limpo(w.data) == s,
    description: 'texto "$s"');

void main() {
  late BancoDeMentira banco;
  late EfetivacaoDeMentira efetivacao;

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) => banco.responder(r));
  });

  setUp(() {
    Mudancas.instancia.limpar();
    AccountsRepository.esquecer();
    esquecerFalhas();
    banco = bancoDaReferencia();
    bancoDeEfetivacao = efetivacao = EfetivacaoDeMentira(banco);
    construtorDaGaveta = () => const _Gaveta();
    destinoAtual.value = null;
  });

  tearDown(() async {
    construtorDaGaveta = null;
    destinoAtual.value = null;
    await Get.deleteAll(force: true);
  });

  /// Resposta grande é decodificada noutra isolate, e a conta de um mês cheio
  /// também: as duas só andam no relógio de verdade.
  Future<void> assentar(WidgetTester tester, {bool muitas = false}) async {
    for (var i = 0; muitas && i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
    }
    await tester.pumpAndSettle();
  }

  Future<void> abrir(
    WidgetTester tester, {
    DestinoApp aba = DestinoApp.extrato,
    ThemeData? tema,
    Size tamanho = const Size(720, 1560),
    double letra = 1,
    bool muitas = false,
  }) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = tamanho;
    tester.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(GetMaterialApp(
      theme: tema ?? AppTheme.lightTheme(),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => abrirDestino(ctx, aba),
            child: const Text('tela Início'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('tela Início'));
    await assentar(tester, muitas: muitas);
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> irPara(WidgetTester tester, String rotulo,
      {bool muitas = false}) async {
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text(rotulo)));
    await assentar(tester, muitas: muitas);
  }

  int abaAberta(WidgetTester tester) => tester
      .widget<NavigationBar>(find.byType(NavigationBar))
      .selectedIndex;

  group('navegação', () {
    for (final (i, aba) in [
      DestinoApp.despesas,
      DestinoApp.receitas,
      DestinoApp.transferencias,
      DestinoApp.extrato,
    ].indexed) {
      testWidgets('${aba.rotulo}: a gaveta abre na aba e voltar vai ao Início',
          (tester) async {
        await abrir(tester, aba: aba);
        expect(abaAberta(tester), i);
        expect(destinoAtual.value, aba);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('tela Início'), findsOneWidget);
        expect(find.byType(TransacoesScreen), findsNothing);
        expect(destinoAtual.value, isNull);
        await fechar(tester);
      });
    }

    testWidgets('a barra e a gaveta marcam sempre a mesma aba', (tester) async {
      await abrir(tester, aba: DestinoApp.despesas);
      await irPara(tester, 'Transfs');
      expect(destinoAtual.value, DestinoApp.transferencias);

      await tester.tap(find.byTooltip('Abrir o menu'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<ListTile>(
                  find.widgetWithText(ListTile, 'Transferências'))
              .selected,
          isTrue);
      await tester.tap(find.widgetWithText(ListTile, 'Extrato'));
      await tester.pumpAndSettle();
      expect(abaAberta(tester), 3);
      expect(destinoAtual.value, DestinoApp.extrato);
      expect(find.byType(TransacoesScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('tela Início'), findsOneWidget,
          reason: 'trocar de aba não empilha tela');
      expect(destinoAtual.value, isNull);
      await fechar(tester);
    });

    testWidgets('trocar de aba mantém busca e filtro, e não vai ao banco',
        (tester) async {
      await abrir(tester);
      for (final a in ['Despesas', 'Receitas', 'Transfs', 'Extrato']) {
        await irPara(tester, a);
      }
      await tester.tap(find.byTooltip('Buscar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'spot');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsOneWidget);
      expect(find.text('Resumo do filtro'), findsOneWidget);

      final antes = banco.pedidos.length;
      await irPara(tester, 'Despesas');
      expect(find.byType(TextField), findsNothing, reason: 'a busca é da aba');
      await irPara(tester, 'Extrato');
      expect(find.text('spot'), findsOneWidget);
      expect(find.byType(LinhaDoExtratoView), findsOneWidget);
      expect(banco.pedidos.length, antes);
      await fechar(tester);
    });

    testWidgets('trocar de aba mantém a rolagem', (tester) async {
      banco.tabelas['transactions']!.addAll([
        for (var i = 0; i < 60; i++)
          lancamento('x$i', 'Compra $i', 1, diaDoMes(1 + i % 20)),
      ]);
      await abrir(tester, muitas: true);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      double onde() => tester
          .state<ScrollableState>(find.descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable)))
          .position
          .pixels;
      final antes = onde();
      expect(antes, greaterThan(500));
      await irPara(tester, 'Receitas', muitas: true);
      await irPara(tester, 'Extrato');
      expect(onde(), antes);
      await fechar(tester);
    });
  });

  testWidgets('o mês é um só: vale nas quatro abas e fica ao sair',
      (tester) async {
    banco.tabelas['transactions']!.addAll([
      lancamento('z', 'Aluguel antigo', 100, diaDoMes(10, -1), efetivado: true),
      ...transferencia('t', 30, diaDoMes(11, -1), 'c1', 'c2'),
    ]);
    await abrir(tester);
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();

    expect(find.text('Aluguel antigo'), findsOneWidget);
    expect(find.text('Spotify'), findsNothing);
    await irPara(tester, 'Despesas');
    expect(_texto('Despesas: R\$ 100,00'), findsOneWidget);
    await irPara(tester, 'Receitas');
    expect(_texto('Receitas: R\$ 0,00'), findsOneWidget);
    await irPara(tester, 'Transfs');
    expect(_texto('Transferido: R\$ 30,00'), findsOneWidget);
    expect(find.text('Nubank → Carteira'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(Get.find<SelectedMonthController>().mesSelecionado.value,
        diaDoMes(1, -1));
    await fechar(tester);
  });

  testWidgets('o subtítulo é a soma do que a lista mostra', (tester) async {
    await abrir(tester, aba: DestinoApp.despesas);
    final c = Get.find<EntryListController>(tag: TransactionType.expense.name);
    expect(c.visiveis.fold<double>(0, (s, t) => s + t.amount), 144);
    expect(_texto('Despesas: R\$ 144,00'), findsOneWidget);
    await irPara(tester, 'Receitas');
    expect(_texto('Receitas: R\$ 1.575,00'), findsOneWidget);
    await irPara(tester, 'Extrato');
    expect(_texto('Saldo previsto: R\$ 531,80'), findsOneWidget);
    await fechar(tester);
  });

  group('extrato', () {
    testWidgets('o caso da referência, do resumo ao último dia',
        (tester) async {
      await abrir(tester);
      // Inicial e Saldo atual iguais: nada foi efetivado.
      expect(_texto('-R\$ 899,20'), findsNWidgets(2));
      // Previsto e o saldo do dia 28.
      expect(_texto('R\$ 531,80'), findsNWidgets(2));
      expect(_texto('-R\$ 255,20'), findsOneWidget);
      expect(_texto('-R\$ 124,20'), findsOneWidget);
      expect(_texto('+R\$ 800,00'), findsOneWidget);
      expect(_texto('-R\$ 13,00'), findsOneWidget);
      expect(find.textContaining('28 • '), findsOneWidget);
      expect(tester.getTopLeft(find.textContaining('28 • ')).dy,
          lessThan(tester.getTopLeft(find.textContaining('15 • ')).dy));
      await fechar(tester);
    });

    testWidgets('a ordem se inverte pelo menu', (tester) async {
      await abrir(tester);
      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mais antigos primeiro'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.textContaining('5 • ').first).dy,
          lessThan(tester.getTopLeft(find.textContaining('28 • ')).dy));
      expect(_texto('R\$ 531,80'), findsNWidgets(2));
      await fechar(tester);
    });

    testWidgets('efetivar muda o Saldo atual, mantém o Previsto e tem Desfazer',
        (tester) async {
      await abrir(tester);
      final c = ExtratoController.instancia;
      final spotify = find.ancestor(
          of: find.text('Spotify'), matching: find.byType(LinhaDoExtratoView));
      final botao =
          find.descendant(of: spotify, matching: find.text('Efetivar'));

      await tester.tap(botao);
      await tester.pump();
      expect(c.extrato.value!.atual, -912.20);
      expect(c.extrato.value!.previsto, 531.80);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpAndSettle();
      expect(botao, findsNothing);
      expect(_texto('-R\$ 912,20'), findsOneWidget);

      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(c.extrato.value!.atual, -899.20);
      expect(botao, findsOneWidget);
      await fechar(tester);
    });

    testWidgets('se a gravação falhar, volta ao que era e avisa',
        (tester) async {
      efetivacao.falha = const PostgrestException(message: 'x', code: '500');
      await abrir(tester);
      await tester.tap(find.text('Efetivar').first);
      await tester.pumpAndSettle();
      expect(ExtratoController.instancia.extrato.value!.atual, -899.20);
      expect(find.text('Não deu para efetivar.'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('vencida de outro mês: pergunta fora dele, não dentro',
        (tester) async {
      banco.tabelas['transactions'] = [
        lancamento('v', 'Luz', 90, diaDoMes(10, -1)),
      ];
      // Em Despesas ela aparece neste mês, como vencida: aí há o que perguntar.
      await abrir(tester, aba: DestinoApp.despesas);
      await tester.tap(find.byTooltip('Marcar a despesa como efetivada'));
      await tester.pumpAndSettle();
      expect(find.text('Contabilizar no mês da efetivação?'), findsOneWidget);
      expect(find.text('Contabilizar no vencimento'), findsOneWidget);
      expect(
          find.text(
              'Contabilizar em ${MonthlyFmt.nomeDoMes(hoje).split(' ').first}'),
          findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // No Extrato ela só existe no mês dela, e é nele que conta.
      await irPara(tester, 'Extrato');
      await tester.tap(find.byTooltip('Mês anterior'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Efetivar'));
      await tester.pumpAndSettle();
      expect(find.text('Contabilizar no mês da efetivação?'), findsNothing);
      expect(find.text('Luz'), findsOneWidget);
      expect(find.text('Efetivar'), findsNothing);
      await fechar(tester);
    });

    testWidgets('com uma conta, só ela; a transferência tem um lado',
        (tester) async {
      banco.tabelas['transactions']!
          .addAll(transferencia('t', 50, diaDoMes(20), 'c1', 'c2'));
      await abrir(tester);
      expect(find.text('Nubank → Carteira'), findsOneWidget);
      expect(_texto('R\$ 531,80'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Escolher a conta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Carteira').last);
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsOneWidget);
      expect(find.text('Transferência recebida'), findsOneWidget);
      expect(_texto('+R\$ 50,00'), findsOneWidget);
      expect(find.textContaining('Nubank'), findsNothing);
      await fechar(tester);
    });

    testWidgets('recusado não aparece; compra no cartão não mexe no saldo',
        (tester) async {
      banco.tabelas['transactions']!.addAll([
        lancamento('r', 'Recusada', 500, diaDoMes(28),
            mais: {'confirmation_status': 'rejected'}),
        lancamento('k', 'No cartão', 70, diaDoMes(28),
            conta: null, efetivado: true, mais: {'card_id': 'k1'}),
      ]);
      await abrir(tester);
      expect(find.text('Recusada'), findsNothing);
      expect(find.text('No cartão'), findsOneWidget);
      expect(_texto('R\$ 531,80'), findsNWidgets(2));
      await fechar(tester);
    });

    testWidgets('filtro que zera a lista: explica, e o saldo não muda',
        (tester) async {
      await abrir(tester);
      final c = ExtratoController.instancia;
      c.filtrar(const FiltroDoExtrato(tipos: {TipoDoExtrato.transferencia}));
      await tester.pumpAndSettle();
      expect(find.text('Nada com estes filtros'), findsOneWidget);
      expect(_texto('R\$ 531,80'), findsOneWidget);
      await tester.tap(find.text('Limpar tudo').first);
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsNWidgets(5));
      await fechar(tester);
    });

    testWidgets('a folha de filtros liga, mostra o chip e o chip desliga',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Receitas'));
      await tester.pump();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsNWidgets(2));
      expect(_texto('2 lançamentos · receitas R\$ 1.575,00'), findsOneWidget);
      await tester.tap(find.byTooltip('Tirar este filtro'));
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsNWidgets(5));
      await fechar(tester);
    });

    testWidgets('tocar abre os detalhes; segurar abre o menu', (tester) async {
      await abrir(tester);
      await tester.longPress(find.text('Spotify'));
      await tester.pumpAndSettle();
      for (final a in ['Editar', 'Duplicar', 'Excluir']) {
        expect(find.text(a), findsOneWidget);
      }
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir a despesa?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Spotify'), findsNothing);
      expect(_texto('R\$ 544,80'), findsNWidgets(2));

      await tester.tap(find.text('Salário Q'));
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetailScreen), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('mês vazio', (tester) async {
      banco.tabelas['transactions'] = [];
      await abrir(tester);
      expect(find.text('Nada aqui'), findsOneWidget);
      expect(find.textContaining('Nenhum lançamento em '), findsOneWidget);
      await tester.tap(find.text('Adicionar lançamento'));
      await tester.pumpAndSettle();
      expect(find.text('Nova transferência'), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('sem rede e sem nada guardado: erro com tentar novamente',
        (tester) async {
      banco.rede = Rede.semRede;
      await abrir(tester);
      expect(find.text('Não deu para carregar'), findsOneWidget);
      banco.rede = Rede.boa;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.byType(LinhaDoExtratoView), findsNWidgets(5));
      await fechar(tester);
    });

    testWidgets('o leitor de tela ouve a linha inteira', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);
      final s = hoje.day > 28 ? 'vencido' : 'pendente';
      expect(
          find.bySemanticsLabel('Salário Q, Nubank, mais 800 reais, $s, dia 28'),
          findsOneWidget);
      final barra = tester.getSemantics(find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Extrato')));
      expect(barra.label, contains('Extrato'));
      semantica.dispose();
      await fechar(tester);
    });
  });

  group('transferências', () {
    testWidgets('sem nenhuma, ensina a criar', (tester) async {
      await abrir(tester, aba: DestinoApp.transferencias);
      expect(find.text('Nada aqui'), findsOneWidget);
      expect(find.text('Nenhuma transferência encontrada'), findsOneWidget);
      await tester.tap(find.text('Nova transferência'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transferir'));
      await tester.pumpAndSettle();
      expect(find.text('Digite quanto quer transferir.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '5000');
      await tester.tap(find.text('Transferir'));
      await tester.pumpAndSettle();
      expect(find.byType(LinhaDoExtratoView), findsOneWidget);
      expect(_texto('Transferido: R\$ 50,00'), findsOneWidget);
      expect(
          banco.tabelas['transactions']!
              .where((l) => l['type'] == 'transfer')
              .length,
          2);
      await fechar(tester);
    });

    testWidgets('efetivar e excluir mexem nas duas pernas', (tester) async {
      banco.tabelas['transactions']!.addAll(
          transferencia('t', 50, diaDoMes(20), 'c1', 'c2', efetivada: false));
      await abrir(tester, aba: DestinoApp.transferencias);
      Iterable<LinhaDoBanco> pernas() => banco.tabelas['transactions']!
          .where((l) => l['transfer_group_id'] == 't');

      await tester.tap(find.text('Efetivar'));
      await tester.pumpAndSettle();
      expect(pernas().map((l) => l['confirmation_status']),
          ['confirmed', 'confirmed']);

      await tester.tap(find.text('Nubank → Carteira'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(pernas(), isEmpty);
      expect(find.text('Nada aqui'), findsOneWidget);
      await fechar(tester);
    });
  });

  testWidgets('o "+" não cobre a última linha em nenhuma aba', (tester) async {
    banco.tabelas['transactions']!.addAll([
      for (var i = 0; i < 20; i++) ...[
        lancamento('d$i', 'Gasto $i', 1, diaDoMes(2)),
        lancamento('r$i', 'Ganho $i', 1, diaDoMes(2), receita: true),
        ...transferencia('t$i', 1, diaDoMes(2), 'c1', 'c2'),
      ],
    ]);
    await abrir(tester, aba: DestinoApp.despesas, muitas: true);
    for (final aba in ['Despesas', 'Receitas', 'Transfs', 'Extrato']) {
      await irPara(tester, aba, muitas: true);
      final lista = find.byType(Scrollable).hitTestable().first;
      await tester.fling(lista, const Offset(0, -6000), 9000);
      await tester.pumpAndSettle();
      await tester.fling(lista, const Offset(0, -6000), 9000);
      await tester.pumpAndSettle();
      final p = tester.state<ScrollableState>(lista).position;
      expect(p.pixels, p.maxScrollExtent, reason: aba);
      final fab = tester.getRect(find.byType(FloatingActionButton));
      // O que sobra embaixo da última linha é maior do que o "+" ocupa.
      expect(tester.getRect(lista).bottom - fab.top, lessThan(96), reason: aba);
    }
    await fechar(tester);
  });

  testWidgets('mil lançamentos: conta fora da tela, lista preguiçosa',
      (tester) async {
    banco.tabelas['transactions']!.addAll([
      for (var i = 0; i < 1000; i++)
        lancamento('m$i', 'Item $i', 0.1, diaDoMes(1 + i % 28)),
    ]);
    await abrir(tester, muitas: true);
    final e = ExtratoController.instancia.extrato.value!;
    expect(e.total, 1005);
    expect(e.previsto, 431.80);
    expect(e.dias.first.saldo, e.previsto);
    expect(find.byType(LinhaDoExtratoView, skipOffstage: false).evaluate().length,
        lessThan(40));
    await fechar(tester);
  });

  for (final (nome, tema) in [
    ('claro', AppTheme.lightTheme),
    ('escuro', AppTheme.darkTheme),
  ]) {
    testWidgets('tema $nome, tela estreita e letra dobrada: nada estoura',
        (tester) async {
      banco.tabelas['transactions']!.addAll([
        lancamento('l', 'Uma descrição bem comprida que não cabe na linha',
            1234567.89, diaDoMes(28),
            mais: {'installment_number': 3, 'installments_total': 12}),
        ...transferencia('t', 50, diaDoMes(28), 'c1', 'c2'),
      ]);
      await abrir(tester,
          tema: tema(), tamanho: const Size(512, 1200), letra: 2);
      for (final aba in ['Despesas', 'Receitas', 'Transfs', 'Extrato']) {
        await irPara(tester, aba);
        expect(tester.takeException(), isNull, reason: aba);
      }
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await fechar(tester);
    });
  }
}
