// O defeito que este teste existe para impedir.
//
// No app de referência, a hashtag de uma despesa escorre por cima da data: os
// dois textos ocupam o mesmo pedaço da linha, e em fonte grande do sistema a
// data vira um borrão. Aqui o item é montado com uma hashtag longa, uma
// descrição longa e uma conta de nome longo, em três escalas de fonte, e o
// teste afirma que os retângulos não se cruzam — e que nada estourou.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/view/home/components/latest_expenses_card.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/savings_gauge.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart';

/// A tela do aparelho de teste do piloto: o SM-A115M tem 360×800 em pontos
/// lógicos. É a largura em que a linha aperta de verdade.
const Size _telaDoA115M = Size(360, 800);

Widget _montar({
  required Transaction t,
  required double escalaDaFonte,
  String conta = 'Nubank',
}) =>
    MaterialApp(
      theme: AppTheme.lightTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(escalaDaFonte),
          ),
          child: Scaffold(
            body: Padding(
              // Mesmo recuo que o card dá: margem da tela + padding do card.
              padding: const EdgeInsets.symmetric(
                horizontal: ResumoTokens.margemLateral + ResumoTokens.pad,
              ),
              child: ItemDeDespesa(
                t: t,
                corDaCategoria: const Color(0xFF22C55E),
                iconeDaCategoria: PhosphorIconsLight.shoppingCart,
                nomeDaConta: conta,
                valoresVisiveis: true,
                ligaAbaixo: false,
              ),
            ),
          ),
        ),
      ),
    );

/// Escrita por `Fmt`, nunca à mão: o pt-BR do intl separa o símbolo com
/// espaço INQUEBRÁVEL (U+00A0), e um literal com espaço comum não casa.
final _valor = Fmt.money(14.80);

Transaction _despesa({
  String descricao = 'Mercado',
  List<String> marcadores = const [],
}) =>
    Transaction(
      id: 'x',
      data: DateTime(2026, 9, 22, 9, 17),
      valor: -14.80,
      descricao: descricao,
      categoria: 'Mercado',
      contaId: 'conta-1',
      marcadores: marcadores,
    );

void main() {
  setUpAll(() async {
    // Sem isto, DateFormat com locale 'pt_BR' lança em tempo de execução.
    await initializeDateFormatting('pt_BR', null);
  });

  group('Item de "Últimas despesas"', () {
    testWidgets('mostra descrição, conta, valor e data no formato combinado',
        (tester) async {
      await tester.binding.setSurfaceSize(_telaDoA115M);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _montar(t: _despesa(marcadores: const ['viagem']), escalaDaFonte: 1),
      );

      expect(find.text('Mercado'), findsOneWidget);
      expect(find.text('22/set. 09:17'), findsOneWidget);
      expect(find.text(_valor), findsOneWidget);
      // A conta e a hashtag são widgets separados, de propósito: é isso que
      // deixa cada um ceder no seu limite.
      expect(find.text('Nubank'), findsOneWidget);
      expect(find.text('#viagem'), findsOneWidget);
    });

    testWidgets('sem marcador, o subtítulo mostra só a conta', (tester) async {
      await tester.binding.setSurfaceSize(_telaDoA115M);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_montar(t: _despesa(), escalaDaFonte: 1));

      expect(find.text('Nubank'), findsOneWidget);
      // Nada de hashtag inventada a partir da descrição.
      expect(find.textContaining('#'), findsNothing);
    });

    testWidgets('a hashtag é encurtada no limite de caracteres',
        (tester) async {
      await tester.binding.setSurfaceSize(_telaDoA115M);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _montar(
          t: _despesa(
            marcadores: const ['viagemdefimdeanocomafamiliainteira'],
          ),
          escalaDaFonte: 1,
        ),
      );

      final hashtag = tester
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data)
          .whereType<String>()
          .firstWhere((s) => s.startsWith('#'));

      expect(hashtag.length, lessThanOrEqualTo(maxCaracteresDaHashtag));
      expect(hashtag, endsWith('…'));
    });

    // O coração do teste: a geometria.
    for (final escala in [1.0, 1.3, 2.0]) {
      testWidgets(
        'a hashtag longa não invade a data (fonte ${escala}x)',
        (tester) async {
          await tester.binding.setSurfaceSize(_telaDoA115M);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            _montar(
              t: _despesa(
                descricao:
                    'Compra no mercado do bairro com entrega agendada para '
                    'sexta-feira',
                marcadores: const ['viagemdefimdeanocomafamiliainteira'],
              ),
              escalaDaFonte: escala,
              conta: 'Conta Corrente Banco do Brasil Agência 1234',
            ),
          );

          // Nenhum RenderFlex estourou: o `pumpWidget` já teria registrado a
          // exceção, e `takeException` a devolveria aqui.
          expect(tester.takeException(), isNull);

          // Retângulos que não se cruzam — a afirmação vale tanto na linha
          // única quanto no arranjo empilhado da fonte grande, e é
          // exatamente o que "o texto não vaza por cima da data" quer dizer.
          final data = tester.getRect(find.text('22/set. 09:17'));
          final valor = tester.getRect(find.text(_valor));

          for (final t in tester.widgetList<Text>(find.byType(Text))) {
            final s = t.data;
            if (s == null) continue;
            if (s == '22/set. 09:17' || s == _valor) continue;

            // Encolhido em meio pixel: encostar não é cruzar.
            final r = tester.getRect(find.text(s)).deflate(0.5);
            expect(
              r.overlaps(data),
              isFalse,
              reason: '"$s" ocupa $r e a data ocupa $data: eles se cruzam.',
            );
            expect(
              r.overlaps(valor),
              isFalse,
              reason: '"$s" ocupa $r e o valor ocupa $valor: eles se cruzam.',
            );
          }
        },
      );
    }

    testWidgets('com os valores ocultos, a data continua no lugar',
        (tester) async {
      await tester.binding.setSurfaceSize(_telaDoA115M);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: ItemDeDespesa(
              t: _despesa(marcadores: const ['viagem']),
              corDaCategoria: const Color(0xFF22C55E),
              iconeDaCategoria: PhosphorIconsLight.shoppingCart,
              nomeDaConta: 'Nubank',
              valoresVisiveis: false,
              ligaAbaixo: false,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(r'R$ •••'), findsOneWidget);
      expect(find.text('22/set. 09:17'), findsOneWidget);
    });
  });

  group('Arco de economia', () {
    for (final escala in [1.0, 2.0]) {
      testWidgets('desenha sem estourar em fonte ${escala}x', (tester) async {
        await tester.binding.setSurfaceSize(_telaDoA115M);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(escala),
                ),
                child: Scaffold(
                  body: Center(
                    child: ArcoDeEconomia(
                      fracao: 0.6,
                      corDoProgresso: const Color(0xFF00C896),
                      corDoTrilho: const Color(0xFFE8E6E2),
                      geracao: 1,
                      centro: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(fit: BoxFit.scaleDown, child: Text('60%')),
                          Text(
                            'de economia',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('60%'), findsOneWidget);
      });
    }
  });

  group('Data curta', () {
    test('escreve "22/set. 09:17", com um ponto só', () {
      expect(dataCurta(DateTime(2026, 9, 22, 9, 17)), '22/set. 09:17');
      expect(dataCurta(DateTime(2026, 1, 5, 18, 3)), '05/jan. 18:03');
      expect(dataCurta(DateTime(2026, 12, 31, 23, 59)), '31/dez. 23:59');
    });

    test('lançamento sem hora não mostra "00:00"', () {
      // No aparelho, todo lançamento vinha de data sem hora e a coluna
      // repetia "00:00" em cada linha, o que lia como defeito.
      expect(dataCurta(DateTime(2026, 9, 22)), '22/set.');
      expect(dataCurta(DateTime(2026, 9, 22, 0, 1)), '22/set. 00:01');
    });
  });
}
