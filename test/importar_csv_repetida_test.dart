// A importação em lote, da planilha ao banco: nada entra duas vezes, nada entra
// pela metade, e o que entrou sai inteiro.
//
// Começou no BUG-39: duas passagens de ônibus no mesmo dia são duas linhas
// idênticas, e a marca repetida derrubava a gravação depois de tudo salvo.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/model/csv/natureza_csv.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/importacao_de_mentira.dart';
import 'apoio/planilhas.dart';
import 'apoio/supabase_de_mentira.dart';

late BancoDeMentira banco;
int? caiNaLinha;

const planilha = 'Data;Descrição;Valor\n'
    '01/12/2026;Passagem;-5,00\n'
    '01/12/2026;Passagem;-5,00\n'
    '02/12/2026;Padaria;-12,50\n';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  setUpAll(() => iniciarSupabase((http.Request r) => banco.responder(r)));

  setUp(() async {
    Get.reset();
    await comPlano();
    caiNaLinha = null;
    banco = BancoDeMentira()..comImportacao(falhaEm: () => caiNaLinha);
    banco.tabelas['accounts'] = [
      {'id': 'a1', 'user_id': usuarioDeTeste, 'name': 'Carteira', 'kind': 'wallet'},
      {'id': 'a2', 'user_id': usuarioDeTeste, 'name': 'Nubank', 'kind': 'checking'},
    ];
    banco.comSaldos();
  });

  Future<CsvImportController> tela() async {
    final c = CsvImportController();
    await c.carregar();
    return c;
  }

  Future<CsvImportController> com(String texto, [CsvImportController? c]) async {
    c ??= await tela();
    await c.abrir('extrato.csv', bytes(texto));
    expect(c.etapa.value, EtapaDaImportacao.previa, reason: c.erro.value);
    return c;
  }

  List<LinhaDoBanco> lancamentos() => banco.tabela('transactions');

  test('duas linhas iguais entram, num lote só e esperando conferência',
      () async {
    final c = await com(planilha);
    await c.importar();
    expect(lancamentos(), hasLength(3));
    expect(lancamentos().map((l) => l['confirmation_status']).toSet(),
        {'pending'});
    expect(lancamentos().map((l) => l['import_id']).toSet(), hasLength(1));
    expect(banco.tabela('csv_imports'), hasLength(1));
    expect(c.resultado.value!.importadas, 3);
    expect(c.etapa.value, EtapaDaImportacao.pronta);
  });

  test('a mesma planilha de novo vem toda desmarcada', () async {
    final c = await com(planilha);
    await c.importar();
    final outra = await com(planilha.toUpperCase());
    expect(outra.resumo.value.jaExistem, 3);
    expect(outra.resumo.value.marcadas, 0);
    await outra.importar();
    expect(lancamentos(), hasLength(3));
  });

  test('quem reativa uma linha repetida consegue importá-la', () async {
    await (await com(planilha)).importar();
    final c = await com(planilha);
    c.marcar(c.leitura.value!.linhas.last, true);
    await c.importar();
    expect(lancamentos(), hasLength(4));
    expect(c.resultado.value!.importadas, 1);
    expect(c.resultado.value!.repetidas, 2);
  });

  test('só o que passou da milésima marca não volta como novo', () async {
    final grande = planilhaGrande(2500);
    await (await com(grande)).importar();
    expect(lancamentos(), hasLength(2500));
    expect((await com(grande)).resumo.value.marcadas, 0);
  });

  test('a planilha grande, montada noutra isolate, chega igual', () async {
    final c = await com('Data;Descrição;Valor\n${[
      for (var i = 1; i <= 600; i++) '01/12/2026;Pão nº $i;-$i,25\n',
    ].join()}');
    await c.importar();
    expect(c.erro.value, isNull);
    expect(c.resultado.value!.importadas, 600);
    final ultima =
        lancamentos().singleWhere((l) => l['description'] == 'Pão nº 600');
    expect(ultima['amount'], 600.25);
    expect(ultima['date'], '2026-12-01');
    expect(ultima['account_id'], isNotNull);
    expect(lancamentos().map((l) => l['import_id']).toSet(), hasLength(1));
  });

  test('até 10 mil de uma vez; acima disso pede para dividir', () async {
    expect((await com(planilhaGrande(10000))).impedimento, isNull);
    expect((await com(planilhaGrande(10001))).impedimento,
        contains('Divida o arquivo'));
  });

  test('se a resposta se perder, tentar de novo não grava em dobro', () async {
    final c = await com(planilha);
    banco
      ..perdeDe = 'importar_planilha'
      ..rede = Rede.perdeAResposta;
    await c.importar();
    expect(c.etapa.value, EtapaDaImportacao.previa);
    expect(c.erro.value, contains('nada entra repetido'));

    banco.rede = Rede.boa;
    await c.importar();
    expect(lancamentos(), hasLength(3));
    expect(c.resultado.value!.importadas, 3);
  });

  test('falha no meio da gravação não deixa nada, e diz por quê', () async {
    final c = await com(planilha);
    caiNaLinha = 1;
    await c.importar();
    expect(lancamentos(), isEmpty);
    expect(banco.tabela('csv_imports'), isEmpty);
    expect(banco.tabela('sms_imported_hashes'), isEmpty);
    expect(c.erro.value, 'O mês de 11/2026 está fechado para edição.');
  });

  test('desfazer tira tudo, e a planilha volta a ser nova', () async {
    lancamentos().add({'id': 'outro', 'user_id': usuarioDeTeste});
    final c = await com(planilha);
    await c.importar();
    expect(await c.desfazer(c.resultado.value!.lote), isNull);
    expect(lancamentos().single['id'], 'outro');
    expect(c.historico.single.desfeita, isTrue);
    expect(c.etapa.value, EtapaDaImportacao.inicio);
    expect((await com(planilha, c)).resumo.value.marcadas, 3);
  });

  test('no plano de uma por mês, a segunda espera; a desfeita não conta',
      () async {
    Get.reset();
    await comPlano(limite: 1);
    final c = await com(planilha);
    expect(c.limiteAtingido, isFalse);
    await c.importar();
    final outra = await tela();
    expect(outra.limiteAtingido, isTrue);
    await outra.desfazer(c.resultado.value!.lote);
    expect(outra.limiteAtingido, isFalse);
  });

  test('mês enviado fica de fora e não dá para marcar', () async {
    banco.tabelas['month_closures'] = [
      {'user_id': usuarioDeTeste, 'month': '2026-11-01', 'status': 'submitted'},
    ];
    final c = await com('$planilha''30/11/2026;Luz;-90,00\n');
    expect(c.resumo.value.emMesFechado, 1);
    c.marcar(c.leitura.value!.linhas.last, true);
    expect(c.resumo.value.marcadas, 3);
  });

  test('transferência entra com uma perna e não conta no mês', () async {
    final c = await com('Data;Descrição;Valor\n'
        '01/12/2026;Resgate RDB;200,00\n'
        '02/12/2026;Pagamento de fatura do cartão;-300,00\n'
        '03/12/2026;Mercado;-50,00\n');
    expect(c.resumo.value.transferencias, 2);
    expect(c.resumo.value.pagamentosDeFatura, 1);
    expect(c.resumo.value.despesas, 50);
    // A pessoa discorda do resgate.
    c.contarComo(c.leitura.value!.linhas.first, transferencia: false);
    expect(c.resumo.value.receitas, 200);
    await c.importar();
    final fatura = lancamentos()[1];
    expect(fatura['type'], 'transfer');
    expect(fatura['flow'], 'out');
    expect(fatura['transfer_group_id'], isNotNull);
    expect(lancamentos().first['type'], 'income');
  });

  test('"Efetivada" só vale para o que já aconteceu', () async {
    final amanha = DateTime.now().add(const Duration(days: 40));
    final c = await com('Data;Descrição;Valor\n'
        '01/12/2026;Mercado;-50,00\n'
        '${'${amanha.day}'.padLeft(2, '0')}/'
        '${'${amanha.month}'.padLeft(2, '0')}/${amanha.year};Depois;-10,00\n');
    await c.ajustar(c.formatoAtual.copyWith(efetivada: true));
    await c.importar();
    expect(lancamentos().first['confirmation_status'], 'confirmed');
    expect(lancamentos().first['settled_date'], '2026-12-01');
    expect(lancamentos().last['confirmation_status'], 'pending');
  });

  group('a conta que recebe', () {
    test('é a do banco reconhecido', () async {
      final c = await com(nubankConta);
      expect(c.nomeDoModelo, 'Nubank, conta corrente');
      expect(c.destino.value, 'c:a2');
    });

    test('é a escolhida pela pessoa, mesmo com banco reconhecido', () async {
      final c = await com(nubankConta);
      await c.escolherDestino('c:a1');
      expect(c.destino.value, 'c:a1');
      await c.importar();
      expect(lancamentos().map((l) => l['account_id']).toSet(), {'a1'});
    });

    test('fatura sem cartão cadastrado não vira gasto da conta', () async {
      final c = await com(nubankCartao);
      expect(c.destino.value, 'k:');
      expect(c.impedimento, contains('Cadastre o cartão'));
      await c.importar();
      expect(lancamentos(), isEmpty);
    });

    test('fatura vai para o cartão do mesmo banco, na fatura certa', () async {
      banco.tabelas['cards'] = [
        {
          'id': 'k1', 'user_id': usuarioDeTeste, 'name': 'Outro',
          'closing_day': 5, 'due_day': 12, 'archived': false, //
        },
        {
          'id': 'k2', 'user_id': usuarioDeTeste, 'name': 'Roxinho',
          'image_id': 'nubank', 'closing_day': 5, 'due_day': 12,
          'archived': false, //
        },
      ];
      final c = await com(nubankCartao);
      expect(c.destino.value, 'k:k2');
      await c.importar();
      expect(c.erro.value, isNull);
      expect(lancamentos(), isNotEmpty);
      for (final l in lancamentos()) {
        expect(l['card_id'], 'k2');
        expect(l['card_invoice_id'], isNotNull);
        expect(l['account_id'], isNull);
      }
    });

    test('a coluna Conta da planilha manda na linha dela', () async {
      final c = await com('Data;Descrição;Valor;Conta\n'
          '01/12/2026;Feira;-5,00;NUBANK\n'
          '02/12/2026;Feira;-5,00;Carteira\n'
          '03/12/2026;Feira;-5,00;Desconhecida\n');
      await c.importar();
      expect([for (final l in lancamentos()) l['account_id']], ['a2', 'a1', 'a2']);
    });
  });

  test('a categoria vem do que a pessoa já usou', () async {
    banco.tabelas['categories'] = [
      for (final (i, n) in ['Outros', 'Lanche'].indexed)
        {
          'id': 'cat$i', 'user_id': usuarioDeTeste, 'name': n,
          'type': 'expense', 'color': 0, 'icon': 'tag', 'sort_order': i, //
        },
    ];
    lancamentos().add({
      'id': 'antigo', 'user_id': usuarioDeTeste, 'description': 'PADARIA',
      'category': 'Lanche', 'type': 'expense', 'date': '2026-11-01', //
    });
    final c = await com(planilha);
    expect(c.leitura.value!.linhas.last.categoria, 'Lanche');
    expect(c.leitura.value!.linhas.last.natureza, NaturezaCsv.despesa);
  });

  test('um Excel é recusado com o que fazer', () async {
    final c = await tela();
    await c.abrir('extrato.xlsx',
        Uint8List.fromList([0x50, 0x4B, 3, 4, 0, 0, 0, 0, 1, 2]));
    expect(c.etapa.value, EtapaDaImportacao.inicio);
    expect(c.erro.value, contains('Salvar como'));
  });
}
