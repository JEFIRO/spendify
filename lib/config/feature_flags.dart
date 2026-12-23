/// Chaves para adiar uma funcionalidade se o prazo apertar — não para cortar.
/// Todas nasceram ligadas, conforme a decisão registrada em docs/PLANO_MVP.md.
///
/// A ordem abaixo é a ordem de desligamento sugerida se a Semana 6 atrasar:
/// rateio em grupo é o primeiro candidato a adiar.
class FeatureFlags {
  FeatureFlags._();

  // Extras herdados do Spendify
  static const bool groupSplits = true;
  static const bool savingsGoals = true;

  /// Fora do piloto: o Google pode barrar a instalação, por fora da loja, de
  /// app que pede para ler SMS. Para religar, além desta chave: a permissão
  /// READ_SMS no AndroidManifest.xml, um botão que abra a `SmsImportScreen` (o
  /// antigo saiu na reforma do Início) e a menção a SMS na política de
  /// privacidade.
  static const bool smsImport = false;
  static const bool voiceEntry = true;
  static const bool autoInsights = true;
  static const bool homeWidget = true;

  // Funcionalidades do PRD, ligadas conforme forem implementadas
  static const bool csvImport = true;
  static const bool creditCards = true;
  static const bool debts = true;
  static const bool recurrences = true;
  static const bool monthlyClosing = true;
  static const bool professionalPanel = true;
  static const bool pdfExport = true;

}
