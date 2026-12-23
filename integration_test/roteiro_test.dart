// O roteiro de medição, do lado do aparelho.
//
// Sobe o app de verdade contra o gateway local (tool/perf/gateway.mjs) e fica
// pedindo passos a ele. Os passos moram no PC, em tool/perf/roteiro.mjs: mudar
// um alvo ou incluir uma tela não pede instalar de novo, e o antes e o depois rodam
// exatamente a mesma lista. Quem comanda é tool/perf/medir.mjs.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/connectivity_service.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/services/registro_de_rede.dart';
import 'package:spendify/services/widget_service.dart';
import 'package:spendify/view/auth/forgot_password_screen.dart';
import 'package:spendify/view/auth/register_screen.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';
import 'package:spendify/view/wallet/add_transaction_screen.dart';
import 'package:spendify/view/wallet/edit_transaction_screen.dart';
import 'package:spendify/view/wallet/sms_import_screen.dart';
import 'package:spendify/widgets/common_bottom_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'apoio/cache.dart';
import 'apoio/medidor.dart';
import 'apoio/plataforma.dart';

const _gateway = 'http://127.0.0.1:54321';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmarkLive;

  testWidgets('roteiro', (t) async {
    fingirPlataforma(t.binding.defaultBinaryMessenger);
    // Um erro do app não pode encerrar a rodada: vira linha no registro.
    final aoErrar = FlutterError.onError;
    FlutterError.onError = (d) => debugPrint('ERRO DO APP ${d.exception}');

    final acabou = Completer<void>();
    runZonedGuarded(
      () => _rodar(t, binding).whenComplete(acabou.complete),
      (e, _) => debugPrint('ERRO SOLTO $e'),
    );
    await acabou.future;
    FlutterError.onError = aoErrar;
  }, timeout: Timeout.none);
}

Future<void> _rodar(
    WidgetTester t, IntegrationTestWidgetsFlutterBinding binding) async {
  final http = HttpClient();
  final plano = await _falar(http, 'GET', 'plano') ?? const {};
  await _subir(plano);

  final roteiro = _Roteiro(Medidor(t), binding, http);
  var passos = (plano['passos'] as List? ?? const []).cast<Json>();
  while (true) {
    for (final p in passos) {
      final r = await roteiro.executar(p);
      if (r != null) await _falar(http, 'POST', 'resultado', r);
    }
    // Fica à disposição: o PC pode mandar mais passos sem reabrir o app.
    final mais = await _falar(http, 'POST', 'pronto', {}) ?? const {};
    if (mais['fim'] == true) return;
    passos = (mais['passos'] as List? ?? const []).cast<Json>();
  }
}

/// O mesmo que `main()` faz, com o endereço do gateway no lugar do projeto e
/// sem a auditoria do piloto, que a linha de base não tinha: os lotes que ela
/// envia entrariam na conta das telas.
Future<void> _subir(Json plano) async {
  GoogleFonts.config.allowRuntimeFetching = true;
  await initializeDateFormatting('pt_BR', null);
  Intl.defaultLocale = 'pt_BR';
  await NotificationService.initialize();
  await WidgetService.init();
  Get.put(ConnectivityService(), permanent: true);

  // Com `manter`, é quem volta ao app: a sessão e o que ele guardou ficam.
  final manter = plano['manter'] == true;
  final prefs = await SharedPreferences.getInstance();
  if (!manter) await prefs.clear();
  // O passeio guiado cobre a tela na primeira abertura; ele tem hora própria.
  await prefs.setBool('walkthrough_shown_v1', true);

  await Supabase.initialize(
    url: _gateway,
    anonKey: 'local',
    httpClient: CacheDeLeitura(RegistroDeRede()),
  );
  if (!manter) await esvaziarCache();
  final login = plano['login'] as String?;
  if (login == null) {
    await supabaseC.auth.signOut(scope: SignOutScope.local);
  } else if (!manter || supabaseC.auth.currentSession == null) {
    await supabaseC.auth.signInWithPassword(email: login, password: 'local');
  }
}

Future<Json?> _falar(HttpClient http, String metodo, String rota,
    [Object? corpo]) async {
  final p = await http.openUrl(metodo, Uri.parse('$_gateway/__perf/$rota'));
  if (corpo != null) {
    p.headers.contentType = ContentType.json;
    p.add(utf8.encode(jsonEncode(corpo)));
  }
  final r = await p.close();
  final texto = await utf8.decodeStream(r);
  final j = texto.isEmpty ? null : jsonDecode(texto);
  return j is Map ? j.cast<String, dynamic>() : null;
}

class _Roteiro {
  _Roteiro(this.m, this.binding, this.http);
  final Medidor m;
  final IntegrationTestWidgetsFlutterBinding binding;
  final HttpClient http;

  /// Prepara, mede e desfaz um passo. Sem `etapa`, só executa.
  Future<Json?> executar(Json p) async {
    try {
      for (final g in _gestos(p['antes'])) {
        await _gesto(g);
        await m.repousar();
      }
    } catch (e) {
      debugPrint('PREPARO ${p['item']} ${p['etapa']}: $e');
      return {
        'item': p['item'],
        'etapa': p['etapa'],
        'erro': 'preparo: ${'$e'.split('\n').first}',
        'na_tela': m.textosDaTela(),
      };
    }
    if (p['etapa'] == null) return null;
    // Um passo que só existe enquanto o app pedir: a confirmação que some, o
    // diálogo que deixou de abrir.
    if (p['se'] case final Json alvo when _achar(alvo).evaluate().isEmpty) {
      return {
        'item': p['item'],
        'etapa': p['etapa'],
        'nota': 'o app não pede mais este passo',
      };
    }
    if (p['rolar'] == true && !m.temRolagem) {
      return {'item': p['item'], 'etapa': p['etapa'], 'nota': 'cabe na tela'};
    }

    final ate = p['ate'];
    Future<Json> medir() => m.medir(
          () => p['rolar'] == true ? m.rolar() : _gesto(p['gesto'] as Json),
          contarBuilds: p['builds'] == true,
          olhar: p['rolar'] != true,
          ate: ate is Map ? _achar(ate.cast()) : null,
          limite: Duration(seconds: p['limite'] as int? ?? 15),
        );

    late Json r;
    if (p['trace'] == true) {
      final trace = await binding.traceTimeline(() async => r = await medir());
      await _falar(http, 'POST', 'trace/${p['item']}', trace.toJson());
    } else {
      r = await medir();
    }
    if (p['rolar'] == true) m.aoTopo();
    debugPrint('PERF ${p['item']} ${p['etapa']} ${r['resposta_ms']}/'
        '${r['conteudo_ms']}/${r['completo_ms']} ms '
        '${r['requisicoes']} req ${r['erro'] ?? ''}');
    return {
      'item': p['item'],
      'etapa': p['etapa'],
      ...r,
      if (r['erro'] != null) 'na_tela': m.textosDaTela(),
    };
  }

  static Iterable<Json> _gestos(Object? g) => switch (g) {
        null => const [],
        final List<dynamic> l => l.cast<Json>(),
        _ => [g as Json],
      };

  Future<void> _gesto(Json g) async {
    final nav = Get.key.currentState;
    switch (g) {
      case {'toque': final Map<String, dynamic> alvo}:
        final f = _achar(alvo);
        if (g['trazer'] == true) await m.trazer(f);
        await m.tocar(f, n: alvo['n'] as int? ?? 0);
      case {'menu': final String destino}:
        // A gaveta abre fora da conta; o que se mede é a tela.
        await m.tocar(_achar({
          'dica': nav!.canPop() ? 'Abrir o menu' : 'Abrir menu',
        }));
        await m.repousar();
        await m.trazer(find.text(destino).last);
        await m.tocar(find.text(destino), n: -1);
      case {'voltar': _}:
        await m.voltar();
      case {'inicio': _}:
        nav!.popUntil((r) => r.isFirst);
      case {'digitar': final String texto, 'em': final Map<String, dynamic> a}:
        final f = _achar(a);
        m.digitar(a['n'] == null ? f : f.at(a['n'] as int), texto);
      case {
          'digitar': final List<dynamic> teclas,
          'em': final Map<String, dynamic> a
        }:
        for (final k in teclas) {
          m.digitar(_achar(a), k as String);
        }
      case {'tela': final String nome}:
        m.tocou();
        unawaited(_abrir(nome));
      case {'app': _}:
        m.tocou();
        runApp(const MyApp());
      case {'rolarAte': final Map<String, dynamic> alvo}:
        await m.trazer(_achar(alvo));
      case {'arrastar': final Map<String, dynamic> alvo, 'dy': final int dy}:
        await m.arrastar(_achar(alvo), dy, n: alvo['n'] as int? ?? 0);
      case {'frio': _}:
        await esvaziarCache();
      case {'esperar': final int ms}:
        await Future<void>.delayed(Duration(milliseconds: ms));
      case {'varios': final List<dynamic> lista}:
        // Toques seguidos, sem esperar a tela: troca rápida e toque duplo.
        var primeiro = true;
        for (final x in lista.cast<Json>()) {
          final alvo = (x['toque'] as Map).cast<String, dynamic>();
          final f = _achar(alvo).hitTestable();
          if (f.evaluate().isEmpty) continue;
          if (primeiro) m.tocou();
          primeiro = false;
          await m.t.tapAt(m.t.getCenter(f.at(alvo['n'] as int? ?? 0)));
          await Future<void>.delayed(
              Duration(milliseconds: x['pausa'] as int? ?? 120));
        }
      default:
        throw ArgumentError('gesto desconhecido: $g');
    }
  }

  static Finder _achar(Json a) {
    var f = switch (a) {
      {'texto': final String s} => find.text(s),
      {'contem': final String s} => find.textContaining(s),
      {'dica': final String s} => find.byWidgetPredicate((w) =>
          w is Tooltip && (w.message ?? '').startsWith(s) ||
          w is Semantics && (w.properties.label ?? '').startsWith(s)),
      {'icone': final int c} => find.byWidgetPredicate((w) =>
          w is Icon && w.icon?.codePoint == c ||
          w is PhosphorIcon && w.icon?.codePoint == c),
      {'tipo': final String s} =>
        find.byWidgetPredicate((w) => '${w.runtimeType}' == s),
      _ => throw ArgumentError('alvo desconhecido: $a'),
    };
    if (a['dentro'] case final Map<String, dynamic> pai) {
      f = find.descendant(of: _achar(pai), matching: f);
    }
    if (a['junto'] case final Map<String, dynamic> irmao) {
      // O alvo na mesma linha de outro: o menu da conta "Nubank".
      f = find.descendant(
        of: find.ancestor(of: _achar(irmao), matching: find.byType(InkWell)),
        matching: f,
      );
    }
    return f;
  }

  /// Telas do inventário que nenhum caminho do app abre hoje, ou que pedem um
  /// objeto para abrir.
  Future<void> _abrir(String nome) async {
    void garantir() {
      if (!Get.isRegistered<TransactionController>()) {
        Get.put(TransactionController());
      }
    }

    final casa =
        Get.isRegistered<HomeController>() ? Get.find<HomeController>() : null;
    switch (nome) {
      case 'cadastro':
        await Get.to(() => const RegisterScreen());
      case 'esqueci':
        await Get.to(() => const ForgotPasswordScreen());
      case 'politica':
        await Get.to(() => const PoliticaPrivacidadeScreen());
      case 'mensal':
        await Get.toNamed(Routes.MONTHLY);
      case 'sms':
        garantir();
        await Get.to(() => const SmsImportScreen());
      case 'lancamento_rapido':
        garantir();
        await Get.to(() => const AddTransactionScreen());
      case 'editar_antiga':
        garantir();
        await Get.to(() => EditTransactionScreen(
              transaction: casa!.transactions.first,
              categoryList: const [],
            ));
      case 'folha_comum':
        garantir();
        await Get.bottomSheet(const CommonBottomSheet(),
            isScrollControlled: true);
      default:
        throw ArgumentError('tela desconhecida: $nome');
    }
  }
}
