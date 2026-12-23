// Os atalhos da conta: nova receita, nova despesa, transferir, ajustar saldo.
//
// A mesma lista alimenta a faixa rolável do rodapé dos detalhes e a folha que
// o FAB abre — uma definição só, para o "+" nunca oferecer algo que a faixa
// não oferece.
//
// Em todos eles a conta já vai escolhida: o lançamento nasce na conta que o
// usuário estava olhando.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class AtalhoDaConta {
  final IconData icone;
  final Color cor;
  final String rotulo;
  final VoidCallback onTap;

  const AtalhoDaConta({
    required this.icone,
    required this.cor,
    required this.rotulo,
    required this.onTap,
  });
}

List<AtalhoDaConta> atalhosDaConta(BuildContext context, Account conta) => [
      AtalhoDaConta(
        icone: Icons.arrow_downward,
        cor: ContasTokens.positivo,
        rotulo: 'Nova receita',
        onTap: () => abrirLancamento(TransactionType.income, conta),
      ),
      AtalhoDaConta(
        icone: Icons.arrow_upward,
        cor: ContasTokens.negativo,
        rotulo: 'Nova despesa',
        onTap: () => abrirLancamento(TransactionType.expense, conta),
      ),
      AtalhoDaConta(
        icone: Icons.swap_horiz,
        cor: ContasTokens.azul,
        rotulo: 'Transferir',
        onTap: () => abrirTransferencia(context, conta),
      ),
      AtalhoDaConta(
        icone: Icons.tune,
        cor: ContasTokens.rotulo,
        rotulo: 'Ajustar saldo',
        onTap: () => abrirAjusteDeSaldo(context, conta),
      ),
    ];

/// Abre o formulário de lançamento já com esta conta escolhida.
///
/// O `EntryFormController` nasce dentro da própria tela, então a conta é
/// escrita no primeiro quadro depois da navegação — antes disso ele ainda não
/// existe no Get.
void abrirLancamento(TransactionType tipo, Account conta) {
  Get.to(() => NewEntryScreen(tipo: tipo));
  SchedulerBinding.instance.addPostFrameCallback((_) {
    if (!Get.isRegistered<EntryFormController>(tag: tipo.name)) return;
    Get.find<EntryFormController>(tag: tipo.name).contaId.value = conta.id;
  });
}

/// A folha do "+": os mesmos atalhos, em lista.
Future<void> abrirAcoesDaConta(BuildContext context, Account conta) {
  final atalhos = atalhosDaConta(context, conta);

  return abrirFolhaDoModulo<void>(
    context,
    rolavel: false,
    conteudo: (ctx) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AlcaDaFolha(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                AvatarDaConta(conta: conta, tamanho: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Nesta conta',
                          style:
                              ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                      Text(conta.nome,
                          style: ContasTokens.nomeDaConta(ContasTokens.texto)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final a in atalhos)
            ListTile(
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: a.cor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(a.icone, size: 19, color: a.cor),
              ),
              title: Text(a.rotulo,
                  style: ContasTokens.rotuloTexto(ContasTokens.texto)),
              onTap: () {
                Navigator.of(ctx).pop();
                a.onTap();
              },
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

// ── Transferência ────────────────────────────────────────────────────────────

/// Transferência a partir desta conta. Não é receita nem despesa: só move o
/// dinheiro de lugar, e o total das contas continua o mesmo — a regra nº 2 do
/// PRODUCT.md.
Future<void> abrirTransferencia(BuildContext context, Account origem) async {
  final ctrl = AccountsMonthController.instancia;
  final destinos = ctrl.contas.where((c) => c.id != origem.id).toList();

  if (destinos.isEmpty) {
    CustomToast.errorToast(
      'Faltam contas',
      'Cadastre outra conta para poder transferir.',
    );
    return;
  }

  final valor = TextEditingController(text: textoDeMoeda(0));
  final destino = destinos.first.id!.obs;
  final data = Rx<DateTime>(DateTime.now());

  await abrirFolhaDoModulo<void>(
    context,
    rolavel: false,
    conteudo: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AlcaDaFolha(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Transferir',
                      style: ContasTokens.nomeGrande(ContasTokens.texto)),
                  const SizedBox(height: 6),
                  Text(
                    'Transferência não é receita nem despesa: ela só move o '
                    'dinheiro de lugar, e o total continua o mesmo.',
                    style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
                  ),
                  const SizedBox(height: 18),
                  _LinhaDaFolha(
                    rotulo: 'De',
                    filho: Text(origem.nome,
                        style: ContasTokens.valor(ContasTokens.texto)),
                  ),
                  const Divider(height: 1, color: ContasTokens.linhaFina),
                  _LinhaDaFolha(
                    rotulo: 'Para',
                    filho: Obx(() => DropdownButton<String>(
                          value: destino.value,
                          isDense: true,
                          underline: const SizedBox.shrink(),
                          dropdownColor: ContasTokens.popup,
                          borderRadius:
                              BorderRadius.circular(ContasTokens.raioPopup),
                          style: ContasTokens.valor(ContasTokens.texto),
                          items: [
                            for (final c in destinos)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(c.nome),
                              ),
                          ],
                          onChanged: (v) => destino.value = v ?? destino.value,
                        )),
                  ),
                  const Divider(height: 1, color: ContasTokens.linhaFina),
                  _LinhaDaFolha(
                    rotulo: 'Valor',
                    filho: CampoDeMoeda(
                      controller: valor,
                      aceitaNegativo: false,
                      semanticaLabel: 'Valor da transferência',
                    ),
                  ),
                  const Divider(height: 1, color: ContasTokens.linhaFina),
                  Obx(() => _LinhaDaFolha(
                        rotulo: 'Data',
                        filho: TextButton(
                          onPressed: () async {
                            final escolhida = await showDatePicker(
                              context: ctx,
                              initialDate: data.value,
                              firstDate: DateTime(DateTime.now().year - 3),
                              lastDate: DateTime(DateTime.now().year + 3),
                            );
                            if (escolhida != null) data.value = escolhida;
                          },
                          child: Text(Fmt.date(data.value),
                              style: ContasTokens.valor(ContasTokens.texto)),
                        ),
                      )),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ContasTokens.azul,
                        foregroundColor: const Color(0xFF101010),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      onPressed: () {
                        final quanto = valorDeMoeda(valor.text);
                        if (quanto <= 0) {
                          CustomToast.errorToast(
                            'Falta o valor',
                            'Digite quanto quer transferir.',
                          );
                          return;
                        }
                        ctrl.transferir(
                          ctx,
                          deId: origem.id!,
                          paraId: destino.value,
                          valor: quanto,
                          data: data.value,
                        );
                        Navigator.of(ctx).pop();
                      },
                      child: Text('Transferir',
                          style:
                              ContasTokens.botao(const Color(0xFF101010))),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  valor.dispose();
}

class _LinhaDaFolha extends StatelessWidget {
  final String rotulo;
  final Widget filho;

  const _LinhaDaFolha({required this.rotulo, required this.filho});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(rotulo,
                style: ContasTokens.rotuloTexto(ContasTokens.rotulo)),
          ),
          const SizedBox(width: 12),
          Flexible(child: Align(alignment: Alignment.centerRight, child: filho)),
        ],
      ),
    );
  }
}
