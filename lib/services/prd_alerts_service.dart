import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/data/repositories/advice_repository.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/privacy_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import '../model/advice_models.dart';
import '../model/finance_models.dart';
import '../model/month_closure_model.dart';
import 'notification_service.dart';

/// Um aviso a disparar: o que, quando e com que identidade.
class AvisoAgendado {
  /// Identidade do EVENTO, não do agendamento.
  ///
  /// "fatura do cartão X fecha em dezembro/2026" tem sempre a mesma chave, e
  /// portanto sempre o mesmo id. Reagendar substitui; abrir o app cinco vezes
  /// não gera cinco avisos. Era o requisito "sem duplicatas" do briefing, e
  /// ele se resolve aqui, não no plugin.
  final String chave;
  final String titulo;
  final String corpo;
  final DateTime quando;

  const AvisoAgendado({
    required this.chave,
    required this.titulo,
    required this.corpo,
    required this.quando,
  });

  /// O plugin só aceita int. `hashCode` de String em Dart é estável dentro de
  /// uma execução, mas não entre versões da linguagem — para um id que
  /// precisa sobreviver a uma atualização do app, calculamos à mão.
  int get id {
    var h = 0;
    for (final c in chave.codeUnits) {
      h = (h * 31 + c) & 0x3FFFFFFF;
    }
    return h;
  }

  @override
  String toString() => '$chave @ ${quando.toIso8601String()}';
}

/// Decide o que avisar. Função pura: entra estado, sai lista.
///
/// Separado do disparo de propósito — assim dá para testar as condições do
/// PRD sem plugin, sem aparelho e sem relógio real.
class PrdAlertsService {
  const PrdAlertsService._();

  /// Quantos dias antes avisar de um vencimento.
  ///
  /// Três: menos que isso não dá tempo de juntar o dinheiro, mais que isso a
  /// pessoa esquece de novo antes do dia.
  static const diasDeAntecedencia = 3;

  static List<AvisoAgendado> calcular({
    required DateTime agora,
    required Map<String, bool> prefs,
    List<CardModel> cartoes = const [],
    List<CardInvoiceModel> faturas = const [],
    List<RecurrenceModel> recorrencias = const [],
    DateTime? reuniao,
    bool mesEncerrado = false,
  }) {
    final avisos = <AvisoAgendado>[];
    bool quer(String k) => prefs[k] ?? true;

    // ── vencimento de contas e faturas ────────────────────────────────────
    if (quer('vencimento_contas')) {
      for (final f in faturas) {
        if (f.status == InvoiceStatus.paid) continue;
        final nome = cartoes
            .where((c) => c.id == f.cardId)
            .map((c) => c.name)
            .firstOrNull;
        avisos.add(AvisoAgendado(
          chave: 'fatura-vence-${f.cardId}-${_ym(f.referenceMonth)}',
          titulo: 'Fatura vencendo',
          corpo: nome == null
              ? 'Uma fatura vence em $diasDeAntecedencia dias.'
              : 'A fatura do $nome vence em $diasDeAntecedencia dias.',
          quando: _as9h(f.dueDate.subtract(const Duration(days: diasDeAntecedencia))),
        ));
      }

      for (final r in recorrencias) {
        if (!r.active || r.type != 'expense') continue;
        final venc = _diaDoMes(agora, r.dayOfMonth);
        avisos.add(AvisoAgendado(
          chave: 'fixa-vence-${r.id}-${_ym(venc)}',
          titulo: 'Conta a pagar',
          corpo: '${r.description} vence dia ${r.dayOfMonth}.',
          quando: _as9h(venc.subtract(const Duration(days: diasDeAntecedencia))),
        ));
      }
    }

    // ── fechamento de fatura ──────────────────────────────────────────────
    //
    // Avisa NO dia do fechamento, não antes: o valor de agir é comprar depois
    // dele, para a compra cair na fatura seguinte. Um aviso antecipado aqui
    // diria à pessoa para correr e comprar agora, que é o contrário.
    if (quer('fechamento_fatura')) {
      for (final c in cartoes) {
        if (c.archived) continue;
        final fecha = _diaDoMes(agora, c.closingDay);
        avisos.add(AvisoAgendado(
          chave: 'fatura-fecha-${c.id}-${_ym(fecha)}',
          titulo: 'Fatura do ${c.name} fechou',
          corpo: 'Compras a partir de hoje entram na próxima fatura.',
          quando: _as9h(fecha),
        ));
      }
    }

    // ── encerramento do mês ───────────────────────────────────────────────
    if (quer('encerramento_mes') && !mesEncerrado) {
      final ultimo = DateTime(agora.year, agora.month + 1, 0);
      avisos.add(AvisoAgendado(
        chave: 'encerrar-${_ym(agora)}',
        titulo: 'Hora de encerrar o mês',
        corpo: 'Confira os lançamentos e encerre em Fechamento do mês.',
        quando: DateTime(ultimo.year, ultimo.month, ultimo.day, 19),
      ));
    }

    // ── reunião ───────────────────────────────────────────────────────────
    if (quer('reuniao') && reuniao != null) {
      avisos.add(AvisoAgendado(
        chave: 'reuniao-${reuniao.toIso8601String()}',
        titulo: 'Reunião amanhã',
        corpo: 'Sua conversa com o profissional é amanhã.',
        quando: _as9h(reuniao.subtract(const Duration(days: 1))),
      ));
    }

    // ── lembrete de registro ──────────────────────────────────────────────
    //
    // Fica fora daqui: é um lembrete diário recorrente, que o
    // NotificationService já sabe agendar sozinho (rescheduleLogReminder).
    // Duplicá-lo como aviso datado criaria dois lembretes concorrentes.

    // Passado não se agenda. Filtrar aqui, e não no disparo, mantém a função
    // honesta: a lista que ela devolve é a lista que vai acontecer.
    return avisos.where((a) => a.quando.isAfter(agora)).toList()
      ..sort((a, b) => a.quando.compareTo(b.quando));
  }

  /// O que o profissional respondeu e o cliente ainda precisa saber.
  ///
  /// Não dá para agendar: ninguém sabe a hora em que ele vai responder. O app
  /// descobre quando abre, e mostra na hora. Avisar com o app fechado exigiria
  /// um servidor de push, que não existe.
  static List<AvisoAgendado> novidades({
    required DateTime agora,
    required Map<String, bool> prefs,
    required List<MonthClosure> fechamentos,
  }) {
    bool quer(String k) => prefs[k] ?? true;
    return [
      for (final f in fechamentos)
        if (f.status == ClosureStatus.changesRequested &&
            quer('pedido_complemento'))
          AvisoAgendado(
            // A data faz parte: um segundo pedido no mesmo mês é outro aviso.
            chave: 'complemento-${f.id}-${f.reviewedAt?.toIso8601String()}',
            titulo: 'Seu profissional pediu uma complementação',
            corpo: 'Veja o que falta em ${Fmt.monthYear(f.month)}, no '
                'Fechamento do mês.',
            quando: agora,
          )
        else if (f.status == ClosureStatus.approved &&
            quer('relatorio_liberado') &&
            f.approvedAt != null &&
            // Quem troca de celular não precisa ouvir de novo sobre meses velhos.
            agora.difference(f.approvedAt!) < const Duration(days: 30))
          AvisoAgendado(
            chave: 'relatorio-${f.id}-${f.approvedAt!.toIso8601String()}',
            titulo: 'Relatório liberado',
            corpo: 'O relatório de ${Fmt.monthYear(f.month)} já pode ser lido.',
            quando: agora,
          ),
    ];
  }

  /// A próxima conversa marcada que ainda não aconteceu.
  static DateTime? proximaReuniao(List<Meeting> reunioes, DateTime agora) {
    final futuras = [
      for (final m in reunioes)
        if (m.status == 'scheduled' && m.scheduledAt.isAfter(agora))
          m.scheduledAt,
    ]..sort();
    return futuras.isEmpty ? null : futuras.first;
  }

  static Future<void> _fila = Future.value();

  /// Deixa os avisos do aparelho como o banco e as preferências mandam.
  ///
  /// Uma de cada vez: a que a pessoa acabou de pedir ao desligar um aviso não
  /// pode terminar antes de outra que leu as preferências velhas.
  ///
  /// Sempre do banco: quem chama é a home enquanto carrega, e o que ela tem
  /// guardado ainda não sabe da resposta que o profissional acabou de dar.
  ///
  /// Nunca lança: um aviso que não pôde ser agendado não pode impedir a home de
  /// abrir.
  static Future<void> sincronizar() => _fila = _fila
          .then((_) => LeituraDeTela.direto(_sincronizar))
          .catchError((Object e) {
        debugPrint('PrdAlertsService.sincronizar: $e');
      });

  static Future<void> _sincronizar() async {
    if (supabaseC.auth.currentUser == null) return;
    final repo = FinanceRepository();
    final (gravadas, cartoes, faturas, recorrencias, reunioes, fechamentos) =
        await (
      const PrivacyRepository().preferencias(),
      repo.cards(),
      repo.upcomingInvoices(),
      repo.recurrences(),
      AdviceRepository().minhasReunioes(),
      MonthClosureRepository().historico(),
    ).wait;

    final agora = DateTime.now();
    final prefs = {
      for (final MapEntry(:key, :value) in gravadas.entries)
        if (value is bool) key: value,
    };

    await aplicar(calcular(
      agora: agora,
      prefs: prefs,
      cartoes: cartoes,
      faturas: faturas,
      recorrencias: recorrencias,
      reuniao: proximaReuniao(reunioes, agora),
      mesEncerrado: fechamentos.any((f) =>
          f.month.year == agora.year &&
          f.month.month == agora.month &&
          !f.editavel),
    ));
    await NotificationService.ligarLembrete(prefs['lembrete_registro'] ?? true);
    await _contar(novidades(
        agora: agora, prefs: prefs, fechamentos: fechamentos));
  }

  static const _jaContados = 'avisos_ja_dados';

  /// Mostra cada novidade uma vez só, mesmo que o app abra dez vezes.
  static Future<void> _contar(List<AvisoAgendado> novas) async {
    final aparelho = await SharedPreferences.getInstance();
    final dados = aparelho.getStringList(_jaContados) ?? const <String>[];
    final agora = [
      for (final a in novas)
        if (!dados.contains(a.chave) &&
            await NotificationService.mostrarAgora(
                id: a.id, titulo: a.titulo, corpo: a.corpo))
          a.chave,
    ];
    if (agora.isEmpty) return;
    final todos = [...dados, ...agora];
    await aparelho.setStringList(
        _jaContados, todos.sublist(todos.length > 50 ? todos.length - 50 : 0));
  }

  /// Agenda tudo o que `calcular` decidiu e cancela o que ficou de fora.
  static Future<int> aplicar(List<AvisoAgendado> avisos) async {
    await NotificationService.sincronizarAvisos([
      for (final a in avisos)
        (id: a.id, titulo: a.titulo, corpo: a.corpo, quando: a.quando),
    ]);
    if (avisos.isNotEmpty) {
      AuditLogger.registrar('alerta',
          ok: true,
          dados: {'alerta': 'vencimento', 'agendados': avisos.length});
    }
    return avisos.length;
  }

  // O dia D do mês de referência, respeitando meses curtos: dia 31 em
  // fevereiro vira 28 (ou 29), não 3 de março.
  static DateTime _diaDoMes(DateTime ref, int dia) {
    final ultimo = DateTime(ref.year, ref.month + 1, 0).day;
    return DateTime(ref.year, ref.month, dia > ultimo ? ultimo : dia);
  }

  // Nove da manhã: cedo o bastante para dar tempo de resolver no mesmo dia,
  // tarde o bastante para não acordar ninguém.
  static DateTime _as9h(DateTime d) => DateTime(d.year, d.month, d.day, 9);

  static String _ym(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
