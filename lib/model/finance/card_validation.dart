// O que o formulário de cartão exige, fora da tela para poder ser testado.

enum CampoDoCartao { nome, limite, fechamento, vencimento, digitos }

/// Os problemas do formulário, por campo. Vazio = pode gravar.
Map<CampoDoCartao, String> validarCartao({
  required String nome,
  required bool nomeRepetido,
  required double limite,
  required int? fechamento,
  required int? vencimento,
  required String digitos,
}) {
  bool diaValido(int? d) => d != null && d >= 1 && d <= 31;
  final limpo = digitos.trim();
  return {
    if (nome.trim().isEmpty)
      CampoDoCartao.nome: 'Dê um nome ao cartão.'
    else if (nomeRepetido)
      CampoDoCartao.nome: 'Já existe um cartão com esse nome.',
    if (limite <= 0) CampoDoCartao.limite: 'Informe um limite maior que zero.',
    if (!diaValido(fechamento))
      CampoDoCartao.fechamento: 'Escolha o dia em que a fatura fecha.',
    if (!diaValido(vencimento))
      CampoDoCartao.vencimento: 'Escolha o dia em que a fatura vence.',
    if (limpo.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(limpo))
      CampoDoCartao.digitos: 'São só os 4 últimos números do cartão.',
  };
}
