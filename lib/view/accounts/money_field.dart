// Campo de dinheiro em pt-BR.
//
// A máscara trabalha em centavos: cada tecla empurra o número uma casa, como
// no teclado de caixa. Digitar "1699" mostra "R$ 16,99" e depois "R$ 1.699,00"
// — nunca um ponto decimal perdido no meio da digitação.
//
// Aceita negativo porque saldo inicial e cheque especial podem ser negativos
// (conta que entrou no app no vermelho).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';

final NumberFormat _semSimbolo = NumberFormat('#,##0.00', 'pt_BR');

/// "R$ 1.699,00" — o texto que o campo mostra.
String textoDeMoeda(double valor) {
  final sinal = valor < 0 ? '-' : '';
  return '$sinal R\$ ${_semSimbolo.format(valor.abs())}'.trim();
}

/// Lê o valor do texto mascarado de volta para double.
double valorDeMoeda(String texto) {
  final negativo = texto.trim().startsWith('-');
  final digitos = texto.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitos.isEmpty) return 0;
  final valor = (int.tryParse(digitos) ?? 0) / 100;
  return negativo ? -valor : valor;
}

class MascaraDeMoedaBr extends TextInputFormatter {
  final bool aceitaNegativo;
  const MascaraDeMoedaBr({this.aceitaNegativo = true});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    // O "-" sobrevive à digitação porque o próprio texto formatado o carrega;
    // quem tira o sinal é o botão de trocar o sinal, não a tecla.
    final negativo = aceitaNegativo && novo.text.contains('-');

    final digitos = novo.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.isEmpty) {
      final texto = negativo ? '- R\$ 0,00' : 'R\$ 0,00';
      return TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: texto.length),
      );
    }

    // Limite de centavos: 14 dígitos é o que `numeric(14,2)` aceita.
    final cortado = digitos.length > 14 ? digitos.substring(0, 14) : digitos;
    final valor = (int.tryParse(cortado) ?? 0) / 100;
    final texto = textoDeMoeda(negativo ? -valor : valor);

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

/// Campo de moeda do módulo: fundo transparente, valor à direita, teclado
/// numérico, e um botão para virar o sinal quando negativo é permitido.
class CampoDeMoeda extends StatelessWidget {
  final TextEditingController controller;
  final bool aceitaNegativo;
  final TextAlign alinhamento;
  final TextStyle? estilo;
  final ValueChanged<double>? onChanged;
  final String? semanticaLabel;
  final Color corDoCursor;

  const CampoDeMoeda({
    super.key,
    required this.controller,
    this.aceitaNegativo = true,
    this.alinhamento = TextAlign.end,
    this.estilo,
    this.onChanged,
    this.semanticaLabel,
    this.corDoCursor = ContasTokens.azul,
  });

  @override
  Widget build(BuildContext context) {
    final campo = TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: false),
      textAlign: alinhamento,
      style: estilo ?? ContasTokens.valor(ContasTokens.texto),
      cursorColor: corDoCursor,
      inputFormatters: [MascaraDeMoedaBr(aceitaNegativo: aceitaNegativo)],
      onChanged: (t) => onChanged?.call(valorDeMoeda(t)),
      // Como no teclado de caixa, o número entra sempre pelo fim. Tocar no
      // meio de "R$ 0,00" deixava o cursor antes dos zeros, e digitar
      // "100000" virava um milhão em vez de mil.
      onTap: () {
        if (!controller.selection.isCollapsed) return;
        controller.selection =
            TextSelection.collapsed(offset: controller.text.length);
      },
      decoration: const InputDecoration(
        isDense: true,
        // O tema do app desenha caixa e fundo em todo campo: sem anular os
        // três, o valor aparecia dentro de uma pílula no meio da linha.
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
    );

    final rotulado = semanticaLabel == null
        ? campo
        : Semantics(label: semanticaLabel, textField: true, child: campo);

    if (!aceitaNegativo) return rotulado;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: rotulado),
        IconButton(
          tooltip: 'Trocar o sinal',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: const Icon(Icons.swap_vert, size: 18, color: ContasTokens.rotulo),
          onPressed: () {
            final atual = valorDeMoeda(controller.text);
            final trocado = -atual;
            controller.value = TextEditingValue(
              text: textoDeMoeda(trocado),
              selection: TextSelection.collapsed(
                offset: textoDeMoeda(trocado).length,
              ),
            );
            onChanged?.call(trocado);
          },
        ),
      ],
    );
  }
}
