import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import 'package:spendify/config/identidade.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import '../data/repositories/privacy_repository.dart';
import '../services/csv_seguro.dart';
import '../services/prd_alerts_service.dart';
import '../widgets/toast/custom_toast.dart';
import 'le_do_banco.dart';

/// A versão dos textos que o cliente aceitou.
///
/// Mudar o texto da política sem mudar esta constante faria o registro de
/// consentimento apontar para algo que o cliente nunca leu.
const String versaoDosTextos = '2026-12-4';

/// O que se aceita em "Registro por áudio", igual em Privacidade e dados e
/// antes da primeira fala.
const String textoDoAceiteDeAudio =
    'O serviço de voz do celular transforma sua fala em texto e pode enviar o '
    'áudio pela internet para isso. O app não guarda o áudio.';

/// O que se aceita em "Acompanhamento profissional", igual em Privacidade e
/// dados e no Fechamento do mês. Sem este aceite, o banco não deixa o
/// profissional ver nada.
const String textoDoAceiteProfissional =
    'Autoriza o profissional vinculado a ver suas movimentações para revisar o mês.';

class PrivacyController extends GetxController with LeDoBanco {
  PrivacyController({PrivacyRepository? repo})
      : _repo = repo ?? const PrivacyRepository();

  final PrivacyRepository _repo;

  /// Os alertas que o cliente deixou ligados.
  final _ligados = <String>[].obs;
  final consentimentos = <Map<String, dynamic>>[].obs;
  @override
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

  @override
  Future<Mostrar> ler() async {
    final (gravadas, aceites) =
        await (_repo.preferencias(), _repo.consentimentos()).wait;
    return () {
      _ligados.assignAll(alertas.keys.where((k) => gravadas[k] == true));
      consentimentos.assignAll(aceites);
    };
  }

  @override
  void aoFalhar(Object erro) => CustomToast.errorToast(
      'Não deu para carregar', 'Puxe para tentar de novo.');

  bool ligado(String campo) => _ligados.contains(campo);

  Future<void> alternar(String campo, bool valor) => mudar(
        _ligados,
        (atual) => [
          for (final c in atual)
            if (c != campo) c,
          if (valor) campo,
        ],
        gravar: () => _repo.salvarPreferencia(campo, valor),
        falhou: 'Não deu para salvar este aviso.',
        // Desligar vale agora, inclusive para o que já estava agendado.
        deu: PrdAlertsService.sincronizar,
      );

  bool aceitou(String tipo) => valendo(consentimentos, tipo);

  static bool valendo(List<Map<String, dynamic>> aceites, String tipo) =>
      aceites.any((c) => c['tipo'] == tipo && c['revogado_em'] == null);

  Future<void> aceitar(String tipo) async {
    final id = const Uuid().v4();
    await mudar(
      consentimentos,
      (atual) => [
        {
          'id': id,
          'tipo': tipo,
          'versao': versaoDosTextos,
          'aceito_em': DateTime.now().toUtc().toIso8601String(),
          'revogado_em': null,
        },
        ...atual,
      ],
      gravar: () => _repo.aceitar(tipo, versaoDosTextos, id: id),
      falhou: 'Não deu para registrar que você aceitou.',
    );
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
      // Anos de lançamentos viram texto fora da tela, que continua respondendo.
      final (json, csv) = await compute(_arquivos, await _repo.exportarTudo());

      final agora = DateTime.now();
      final carimbo =
          '${agora.year}-${agora.month.toString().padLeft(2, '0')}-${agora.day.toString().padLeft(2, '0')}';

      await Share.shareXFiles([
        XFile.fromData(
          json,
          name: 'meus-dados-$carimbo.json',
          mimeType: 'application/json',
        ),
        XFile.fromData(
          csv,
          name: 'minhas-movimentacoes-$carimbo.csv',
          mimeType: 'text/csv',
        ),
      ], text: 'Seus dados do ${Identidade.nome}');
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

/// O JSON completo e a planilha das movimentações, prontos para compartilhar.
(Uint8List, Uint8List) _arquivos(Map<String, dynamic> dados) {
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
  return (
    _bytes(const PrivacyRepository().exportarTudoComoTexto(dados)),
    _bytes(csv),
  );
}

/// UTF-8 de verdade.
///
/// A primeira versão disto era um encoder caseiro que devolvia lista vazia —
/// a exportação teria saído com os dois arquivos em branco, e o cliente só
/// descobriria ao abrir. `utf8.encode` existe para isso.
Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));
