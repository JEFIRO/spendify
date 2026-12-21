// Entrada mínima para rodar só a tela de resumo mensal, sem subir o app
// inteiro (sem Supabase, sem autenticação).
//
//   flutter run -t lib/main_monthly.dart

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/data/mock/mock_transaction_repository.dart';
import 'package:spendify/view/monthly/monthly_screen.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sem isto, DateFormat com locale 'pt_BR' lança em tempo de execução.
  await initializeDateFormatting('pt_BR', null);
  runApp(const MonthlyApp());
}

class MonthlyApp extends StatelessWidget {
  const MonthlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Resumo mensal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: MonthlyTokens.fundo,
        colorScheme: const ColorScheme.dark(
          primary: MonthlyTokens.coral,
          surface: MonthlyTokens.fundo,
          error: MonthlyTokens.negativo,
        ),
        splashFactory: InkSparkle.splashFactory,
      ),
      // A demonstração roda com o mock; a home do app usa o ledger real.
      home: MonthlyScreen(fonte: MockTransactionRepository()),
    );
  }
}
