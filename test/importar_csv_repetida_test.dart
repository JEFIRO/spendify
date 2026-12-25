// BUG-39: planilha com duas linhas iguais dava erro depois de já ter gravado.
//
// Duas passagens de ônibus no mesmo dia são duas linhas idênticas. As duas
// entram, mas a marca de "já importado" é uma só: gravar a mesma marca duas
// vezes o banco recusa. O erro aparecia com tudo já salvo, e quem tentava de
// novo gravava a planilha inteira outra vez.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/services/csv_import_service.dart';

import 'apoio/supabase_de_mentira.dart';

final _lancamentos = <Map<String, dynamic>>[];
final _marcas = <String>{};
var _importacoes = 0;

/// Com isto ligado, a marca falha por outro motivo: a rede caiu no meio.
var _marcaForaDoAr = false;

Future<http.Response> _banco(http.Request r) async {
  final tabela = r.url.pathSegments.last;
  if (r.method != 'POST') {
    return jsonDe(
        r,
        tabela == 'sms_imported_hashes'
            ? [for (final m in _marcas) {'sms_hash': m}]
            : const []);
  }
  final corpo = r.body.isEmpty ? null : jsonDecode(r.body);
  if (tabela == 'transactions') {
    _lancamentos.addAll((corpo as List).cast<Map<String, dynamic>>());
  } else if (tabela == 'csv_imports') {
    _importacoes++;
  } else if (tabela == 'sms_imported_hashes') {
    if (_marcaForaDoAr) return jsonDe(r, {'message': 'fora do ar'}, 500);
    // O mesmo que o `unique (user_id, sms_hash)`: um repetido derruba o lote,
    // a não ser que o pedido diga para ignorar os repetidos.
    final ignora =
        (r.headers['Prefer'] ?? r.headers['prefer'] ?? '')
            .contains('resolution=ignore-duplicates');
    final novas = <String>{};
    for (final linha in corpo as List) {
      final marca = linha['sms_hash'] as String;
      final repetida = _marcas.contains(marca) || !novas.add(marca);
      if (repetida && !ignora) {
        return jsonDe(r, {
          'message': 'duplicate key value violates unique constraint',
          'code': '23505',
        }, 409);
      }
    }
    _marcas.addAll(novas);
  }
  return jsonDe(r, const [], 201);
}

const _planilha = 'Data;Descrição;Valor\n'
    '01/12/2026;Passagem;-5,00\n'
    '01/12/2026;Passagem;-5,00\n'
    '02/12/2026;Padaria;-12,50\n';

void _abrir(CsvImportController c) {
  final lidas = CsvImportService.ler(_planilha);
  c.linhasBrutas.value = lidas;
  c.cabecalho.value = lidas.first;
  c.mapa.value = CsvImportService.sugerirColunas(lidas.first);
  c.reinterpretar();
}

void main() {
  setUpAll(() => iniciarSupabase(_banco));

  setUp(() {
    _lancamentos.clear();
    _marcas.clear();
    _importacoes = 0;
    _marcaForaDoAr = false;
  });

  Future<void> importar(WidgetTester t, CsvImportController c) async {
    await t.runAsync(c.importar);
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
  }

  Future<CsvImportController> tela(WidgetTester t) async {
    await t.pumpWidget(const GetMaterialApp(home: Scaffold()));
    final c = CsvImportController();
    await t.runAsync(c.carregar);
    _abrir(c);
    return c;
  }

  testWidgets('duas linhas iguais entram, com uma marca só', (t) async {
    final c = await tela(t);
    await importar(t, c);

    expect(_lancamentos, hasLength(3));
    expect(_marcas, hasLength(2));
    expect(_importacoes, 1);
    // A tela só se limpa quando a importação termina bem.
    expect(c.linhas, isEmpty);
  });

  testWidgets('a mesma planilha de novo não repete nada', (t) async {
    final c = await tela(t);
    await importar(t, c);
    _abrir(c);
    await importar(t, c);
    expect(_lancamentos, hasLength(3));

    // Nem depois de fechar e abrir a tela.
    final outra = await tela(t);
    expect(outra.novas, isEmpty);
  });

  testWidgets('se a marca falhar, tentar de novo não grava em dobro',
      (t) async {
    final c = await tela(t);
    _marcaForaDoAr = true;
    await importar(t, c);
    _marcaForaDoAr = false;
    await importar(t, c);
    expect(_lancamentos, hasLength(3));
  });
}
