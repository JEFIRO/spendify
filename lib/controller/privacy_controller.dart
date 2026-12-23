import 'dart:convert';
import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import 'package:spendify/auditoria/audit_logger.dart';
import '../data/repositories/privacy_repository.dart';
import '../services/csv_seguro.dart';
import '../widgets/toast/custom_toast.dart';

/// A versão dos textos que o cliente aceitou.
///
/// Mudar o texto da política sem mudar esta constante faria o registro de
/// consentimento apontar para algo que o cliente nunca leu.
const String versaoDosTextos = '2026-12-4';

class PrivacyController extends GetxController {
  PrivacyController({PrivacyRepository? repo})
      : _repo = repo ?? const PrivacyRepository();

  final PrivacyRepository _repo;

  final prefs = <String, bool>{}.obs;
  final consentimentos = <Map<String, dynamic>>[].obs;
  final carregando = false.obs;
  final exportando = false.obs;

  /// Os sete alertas da seção 6 do PRD, na ordem em que ela os lista.
  static const alertas = <String, String>{
    'lembrete_registro': 'Lembrar de registrar movimentações',
    'vencimento_contas': 'Vencimento de contas e faturas',
    'fechamento_fatura': 'Fechamento de fatura',
    'encerramento_mes': 'Encerramento do mês',
    'pedido_complemento': 'Pedido de complementação',
    'reuniao': 'Reunião mensal',
    'relatorio_liberado': 'Relatório liberado',
  };

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final p = await _repo.preferencias();
      prefs.value = {
        for (final k in alertas.keys) k: p[k] == true,
      };
      consentimentos.value = await _repo.consentimentos();
    } catch (e) {
      CustomToast.errorToast('Não deu para carregar', 'Puxe para tentar de novo.');
    } finally {
      carregando.value = false;
    }
  }

  bool ligado(String campo) => prefs[campo] ?? true;

  Future<void> alternar(String campo, bool valor) =>
      audited('alterar_aviso', otimista: true, () async {
    final antes = ligado(campo);
    prefs[campo] = valor; // responde na hora; desfaz se o banco recusar
    try {
      await _repo.salvarPreferencia(campo, valor);
    } catch (e) {
      prefs[campo] = antes;
      AuditLogger.marcarRollback();
      CustomToast.errorToast('Não deu para salvar', 'Tente de novo.');
    }
  });

  bool aceitou(String tipo) =>
      consentimentos.any((c) => c['tipo'] == tipo && c['revogado_em'] == null);

  Future<void> aceitar(String tipo) async {
    try {
      await _repo.aceitar(tipo, versaoDosTextos);
      consentimentos.value = await _repo.consentimentos();
    } catch (e) {
      CustomToast.errorToast('Não deu para registrar', 'Tente de novo.');
    }
  }

  /// Exporta tudo em JSON e CSV, e abre o menu de compartilhar do sistema.
  ///
  /// Os dois formatos juntos de propósito: o JSON é completo e serve para
  /// levar os dados a outro lugar; o CSV das movimentações é o que a pessoa
  /// consegue abrir e ler. Exportar só JSON cumpriria a LGPD no papel.
  Future<void> exportarMeusDados() async {
    if (exportando.value) return;
    exportando.value = true;
    try {
      final dados = await _repo.exportarTudo();

      final movs = (dados['movimentacoes'] as List?) ?? const [];
      final csv = CsvSeguro.arquivo(
        ['Data', 'Descrição', 'Categoria', 'Tipo', 'Valor'],
        movs.map<List<Object?>>((m) {
          final t = Map<String, dynamic>.from(m as Map);
          return [
            t['date'],
            t['description'],
            t['category'],
            t['type'] == 'income' ? 'Receita' : 'Despesa',
            t['amount'],
          ];
        }).toList(),
      );

      final agora = DateTime.now();
      final carimbo =
          '${agora.year}-${agora.month.toString().padLeft(2, '0')}-${agora.day.toString().padLeft(2, '0')}';

      await Share.shareXFiles([
        XFile.fromData(
          _bytes(_repo.exportarTudoComoTexto(dados)),
          name: 'meus-dados-$carimbo.json',
          mimeType: 'application/json',
        ),
        XFile.fromData(
          _bytes(csv),
          name: 'minhas-movimentacoes-$carimbo.csv',
          mimeType: 'text/csv',
        ),
      ], text: 'Seus dados do AppCarlos');
    } catch (e) {
      CustomToast.errorToast('Não deu para exportar', 'Tente de novo em instantes.');
    } finally {
      exportando.value = false;
    }
  }

  Future<Map<String, dynamic>?> excluirConta() async {
    try {
      final r = await _repo.excluirConta();
      await AuditLogger.esquecerConta();
      return r;
    } catch (e) {
      CustomToast.errorToast('Não deu para excluir', 'Tente de novo ou fale com o suporte.');
      return null;
    }
  }
}

/// UTF-8 de verdade.
///
/// A primeira versão disto era um encoder caseiro que devolvia lista vazia —
/// a exportação teria saído com os dois arquivos em branco, e o cliente só
/// descobriria ao abrir. `utf8.encode` existe para isso.
Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));
