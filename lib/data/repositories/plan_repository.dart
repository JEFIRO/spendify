import '../../main.dart';
import '../../model/plano.dart';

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
      return Plano.fromJson(Map<String, dynamic>.from(j as Map));
    } catch (_) {
      return Plano.gratuito;
    }
  }
}
