import 'package:spendify/auditoria/audit_logger.dart';
import '../../main.dart';
import '../../model/plano.dart';
import '../../services/cache_de_leitura.dart';

/// Lê o plano efetivo do cliente.
class PlanRepository {
  const PlanRepository();

  String get _uid => supabaseC.auth.currentUser?.id ?? '';

  /// Pergunta ao banco qual plano vale.
  ///
  /// Em caso de falha devolve o gratuito, nunca nulo: ver [Plano.gratuito].
  Future<Plano> meu({String? userId}) async {
    try {
      final j = await supabaseC.rpc('my_plan', params: {
        'p_user': userId ?? _uid,
      });
      if (j == null) return Plano.gratuito;
      final plano = Plano.fromJson(Map<String, dynamic>.from(j as Map));
      if (userId == null) AuditLogger.plano(plano.codigo);
      return plano;
    } catch (_) {
      LeituraDeTela.falhou();
      return Plano.gratuito;
    }
  }
}
