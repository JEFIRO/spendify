// Os modelos de planilha da pessoa, como a tela de importação e "Meus modelos" os
// veem. Tudo muda no aparelho na hora; a conta recebe por trás.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/modelos_csv_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';

/// Um só para as telas que o usam: o que uma salva a outra já mostra.
ModelosCsvController modelosCsv() => Get.isRegistered<ModelosCsvController>()
    ? Get.find<ModelosCsvController>()
    : Get.put(ModelosCsvController(), permanent: true);

class ModelosCsvController extends GetxController {
  final _repo = ModelosCsvRepository();

  final _todos = <ModeloCsv>[].obs;
  final carregando = false.obs;
  String? _dono;

  /// Os que existem, do usado há menos tempo para o mais antigo.
  List<ModeloCsv> get modelos => _todos.where((m) => m.ativo).toList()
    ..sort((a, b) =>
        (b.usadoEm ?? b.criadoEm).compareTo(a.usadoEm ?? a.criadoEm));

  ModeloCsv? porId(String? id) =>
      _todos.firstWhereOrNull((m) => m.ativo && m.id == id);

  /// Lê o aparelho e, por trás, a conta.
  Future<void> carregar() async {
    final uid = supabaseC.auth.currentUser?.id;
    if (_dono != uid) {
      // O controlador sobrevive à troca de conta; os modelos, não.
      _todos.clear();
      _dono = uid;
    }
    if (uid == null) return;
    carregando.value = _todos.isEmpty;
    try {
      final daqui = await _repo.doAparelho();
      if (_dono == uid) _todos.assignAll(juntarModelos(_todos, daqui));
    } catch (e) {
      debugPrint('ModelosCsvController.carregar: $e');
    } finally {
      carregando.value = false;
    }
    unawaited(_sincronizar());
  }

  Future<void>? _emCurso;
  var _denovo = false;

  /// Um de cada vez. O que mudar no meio vai na próxima volta.
  Future<void> _sincronizar() {
    if (_emCurso case final atual?) {
      _denovo = true;
      return atual;
    }
    return _emCurso = () async {
      final uid = _dono;
      try {
        do {
          _denovo = false;
          final juntos = await _repo.sincronizar(_todos.toList());
          if (_dono != uid) return;
          _todos.assignAll(juntarModelos(_todos, juntos));
          await _repo.guardar(_todos);
        } while (_denovo);
      } catch (e) {
        // Fica no aparelho e vai na próxima vez que alguém abrir a tela.
        debugPrint('ModelosCsvController._sincronizar: $e');
      } finally {
        _emCurso = null;
      }
    }();
  }

  Future<void> _por(List<ModeloCsv> mudados) async {
    final ids = {for (final m in mudados) m.id};
    _todos.assignAll([
      for (final m in _todos)
        if (!ids.contains(m.id)) m,
      ...mudados,
    ]);
    await _repo.guardar(_todos);
    unawaited(_sincronizar());
  }

  /// Cria ou edita. Devolve o que impede de salvar, ou nulo quando salvou.
  Future<String?> salvar(ModeloCsv m) async {
    final problema = problemaDoModelo(m, _todos);
    if (problema != null) return problema;
    if (_todos.any((o) => o.id == m.id)) {
      await audited('editar_modelo_csv', () => _por([m]));
    } else {
      await audited('criar_modelo_csv', () => _por([m]));
    }
    return null;
  }

  Future<ModeloCsv> duplicar(ModeloCsv m) => _copiar(m.nome, m.assinatura,
      m.formato, conta: m.contaId, cartao: m.cartaoId);

  Future<ModeloCsv> duplicarPronto(ModeloPronto p) =>
      _copiar(p.nome, assinaturaDoPronto(p.id), p.formato);

  Future<ModeloCsv> _copiar(String nome, String assinatura, FormatoCsv formato,
      {String? conta, String? cartao}) async {
    final copia = ModeloCsv.novo(
      nome: nomeLivre(nome, _todos),
      assinatura: assinatura,
      formato: formato,
      contaId: conta,
      cartaoId: cartao,
    );
    await audited('criar_modelo_csv', () => _por([copia]));
    return copia;
  }

  Future<void> excluir(ModeloCsv m) => audited('excluir_modelo_csv',
      () => _por([m.copyWith(excluidoEm: () => DateTime.now().toUtc())]));

  /// O "Desfazer" da exclusão. O nome pode ter sido usado nesse meio-tempo.
  Future<void> recuperar(ModeloCsv m) => audited(
      'excluir_modelo_csv',
      desfazer: true,
      () => _por([
            m.copyWith(
                nome: nomeLivre(m.nome, _todos.where((o) => o.id != m.id)),
                excluidoEm: () => null),
          ]));

  /// Um por conta ou cartão: marcar este desmarca o anterior.
  Future<void> definirPadrao(ModeloCsv m, {required bool padrao}) => audited(
      'editar_modelo_csv',
      () => _por([
            for (final o in _todos)
              if (o.id != m.id &&
                  o.padraoDaConta &&
                  o.contaId == m.contaId &&
                  o.cartaoId == m.cartaoId)
                o.copyWith(padraoDaConta: false),
            m.copyWith(padraoDaConta: padrao),
          ]));

  /// Uma importação terminou com este modelo.
  Future<void> usou(String id, LeituraCsv leitura) async {
    final m = porId(id);
    if (m == null) return;
    final eraDoPronto = prontoDaCopia(m) != null;
    await _por([
      m.copyWith(
        usos: m.usos + 1,
        usadoEm: DateTime.now().toUtc(),
        // A cópia de um pronto acabou de conhecer o arquivo de verdade.
        assinatura: eraDoPronto ? leitura.assinatura : null,
        formato: eraDoPronto
            ? m.formato.copyWith(
                separador: () => leitura.formato.separador,
                colunas: leitura.formato.colunas)
            : null,
      ),
    ]);
  }

  /// Lança [ModeloInvalido] quando o arquivo não serve.
  Future<ModeloCsv> importar(String texto) =>
      audited('importar_modelo_csv', () async {
        final m = ModeloCsv.doArquivo(texto);
        final livre = m.copyWith(nome: nomeLivre(m.nome, _todos));
        await _por([livre]);
        return livre;
      });
}
