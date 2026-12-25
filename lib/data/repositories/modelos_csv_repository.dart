// Os modelos de planilha da pessoa: no aparelho e na conta dela.
//
// O aparelho manda na tela, porque importar não pode depender de rede. Sincronizar
// é juntar os dois lados e mandar só o que daqui é mais novo.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class ModelosCsvRepository {
  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  // Cada conta tem os dela: o aparelho pode ser da família.
  String get _chave => 'modelos_csv_$_uid';

  Future<List<ModeloCsv>> doAparelho() async {
    final texto = (await SharedPreferences.getInstance()).getString(_chave);
    if (texto == null) return const [];
    return [
      for (final j in jsonDecode(texto) as List)
        if (ModeloCsv.doBanco((j as Map).cast<String, dynamic>())
            case final m?)
          m,
    ];
  }

  Future<void> guardar(List<ModeloCsv> modelos) async =>
      (await SharedPreferences.getInstance()).setString(
          _chave, jsonEncode([for (final m in modelos) m.toJson()]));

  /// Junta [daqui] com o que está na conta e devolve como ficou.
  Future<List<ModeloCsv>> sincronizar(List<ModeloCsv> daqui) async {
    final deLa = [
      for (final j in await supabaseC
          .from('csv_models')
          .select()
          .eq('user_id', _uid)
          .limit(500))
        if (ModeloCsv.doBanco(j) case final m?) m,
    ];
    var todos = juntarModelos(daqui, deLa);
    final la = {for (final m in deLa) m.id: m.atualizadoEm};
    // As exclusões vão primeiro: elas liberam o nome.
    final faltam = [
      for (final m in todos)
        if (la[m.id] == null || m.atualizadoEm.isAfter(la[m.id]!)) m,
    ]..sort((a, b) => (a.ativo ? 1 : 0) - (b.ativo ? 1 : 0));

    for (final m in faltam) {
      final gravado = await _enviar(m, todos);
      if (!identical(gravado, m)) {
        todos = [for (final t in todos) t.id == m.id ? gravado : t];
      }
    }
    return todos;
  }

  Future<ModeloCsv> _enviar(ModeloCsv m, List<ModeloCsv> todos) =>
      audited('sincronizar_modelos_csv', () async {
        for (var tentativa = 0;; tentativa++) {
          try {
            await supabaseC.from('csv_models').upsert(
                {...m.toJson(), 'user_id': _uid});
            return m;
          } on PostgrestException catch (e) {
            if (tentativa == 2) rethrow;
            if (e.code == '23505') {
              // Outro aparelho criou um com o mesmo nome.
              m = m.copyWith(
                  nome: nomeLivre(m.nome, todos.where((t) => t.id != m.id)));
            } else if (e.code == '23503') {
              // A conta ou o cartão padrão não existe mais.
              m = m.copyWith(
                  destino: (conta: null, cartao: null), padraoDaConta: false);
            } else {
              rethrow;
            }
          }
        }
      });
}
