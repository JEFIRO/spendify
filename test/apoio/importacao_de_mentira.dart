// As funções da migração 0045 sobre o banco de mentira. A regra de verdade é
// conferida no Postgres, em supabase/tests/0022; aqui só o bastante para a tela.

import 'package:get/get.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/data/repositories/plan_repository.dart';
import 'package:spendify/model/plano.dart';

import 'banco_de_mentira.dart';
import 'supabase_de_mentira.dart';

class _Planos extends PlanRepository {
  final int? limite;
  const _Planos(this.limite);
  @override
  Future<Plano> meu({String? userId}) async => Plano(
      codigo: 'complete',
      nome: 'Completo',
      limiteCsvMes: limite,
      exporta: true,
      temProfissional: false);
}

/// Sem limite de importações, a não ser que o teste seja sobre ele.
Future<void> comPlano({int? limite}) async {
  Get.put(PlanController(repo: _Planos(limite)), permanent: true);
  await planoAtual().carregar();
}

extension ImportacaoDeMentira on BancoDeMentira {
  List<LinhaDoBanco> tabela(String nome) => tabelas[nome] ??= [];

  /// [falhaEm] derruba a gravação ao chegar nessa linha.
  void comImportacao({int? Function()? falhaEm}) {
    funcoes['importar_planilha'] = (p) {
      final lotes = tabela('csv_imports');
      final feito = lotes.where((l) => l['id'] == p['p_id']).firstOrNull;
      if (feito != null) {
        return {
          'importadas': feito['row_count'],
          'repetidas': feito['skipped_count'],
        };
      }
      final marcas = {
        for (final h in tabela('sms_imported_hashes')) h['sms_hash'],
      };
      final linhas = (p['p_linhas'] as List).cast<Map<String, dynamic>>();
      final novas = [
        for (final l in linhas)
          if (l['forcar'] == true ||
              !marcas.contains(l['marca']) &&
                  !marcas.contains(l['marca_antiga']))
            l,
      ];
      // Só escreve depois de saber que tudo passa, como uma transação.
      final cai = falhaEm?.call();
      if (cai != null && cai < novas.length) {
        throw const ErroDoBanco(
            '23514', 'O mês de 11/2026 está fechado para edição.');
      }
      final repetidas =
          linhas.length - novas.length + (p['p_fora'] as int? ?? 0);
      if (novas.isNotEmpty) {
        lotes.add({
          'id': p['p_id'],
          'user_id': usuarioDeTeste,
          'file_name': p['p_arquivo'],
          'model_name': p['p_modelo'],
          'row_count': novas.length,
          'skipped_count': repetidas,
          'imported_at': DateTime.now().toUtc().toIso8601String(),
          'undone_at': null,
        });
        for (final (i, l) in novas.indexed) {
          tabela('transactions').add({
            ...l
              ..remove('marca_antiga')
              ..remove('forcar'),
            'id': '${p['p_id']}-$i',
            'user_id': usuarioDeTeste,
            'source': 'csv',
            'import_id': p['p_id'],
          });
          final marca = l.remove('marca');
          if (!marcas.add(marca)) continue;
          tabela('sms_imported_hashes').add({
            'user_id': usuarioDeTeste,
            'sms_hash': marca,
            'import_id': p['p_id'],
          });
        }
      }
      return {'importadas': novas.length, 'repetidas': repetidas};
    };
    funcoes['desfazer_importacao'] = (p) {
      bool doLote(LinhaDoBanco l) => l['import_id'] == p['p_id'];
      final sairam = tabela('transactions').where(doLote).length;
      tabela('transactions').removeWhere(doLote);
      tabela('sms_imported_hashes').removeWhere(doLote);
      tabela('csv_imports').firstWhere((l) => l['id'] == p['p_id'])[
          'undone_at'] = DateTime.now().toUtc().toIso8601String();
      return sairam;
    };
    funcoes['mudar_lancamentos'] = (p) {
      final ids = (p['p_ids'] as List).toSet();
      bool passa(LinhaDoBanco l) => ids.contains(l['id']);
      final quantas = tabela('transactions').where(passa).length;
      if (p['p_campos'] case final Map campos) {
        for (final l in tabela('transactions').where(passa)) {
          l.addAll(campos.cast<String, dynamic>());
        }
      } else {
        tabela('transactions').removeWhere(passa);
      }
      return quantas;
    };
  }
}
