// Encerrar a sessão, de onde quer que o cliente esteja.
//
// Morava dentro do HomeController, que é da carteira. Quem entra no painel
// do profissional nunca chega lá: aquela tela é a raiz dele, não tem
// gaveta e o voltar fecha o app — ficava preso na conta, sem saída.
// A regra é a mesma nos dois lugares, então ela sai do controlador e passa
// a ser chamada pelos dois.

import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// O que o aparelho guardava da sessão e precisa esquecer junto.
const _doAparelho = ['name', 'email', 'walkthrough_shown_v1'];

/// Sai da conta e volta para o login.
///
/// A ida para o login acontece mesmo se o servidor recusar: quem pediu para
/// sair não pode continuar olhando a conta por causa de uma falha de rede.
Future<void> sairDaConta() async {
  // Antes de sair: depois, o registro já seria de conta nenhuma.
  AuditLogger.registrar('acao', acao: 'sair', ok: true);
  final prefs = await SharedPreferences.getInstance();
  // O que a tela já mostrou como feito ainda pode estar gravando.
  await FilaDeOperacoes.instancia
      .esvaziar()
      .timeout(const Duration(seconds: 5), onTimeout: () {});
  try {
    await supabaseC.auth.signOut();
  } on AuthException catch (e) {
    CustomToast.errorToast('Erro', e.message);
  } catch (_) {
    CustomToast.errorToast('Erro', 'Ocorreu um erro inesperado');
  } finally {
    for (final chave in _doAparelho) {
      await prefs.remove(chave);
    }
    esquecerFalhas();
    Mudancas.instancia.limpar();
    if (Get.isRegistered<SelectedMonthController>()) {
      Get.find<SelectedMonthController>().limpar();
    }
    if (Get.isRegistered<AccountsMonthController>()) {
      Get.find<AccountsMonthController>().limpar();
    }
    if (Get.isRegistered<CardsController>()) {
      Get.find<CardsController>().limpar();
    }
    Get.offAllNamed(Routes.LOGIN);
  }
}
