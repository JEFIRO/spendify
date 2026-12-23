import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/services/sms_parser_service.dart';

// Wrapper so we can carry the raw SMS timestamp into the isolate alongside the body
class _SmsPayload {
  final String body;
  final String sender; // SMS address/sender ID e.g. "VM-HDFCBK"
  final int timestampMs;

  const _SmsPayload({required this.body, required this.sender, required this.timestampMs});
}

List<SmsTransaction> _parseInIsolate(List<_SmsPayload> payloads) {
  final results = <SmsTransaction>[];
  for (final p in payloads) {
    // Mensagem de pessoa não é extrato. O filtro vem antes do parser para
    // que o corpo de uma conversa pessoal nem chegue a ser analisado.
    if (!SmsParserService.remetenteDeServico(p.sender)) continue;
    final parsed = SmsParserService.parseAll([p.body], sender: p.sender);
    for (final tx in parsed) {
      results.add(SmsTransaction(
        rawMessage: tx.rawMessage,
        amount: tx.amount,
        type: tx.type,
        merchant: tx.merchant,
        category: tx.category,
        date: DateTime.fromMillisecondsSinceEpoch(p.timestampMs),
        isSelected: tx.isSelected,
      ));
    }
  }
  return results;
}

class SmsController extends GetxController {
  final detectedTransactions = <SmsTransaction>[].obs;
  final isLoading = false.obs;
  final hasPermission = false.obs;
  final errorMessage = ''.obs;

  static const _scanDays = 30;

  // In-memory sets populated from Supabase at scan time
  final Set<String> _importedHashes = {};
  final Set<String> _importedTxKeys = {};

  @override
  void onClose() {
    detectedTransactions.clear();
    _importedHashes.clear();
    _importedTxKeys.clear();
    super.onClose();
  }

  Future<void> _loadImportedData() async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;

    _importedHashes.clear();
    _importedTxKeys.clear();

    final rows = await supabaseC
        .from('sms_imported_hashes')
        .select('sms_hash, tx_key')
        .eq('user_id', uid);

    for (final row in rows) {
      if (row['sms_hash'] != null) _importedHashes.add(row['sms_hash'] as String);
      if (row['tx_key'] != null) _importedTxKeys.add(row['tx_key'] as String);
    }
  }

  Future<void> markAsImported(List<SmsTransaction> imported) async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;

    final newRows = <Map<String, dynamic>>[];
    for (final tx in imported) {
      final hash = _hashOf(tx.rawMessage);
      final key = _txKeyOf(tx);

      // Skip rows we already know about to avoid duplicates
      if (_importedHashes.contains(hash)) continue;

      _importedHashes.add(hash);
      _importedTxKeys.add(key);
      newRows.add({
        'user_id': uid,
        'sms_hash': hash,
        'tx_key': key,
      });
    }

    if (newRows.isNotEmpty) {
      await supabaseC.from('sms_imported_hashes').insert(newRows);
    }
  }

  /// Remove successfully imported transactions from the visible list immediately,
  /// so the user cannot accidentally import them again in the same session.
  void removeImported(List<SmsTransaction> imported) {
    final importedRaws = imported.map((tx) => tx.rawMessage).toSet();
    detectedTransactions
        .removeWhere((tx) => importedRaws.contains(tx.rawMessage));
  }

  static String _hashOf(String raw) {
    final trimmed = raw.trim();
    final prefix = trimmed.substring(0, trimmed.length.clamp(0, 120));
    return base64.encode(utf8.encode(prefix));
  }

  // amount|merchant(lowercase)|yyyyMMdd — stable key across different SMS wordings
  static String _txKeyOf(SmsTransaction tx) {
    final d = tx.date;
    final dateStr =
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
    return '${tx.amount}|${tx.merchant.toLowerCase().trim()}|$dateStr';
  }

  Future<void> scanSms() async {
    if (!FeatureFlags.smsImport) return;
    if (!Platform.isAndroid) {
      errorMessage.value = 'A leitura de SMS só funciona no Android.';
      return;
    }

    isLoading.value = true;
    errorMessage.value = '';
    detectedTransactions.clear();
    final relogio = Stopwatch()..start();

    try {
      final status = await Permission.sms.request();
      unawaited(AuditLogger.permissao('sms', status.isGranted));
      if (!status.isGranted) {
        AuditLogger.registrar('importacao',
            ok: false, dados: {'fonte': 'sms', 'motivo': 'sem_permissao'});
        hasPermission.value = false;
        errorMessage.value =
            'Permissão de SMS negada. Libere o acesso nas configurações.';
        return;
      }
      hasPermission.value = true;

      // Load imported hashes fresh from Supabase each scan
      await _loadImportedData();

      final cutoff =
          DateTime.now().subtract(const Duration(days: _scanDays));

      final query = SmsQuery();
      // Use a high count — some devices return oldest-first so a low limit
      // would miss recent messages.
      final messages = await query.querySms(
        kinds: [SmsQueryKind.inbox],
        count: 2000,
      );

      // Remetentes de bancos e meios de pagamento brasileiros
      final financialSenders = RegExp(
        r'(nubank|itau|itaú|bradesco|santander|caixa|cef|'
        r'banco do brasil|bancobrasil|\bbb\b|banco inter|\binter\b|c6 ?bank|\bc6\b|'
        r'original|\bnext\b|neon|picpay|mercado ?pago|pagbank|pagseguro|'
        r'sicredi|sicoob|banrisul|\bbtg\b|safra|will ?bank|votorantim|'
        r'banestes|bnb|brb|daycoval|pan|agibank|\bstone\b|cielo|getnet|'
        r'rede|sumup|infinitepay|\bpix\b|visa|mastercard|elo)',
        caseSensitive: false,
      );

      // Stage 1: raw message filter — skip messages whose exact text was already imported
      final payloads = <_SmsPayload>[];
      var antigas = 0, repetidas = 0, naoFinanceiras = 0;
      for (final m in messages) {
        final body = m.body ?? '';
        if (body.isEmpty) continue;

        final msgDate = m.date;
        if (msgDate != null && msgDate.isBefore(cutoff)) {
          antigas++;
          continue;
        }
        if (_importedHashes.contains(_hashOf(body))) {
          repetidas++;
          continue;
        }

        final address = m.address ?? '';
        final lower = body.toLowerCase();
        final isFinancial = financialSenders.hasMatch(address) ||
            financialSenders.hasMatch(body) ||
            lower.contains('r\$') ||
            lower.contains('compra') ||
            lower.contains('debitado') ||
            lower.contains('debitada') ||
            lower.contains('creditado') ||
            lower.contains('creditada') ||
            lower.contains('débito') ||
            lower.contains('debito') ||
            lower.contains('crédito') ||
            lower.contains('credito') ||
            lower.contains('pix') ||
            lower.contains('transferência') ||
            lower.contains('transferencia') ||
            lower.contains('pagamento') ||
            lower.contains('saque') ||
            lower.contains('boleto') ||
            lower.contains('fatura') ||
            lower.contains('salário') ||
            lower.contains('salario') ||
            lower.contains('estorno');

        if (isFinancial) {
          payloads.add(_SmsPayload(
            body: body,
            sender: address,
            timestampMs: msgDate?.millisecondsSinceEpoch ??
                DateTime.now().millisecondsSinceEpoch,
          ));
        } else {
          naoFinanceiras++;
        }
      }

      // Parse off the main thread, now carrying real timestamps
      final parsed = await compute(_parseInIsolate, payloads);

      // Stage 2: semantic filter — skip transactions matching amount+merchant+date
      // of already-imported ones.
      final filtered = parsed
          .where((tx) => !_importedTxKeys.contains(_txKeyOf(tx)))
          .toList();

      // Sort newest → oldest using the full SMS timestamp (hour/minute precision)
      filtered.sort((a, b) => b.date.compareTo(a.date));

      detectedTransactions.assignAll(filtered);

      // Quantas, nunca quais: nem remetente nem texto.
      AuditLogger.registrar('importacao',
          ok: true,
          ms: relogio.elapsedMilliseconds,
          dados: {
            'fonte': 'sms',
            'recebidas': messages.length,
            'processadas': filtered.length,
            'ignoradas_antigas': antigas,
            'ignoradas_repetidas': repetidas + parsed.length - filtered.length,
            'ignoradas_nao_financeiras': naoFinanceiras,
            'sem_lancamento': payloads.length - parsed.length,
          });

      if (filtered.isEmpty) {
        errorMessage.value =
            'Nenhum lançamento novo nos últimos $_scanDays dias.';
      }
    } catch (e, pilha) {
      AuditLogger.registrar('importacao',
          ok: false,
          ms: relogio.elapsedMilliseconds,
          dados: {'fonte': 'sms', 'motivo': 'outro'});
      AuditLogger.erro(e, pilha);
      errorMessage.value = 'Não foi possível ler os SMS: ${e.toString()}';
    } finally {
      isLoading.value = false;
    }
  }

  void toggleSelection(int index) {
    if (index < 0 || index >= detectedTransactions.length) return;
    detectedTransactions[index].isSelected =
        !detectedTransactions[index].isSelected;
    detectedTransactions.refresh();
  }

  void selectAll() {
    for (final tx in detectedTransactions) {
      tx.isSelected = true;
    }
    detectedTransactions.refresh();
  }

  void deselectAll() {
    for (final tx in detectedTransactions) {
      tx.isSelected = false;
    }
    detectedTransactions.refresh();
  }

  int get selectedCount =>
      detectedTransactions.where((t) => t.isSelected).length;
}
