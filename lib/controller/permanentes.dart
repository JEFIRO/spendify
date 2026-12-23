import 'package:get/get.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/groups_controller/groups_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/plan_controller.dart';

/// Os controladores que sobrevivem às telas, e por isso à conta: ao sair, cada
/// um esquece o que leu; quando o Início aparece, cada um confere o seu.
List<LeDoBanco> get permanentes => [
      if (Get.isRegistered<SelectedMonthController>())
        Get.find<SelectedMonthController>(),
      if (Get.isRegistered<AccountsMonthController>())
        Get.find<AccountsMonthController>(),
      if (Get.isRegistered<CardsController>()) Get.find<CardsController>(),
      if (Get.isRegistered<ResumoCardsController>())
        Get.find<ResumoCardsController>(),
      if (Get.isRegistered<GroupsController>()) Get.find<GroupsController>(),
      if (Get.isRegistered<PlanController>()) Get.find<PlanController>(),
    ];

/// Cria os que o Início usa, e cada um já começa a ler o seu.
void lerOInicio() {
  // As contas são as do mês do cabeçalho: ele nasce junto.
  AccountsMonthController.instancia;
  CardsController.instancia;
  ResumoCardsController.instancia;
}
