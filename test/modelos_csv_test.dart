// Os modelos de planilha: criar, reconhecer, editar, excluir e levar para outro
// aparelho.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/importacao_de_mentira.dart';
import 'apoio/planilhas.dart';
import 'apoio/supabase_de_mentira.dart';

late BancoDeMentira banco;

const debitoCredito = 'Dia;Texto;Saiu;Entrou\n'
    '01/12/2026;Mercado;50,00;\n'
    '02/12/2026;Freela;;300,00\n';

ModeloCsv modeloDe(LeituraCsv l, String nome) =>
    ModeloCsv.novo(nome: nome, assinatura: l.assinatura, formato: l.formato);

/// O que importa de uma leitura, para comparar duas.
List<Object?> resumo(LeituraCsv l) => [
      for (final x in l.linhas) (x.data, x.valor, x.descricao, x.hash),
    ];

void main() {
  setUpAll(() => iniciarSupabase((http.Request r) => banco.responder(r)));

  setUp(() async {
    Get.reset();
    await comPlano();
    SharedPreferences.setMockInitialValues({});
    banco = BancoDeMentira()..comImportacao();
    banco.tabelas['accounts'] = [
      {'id': 'a1', 'user_id': usuarioDeTeste, 'name': 'Conta', 'kind': 'checking'},
    ];
    banco.comSaldos();
  });

  /// O que corre por trás, sem espera na tela.
  Future<void> porTras() => Future.delayed(const Duration(milliseconds: 80));

  Future<CsvImportController> com(String texto) async {
    final c = CsvImportController();
    await c.carregar();
    await c.abrir('e.csv', Uint8List.fromList(utf8.encode(texto)));
    return c;
  }

  final colunasDebitoCredito = const FormatoCsv(colunas: {
    0: CampoCsv.data,
    1: CampoCsv.descricao,
    2: CampoCsv.debito,
    3: CampoCsv.credito,
  });

  test('do extrato do Nubank nasce um modelo que lê igual', () {
    final original = lerTexto(nubankConta);
    final m = modeloDe(original, 'Meu Nu');
    final comEle = lerTexto(nubankConta, modelos: [m]);
    expect(comEle.origem, OrigemDoModelo.usuario);
    expect(comEle.modeloId, m.id);
    expect(resumo(comEle), resumo(original));
  });

  test('a segunda importação do mesmo layout usa o modelo sem perguntar',
      () async {
    final c = await com(debitoCredito);
    await c.ajustar(colunasDebitoCredito);
    expect([for (final l in c.leitura.value!.linhas) l.valor], [-50, 300]);
    await c.importar();
    expect(c.podeGuardarModelo, isTrue);
    expect(await c.guardarModelo('Débito e crédito'), isNull);
    expect(c.podeGuardarModelo, isFalse);
    await porTras();

    final outra = await com('Dia;Texto;Saiu;Entrou\n05/12/2026;Luz;80,00;\n');
    expect(outra.nomeDoModelo, 'Débito e crédito');
    expect(outra.leitura.value!.linhas.single.valor, -80);
    expect(outra.podeGuardarModelo, isFalse);
    await outra.importar();
    await porTras();
    expect(modelosCsv().modelos.single.usos, 2);
    // E foi para a conta.
    expect(banco.tabela('csv_models'), isNotEmpty);
  });

  group('quem ganha', () {
    test('usuário, depois pronto, depois a leitura automática', () {
      expect(lerTexto(nubankConta).origem, OrigemDoModelo.pronto);
      expect(lerTexto(debitoCredito, ajuste: null).origem,
          OrigemDoModelo.generico);
      final meu = modeloDe(lerTexto(nubankConta), 'Meu');
      expect(lerTexto(nubankConta, modelos: [meu]).origem,
          OrigemDoModelo.usuario);
      expect(
          lerTexto(nubankConta, modelos: [meu], forcado: 'nubank_conta').origem,
          OrigemDoModelo.pronto);
      expect(
          lerTexto(nubankConta, modelos: [meu], forcado: lerSemModelo).origem,
          OrigemDoModelo.generico);
    });

    test('entre dois que casam, o usado por último; o padrão passa na frente',
        () {
      final l = lerTexto(nubankConta);
      final velho = modeloDe(l, 'Velho').copyWith(usadoEm: DateTime.utc(2026, 1));
      final novo = modeloDe(l, 'Novo').copyWith(usadoEm: DateTime.utc(2026, 9));
      expect(lerTexto(nubankConta, modelos: [velho, novo]).modeloId, novo.id);
      expect(
          lerTexto(nubankConta,
              modelos: [velho.copyWith(padraoDaConta: true), novo]).modeloId,
          velho.id);
    });
  });

  test('editar o modelo não toca no que já entrou', () async {
    final c = await com(nubankConta);
    await c.guardarModelo('Meu Nu');
    await c.importar();
    final antes = jsonEncode(banco.tabela('transactions'));
    final m = modelosCsv().modelos.single;
    await modelosCsv()
        .salvar(m.copyWith(formato: m.formato.copyWith(inverterSinais: true)));
    await porTras();
    expect(jsonEncode(banco.tabela('transactions')), antes);
  });

  test('excluir tira da lista, e desfazer devolve', () async {
    final m = modeloDe(lerTexto(nubankConta), 'Meu Nu');
    final ctrl = modelosCsv();
    await ctrl.carregar();
    await ctrl.salvar(m);
    await ctrl.excluir(m);
    expect(ctrl.modelos, isEmpty);
    // O nome foi usado nesse meio-tempo.
    await ctrl.salvar(modeloDe(lerTexto(nubankConta), 'Meu Nu'));
    await ctrl.recuperar(m);
    expect(ctrl.modelos.map((m) => m.nome), containsAll(['Meu Nu', 'Meu Nu 2']));
  });

  test('duplicar um pronto o deixa editável, e ele reconhece o arquivo',
      () async {
    final ctrl = modelosCsv();
    await ctrl.carregar();
    final copia = await ctrl.duplicarPronto(modeloPronto('nubank_conta')!);
    final l = lerTexto(nubankConta, modelos: ctrl.modelos);
    expect(l.modeloId, copia.id);
    expect(resumo(l), resumo(lerTexto(nubankConta)));
    // Usado uma vez, passa a ser do arquivo de verdade.
    await ctrl.usou(copia.id, l);
    expect(ctrl.modelos.single.assinatura, l.assinatura);
    // Num arquivo de outro banco ele não se mete.
    expect(lerTexto(bradesco, modelos: ctrl.modelos).origem,
        OrigemDoModelo.pronto);
  });

  group('arquivo .json', () {
    test('exportar e importar dá o mesmo resultado', () async {
      final original = modeloDe(
          lerTexto(debitoCredito, ajuste: colunasDebitoCredito), 'Meu');
      final texto = original.paraArquivo();
      final ctrl = modelosCsv();
      await ctrl.carregar();
      final volta = await ctrl.importar(texto);
      expect(volta.id, isNot(original.id));
      expect(resumo(lerTexto(debitoCredito, modelos: [volta])),
          resumo(lerTexto(debitoCredito, modelos: [original])));
    });

    test('não leva conta, uso nem nada da planilha', () {
      final m = modeloDe(lerTexto(nubankConta), 'Meu').copyWith(
          destino: (conta: 'id-da-conta', cartao: null), usos: 9);
      final texto = m.paraArquivo();
      expect(texto, isNot(contains('id-da-conta')));
      expect((jsonDecode(texto) as Map).keys,
          {'tipo', 'versao', 'nome', 'assinatura', 'formato'});
      for (final l in lerTexto(nubankConta).linhas) {
        expect(texto, isNot(contains(l.descricao)));
      }
    });

    test('malformado é recusado com uma frase clara', () {
      String motivo(String t) {
        try {
          ModeloCsv.doArquivo(t);
          return 'aceitou';
        } on ModeloInvalido catch (e) {
          return e.mensagem;
        }
      }

      final bom = jsonDecode(modeloDe(lerTexto(nubankConta), 'M').paraArquivo())
          as Map<String, dynamic>;
      expect(motivo('isto não é json'), contains('não é um modelo'));
      expect(motivo('[]'), contains('não é um modelo'));
      expect(motivo('{"tipo":"outra coisa"}'), contains('não é um modelo'));
      expect(motivo(jsonEncode({...bom, 'versao': 99})), contains('mais nova'));
      expect(motivo(jsonEncode({...bom, 'nome': ''})), contains('incompleto'));
      expect(
          motivo(jsonEncode({
            ...bom,
            'formato': {'colunas': {'0': 'planeta'}},
          })),
          contains('incompleto'));
      expect(
          motivo(jsonEncode({
            ...bom,
            'formato': {'colunas': {'0': 'data'}},
          })),
          contains('data'));
    });
  });

  test('sem Data e Valor não salva; nome repetido também não', () async {
    final ctrl = modelosCsv();
    await ctrl.carregar();
    final bom = modeloDe(lerTexto(nubankConta), 'Banco');
    expect(
        await ctrl.salvar(bom.copyWith(
            formato: const FormatoCsv(colunas: {0: CampoCsv.data}))),
        contains('valor'));
    expect(await ctrl.salvar(bom), isNull);
    expect(await ctrl.salvar(modeloDe(lerTexto(bradesco), ' BANCO ')),
        contains('já tem'));
    expect(await ctrl.salvar(modeloDe(lerTexto(bradesco), '  ')),
        contains('nome'));
  });

  test('um padrão por conta', () async {
    final ctrl = modelosCsv();
    await ctrl.carregar();
    final l = lerTexto(nubankConta);
    for (final n in ['A', 'B']) {
      await ctrl.salvar(
          modeloDe(l, n).copyWith(destino: (conta: 'a1', cartao: null)));
    }
    ModeloCsv de(String n) => ctrl.modelos.firstWhere((m) => m.nome == n);
    await ctrl.definirPadrao(de('A'), padrao: true);
    await ctrl.definirPadrao(de('B'), padrao: true);
    expect(de('A').padraoDaConta, isFalse);
    expect(de('B').padraoDaConta, isTrue);
  });

  group('sincronizar', () {
    test('o que veio de outro aparelho aparece, e a mudança mais nova vence',
        () async {
      final l = lerTexto(nubankConta);
      final deLa = modeloDe(l, 'De lá');
      banco.tabela('csv_models').add({...deLa.toJson(), 'user_id': usuarioDeTeste});
      final ctrl = modelosCsv();
      await ctrl.carregar();
      await porTras();
      expect(ctrl.modelos.single.nome, 'De lá');

      banco.tabela('csv_models').single['deleted_at'] =
          banco.tabela('csv_models').single['updated_at'] =
              DateTime.now().add(const Duration(minutes: 1)).toUtc().toIso8601String();
      await ctrl.carregar();
      await porTras();
      expect(ctrl.modelos, isEmpty);
    });

    test('sem rede, fica no aparelho e abre de novo com ele', () async {
      banco.rede = Rede.semRede;
      final ctrl = modelosCsv();
      await ctrl.carregar();
      await ctrl.salvar(modeloDe(lerTexto(nubankConta), 'Offline'));
      await porTras();
      Get.reset();
      await modelosCsv().carregar();
      expect(modelosCsv().modelos.single.nome, 'Offline');
    });
  });
}
