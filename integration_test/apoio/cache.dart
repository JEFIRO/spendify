import 'package:get/get.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/services/cache_de_leitura.dart';

/// Esvazia o cache do app antes de uma abertura a frio: o que está guardado no
/// aparelho e os meses que ficam na memória.
///
/// A linha de base foi medida sem cache nenhum para esvaziar.
Future<void> esvaziarCache() async {
  if (Get.isRegistered<SelectedMonthController>()) {
    final fonte = Get.find<SelectedMonthController>().fonte;
    if (fonte is MesRecalculavel) (fonte as MesRecalculavel).esquecer();
  }
  AccountsRepository.esquecer();
  await CacheDeLeitura.atual?.limpar();
}
