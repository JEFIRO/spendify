import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:spendify/auditoria/iniciar.dart';
import 'package:spendify/auditoria/telas.dart';
import 'package:spendify/config/identidade.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/theme_controller.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/connectivity_service.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/services/registro_de_rede.dart';
import 'package:spendify/services/widget_service.dart';
import 'package:spendify/widgets/app_shell_keys.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart' as dotenv;
import 'package:intl/intl.dart';

// Tudo dentro da mesma zona: o erro que ninguém tratou vai para a auditoria.
Future<void> main() async => runZonedGuarded(_abrir, erroDaZona);

Future<void> _abrir() async {
  WidgetsFlutterBinding.ensureInitialized();
  ouvirErros();
  GoogleFonts.config.allowRuntimeFetching = true;

  await initializeDateFormatting('pt_BR', null);
  Intl.defaultLocale = 'pt_BR';
  await dotenv.dotenv.load(fileName: '.env');
  await NotificationService.initialize();
  await WidgetService.init();
  Get.put(ConnectivityService(), permanent: true);
  final supaUri = dotenv.dotenv.env['SUPABASE_URL'];
  final supaAnon = dotenv.dotenv.env['SUPABASE_ANONKEY'];
  await Supabase.initialize(
    url: supaUri!,
    anonKey: supaAnon!,
    // O registro mede o que chega a ir à rede. No release só a auditoria do
    // piloto o lê, e só depois do aceite do termo.
    httpClient: CacheDeLeitura(RegistroDeRede()),
  );
  await iniciarAuditoria(supabaseC);

  runApp(const MyApp());
}

SupabaseClient get supabaseC =>
    LeituraDeTela.cliente ?? Supabase.instance.client;
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeController = Get.put(ThemeController());

    return Obx(
      () => GetMaterialApp(
        debugShowCheckedModeBanner: false,
        title: Identidade.nome,
        theme: AppTheme.lightTheme(),
        darkTheme: AppTheme.darkTheme(),
        themeMode: themeController.themeMode,
        scaffoldMessengerKey: scaffoldMessengerKey,
        navigatorObservers: [observadorDeRotas, observadorDeTelas],
        initialRoute: Routes.SPLASH,
        getPages: AppPages.routes,
        locale: const Locale('pt', 'BR'),
        fallbackLocale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        defaultTransition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }
}
