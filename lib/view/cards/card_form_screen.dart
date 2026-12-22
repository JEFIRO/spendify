// "Novo cartão" e "Editando cartão" — a mesma tela, no molde de "Nova Conta".
//
// Só os quatro últimos números entram aqui. O número completo, a validade e o
// CVV não têm campo, nem na tela nem no banco.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/card_validation.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/account_form_screen.dart'
    show LinhaDeChave;
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/image_picker_screen.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/color_picker_dialog.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class CardFormScreen extends StatefulWidget {
  /// Preenchido, a tela abre para corrigir esse cartão em vez de criar um.
  final CardModel? editando;

  const CardFormScreen({super.key, this.editando});

  @override
  State<CardFormScreen> createState() => _CardFormScreenState();
}

class _CardFormScreenState extends State<CardFormScreen> {
  final CardsController ctrl = CardsController.instancia;

  CardModel? get _antes => widget.editando;
  bool get _editando => _antes != null;

  late final _nome = TextEditingController(text: _antes?.name ?? '');
  late final _limite =
      TextEditingController(text: textoDeMoeda(_antes?.creditLimit ?? 0));
  late final _digitos = TextEditingController(text: _antes?.last4 ?? '');
  late final _dados = TextEditingController(text: _antes?.notes ?? '');

  late Color? _cor = AccountCategory.corDeHex(_antes?.colorHex);
  late String? _imagemId = _antes?.imageId;
  late String? _imagemPath = _antes?.imagePath;
  late int? _fechamento = _antes?.closingDay;
  late int? _vencimento = _antes?.dueDay;
  late String? _contaId = _antes?.paymentAccountId;

  late bool _padrao = _antes?.isDefault ?? false;
  late bool _noResumo = _antes?.showInSummary ?? true;
  late bool _ignorar = _antes?.ignoreInTotals ?? false;
  late bool _arquivado = _antes?.archived ?? false;

  bool _alterado = false;

  /// Os erros só aparecem depois do primeiro "Salvar": acusar um campo que a
  /// pessoa ainda nem alcançou não ajuda ninguém.
  bool _tentou = false;

  List<TextEditingController> get _campos => [_nome, _limite, _digitos, _dados];

  @override
  void initState() {
    super.initState();
    for (final c in _campos) {
      c.addListener(_digitou);
    }
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    super.dispose();
  }

  late String _textos = _retrato;
  String get _retrato => _campos.map((c) => c.text).join('\u0000');

  /// O controller avisa também quando só o cursor anda: comparar o texto evita
  /// pedir "descartar alterações?" para quem apenas tocou num campo.
  void _digitou() {
    if (_retrato == _textos) return;
    _textos = _retrato;
    _mudou(() {});
  }

  void _mudou(VoidCallback f) => setState(() {
        _alterado = true;
        f();
      });

  Map<CampoDoCartao, String> get _problemas => validarCartao(
        nome: _nome.text,
        nomeRepetido: ctrl.nomeRepetido(_nome.text, ignorandoId: _antes?.id),
        limite: valorDeMoeda(_limite.text),
        fechamento: _fechamento,
        vencimento: _vencimento,
        digitos: _digitos.text,
      );

  /// O cartão como está na tela: é ele que a prévia desenha e que é gravado.
  CardModel _montar(String userId) => CardModel(
        id: _antes?.id,
        userId: userId,
        name: _nome.text.trim(),
        creditLimit: valorDeMoeda(_limite.text),
        closingDay: _fechamento ?? 1,
        dueDay: _vencimento ?? 1,
        paymentAccountId: _contaId,
        archived: _arquivado,
        colorHex: _cor == null ? null : hexDaCor(_cor!),
        imageId: _imagemId,
        imagePath: _imagemPath,
        last4: _digitos.text.trim().isEmpty ? null : _digitos.text.trim(),
        notes: _dados.text,
        // Um cartão arquivado não aparece para ser escolhido; não faz sentido
        // ele ser o que já vem escolhido.
        isDefault: _padrao && !_arquivado,
        showInSummary: _noResumo,
        ignoreInTotals: _ignorar,
        sortOrder: _antes?.sortOrder ?? 0,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final erros = _tentou ? _problemas : const <CampoDoCartao, String>{};
    final divisor = Divider(height: 1, thickness: 1, color: cs.outlineVariant);

    return PopScope(
      canPop: !_alterado,
      onPopInvokedWithResult: (jaSaiu, _) async {
        if (jaSaiu) return;
        if (await _confirmarDescarte()) _sair();
      },
      child: Scaffold(
        appBar: _barra(cs),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            _linhaDoNome(cs, erros[CampoDoCartao.nome]),
            divisor,
            _linhaDeToque(
              cs,
              icone: PhosphorIconsLight.palette,
              rotulo: 'Cor do cartão',
              fim: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _cor ?? cs.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.outlineVariant),
                ),
              ),
              aoTocar: _escolherCor,
            ),
            divisor,
            _linhaDoLimite(cs, erros[CampoDoCartao.limite]),
            divisor,
            _linhaDeToque(
              cs,
              icone: PhosphorIconsLight.calendarX,
              rotulo: 'Dia de fechamento',
              valor: _fechamento == null ? 'Escolher' : 'Dia $_fechamento',
              erro: erros[CampoDoCartao.fechamento],
              aoTocar: () => _escolherDia(
                titulo: 'Dia de fechamento',
                explicacao: 'Compras feitas até esse dia, inclusive nele, '
                    'entram na fatura. As do dia seguinte já vão para a '
                    'próxima.',
                atual: _fechamento,
                guardar: (d) => _fechamento = d,
              ),
            ),
            divisor,
            _linhaDeToque(
              cs,
              icone: PhosphorIconsLight.calendarCheck,
              rotulo: 'Dia de vencimento',
              valor: _vencimento == null ? 'Escolher' : 'Dia $_vencimento',
              erro: erros[CampoDoCartao.vencimento],
              aoTocar: () => _escolherDia(
                titulo: 'Dia de vencimento',
                explicacao: 'Se for antes do dia de fechamento, a fatura vence '
                    'no mês seguinte ao que fecha. Em mês curto, vale o último '
                    'dia.',
                atual: _vencimento,
                guardar: (d) => _vencimento = d,
              ),
            ),
            divisor,
            _linhaDaConta(cs),
            divisor,
            _linhaDoFinal(cs, erros[CampoDoCartao.digitos]),
            divisor,
            _linhaDeTexto(
              cs,
              icone: PhosphorIconsLight.note,
              controller: _dados,
              dica: 'Dados adicionais',
              linhas: 5,
            ),
            const SizedBox(height: 8),
            divisor,
            const SizedBox(height: 4),
            LinhaDeChave(
              esquema: cs,
              icone: PhosphorIconsLight.star,
              rotulo: 'Cartão padrão',
              descricao: 'Aparece primeiro ao escolher um cartão. Só um pode '
                  'ser padrão: ligar aqui desliga o anterior.',
              valor: _padrao,
              onChanged: (v) => _mudou(() => _padrao = v),
            ),
            LinhaDeChave(
              esquema: cs,
              icone: PhosphorIconsLight.squaresFour,
              rotulo: 'Exibir na tela de Resumo',
              descricao: 'Entra no card "Cartões" da tela inicial.',
              valor: _noResumo,
              onChanged: (v) => _mudou(() => _noResumo = v),
            ),
            LinhaDeChave(
              esquema: cs,
              icone: PhosphorIconsLight.currencyDollarSimple,
              rotulo: 'Ignorar nos totais',
              descricao: 'Continua na lista, mas não soma nas faturas do mês '
                  'nem no limite.',
              valor: _ignorar,
              onChanged: (v) => _mudou(() => _ignorar = v),
            ),
            LinhaDeChave(
              esquema: cs,
              icone: PhosphorIconsLight.archive,
              rotulo: 'Arquivado',
              descricao: 'Sai da lista sem apagar nada. As faturas continuam '
                  'guardadas.',
              valor: _arquivado,
              onChanged: (v) => _mudou(() => _arquivado = v),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _barra(ColorScheme cs) => AppBar(
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Fechar',
          icon: Icon(Icons.close, color: cs.onSurface),
          onPressed: () async {
            if (!_alterado || await _confirmarDescarte()) _sair();
          },
        ),
        title: Text(
          _editando ? 'Editando cartão' : 'Novo cartão',
          overflow: TextOverflow.ellipsis,
          style: ContasTokens.tituloBarra(cs.onSurface),
        ),
        actions: [
          Center(
            child: Obx(() {
              final salvando = ctrl.salvando.value;
              return FilledButton(
                style: estiloDaPilula(cs).copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(64, 40)),
                  padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 20)),
                ),
                onPressed: salvando ? null : _salvar,
                child: Text(salvando ? 'Salvando…' : 'Salvar'),
              );
            }),
          ),
          if (_editando)
            MenuDoCard(tamanho: 22, acoes: [
              if (!_antes!.archived)
                AcaoDoCard(
                  rotulo: 'Arquivar',
                  icone: PhosphorIconsLight.archive,
                  aoEscolher: () async {
                    if (await confirmarArquivamentoDoCartao(context, _antes!)) {
                      _sairDoCartao();
                    }
                  },
                ),
              AcaoDoCard(
                rotulo: 'Excluir',
                icone: PhosphorIconsLight.trash,
                aoEscolher: () async {
                  if (await confirmarExclusaoDoCartao(context, _antes!)) {
                    _sairDoCartao();
                  }
                },
              ),
            ])
          else
            const SizedBox(width: 12),
        ],
      );

  // ── Linhas ────────────────────────────────────────────────────────────────

  Widget _erro(ColorScheme cs, String? texto) => texto == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(left: 42, bottom: 10),
          child: Semantics(
            liveRegion: true,
            child: Text(
              texto,
              style: ContasTokens.rotuloPequeno(tintaLegivel(
                  cs.error, Theme.of(context).scaffoldBackgroundColor)),
            ),
          ),
        );

  Widget _icone(ColorScheme cs, IconData i) => SizedBox(
        width: 26,
        child: Center(child: Icon(i, size: 22, color: cs.onSurfaceVariant)),
      );

  InputDecoration _semBorda(ColorScheme cs, String dica, {bool nome = false}) =>
      InputDecoration(
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        counterText: '',
        hintText: dica,
        hintStyle: nome
            ? ContasTokens.campoGrande(cs.onSurfaceVariant)
            : ContasTokens.rotuloTexto(cs.onSurfaceVariant),
      );

  Widget _linhaDoNome(ColorScheme cs, String? erro) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                _icone(cs, PhosphorIconsLight.textAa),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _nome,
                    style: ContasTokens.campoGrande(cs.onSurface),
                    cursorColor: cs.primary,
                    textCapitalization: TextCapitalization.words,
                    decoration: _semBorda(cs, 'Nome', nome: true),
                  ),
                ),
                const SizedBox(width: 8),
                // A imagem é escolhida em cima do próprio cartão: ele já mostra
                // o logo, a cor e o final como vão ficar na lista.
                Semantics(
                  button: true,
                  label: 'Escolher a imagem do cartão',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: _escolherImagem,
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CardVisual(cartao: _montar('')),
                        Icon(Icons.chevron_right,
                            size: 22, color: cs.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _erro(cs, erro),
        ],
      );

  Widget _linhaDeToque(
    ColorScheme cs, {
    required IconData icone,
    required String rotulo,
    String? valor,
    Widget? fim,
    String? erro,
    required VoidCallback aoTocar,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: aoTocar,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  _icone(cs, icone),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(rotulo,
                            style: ContasTokens.rotuloTexto(cs.onSurface)),
                        if (valor != null)
                          Text(valor,
                              style:
                                  ContasTokens.valorPequeno(cs.onSurfaceVariant)
                                      .copyWith(fontSize: 14)),
                      ],
                    ),
                  ),
                  if (fim != null) fim,
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right,
                      size: 22, color: cs.onSurfaceVariant),
                ],
              ),
            ),
          ),
          _erro(cs, erro),
        ],
      );

  Widget _linhaDoLimite(ColorScheme cs, String? erro) {
    final rotulo =
        Text('Limite total', style: ContasTokens.rotuloTexto(cs.onSurface));
    final campo = CampoDeMoeda(
      controller: _limite,
      aceitaNegativo: false,
      semanticaLabel: 'Limite total do cartão',
      corDoCursor: cs.primary,
      estilo: ContasTokens.valor(cs.onSurface),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              _icone(cs, PhosphorIconsLight.gauge),
              const SizedBox(width: 16),
              Expanded(
                child: fonteGrande(context)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [rotulo, campo],
                      )
                    : Row(
                        children: [
                          rotulo,
                          const SizedBox(width: 12),
                          Expanded(child: campo),
                        ],
                      ),
              ),
            ],
          ),
        ),
        _erro(cs, erro),
      ],
    );
  }

  Widget _linhaDaConta(ColorScheme cs) {
    final conta = ctrl.contaPorId(_contaId);
    return InkWell(
      onTap: _escolherConta,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (conta == null)
              _icone(cs, PhosphorIconsLight.bank)
            else
              SeloDaConta(conta: conta, tamanho: 26),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Conta padrão de pagamento',
                      style: ContasTokens.rotuloPequeno(cs.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(conta?.name ?? 'Nenhuma',
                      style: ContasTokens.rotuloTexto(cs.onSurface)),
                ],
              ),
            ),
            Icon(Icons.keyboard_arrow_down,
                size: 24, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _linhaDoFinal(ColorScheme cs, String? erro) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _linhaDeTexto(
            cs,
            icone: PhosphorIconsLight.hash,
            controller: _digitos,
            dica: 'Final do cartão (4 números)',
            teclado: TextInputType.number,
            formatos: [
              FilteringTextInputFormatter.digitsOnly,
              const _SoOFinal(),
            ],
            fim: IconButton(
              tooltip: 'Para que serve o final',
              icon: Icon(PhosphorIconsLight.question,
                  size: 20, color: cs.onSurfaceVariant),
              onPressed: () => explicar(
                context,
                esquema: cs,
                titulo: 'Final do cartão',
                texto: 'São os 4 últimos números. É por eles que uma compra '
                    'vinda de SMS, planilha ou áudio cai neste cartão sozinha. '
                    'O app nunca pede o número completo, a validade ou o '
                    'código de segurança.',
              ),
            ),
          ),
          _erro(cs, erro),
        ],
      );

  Widget _linhaDeTexto(
    ColorScheme cs, {
    required IconData icone,
    required TextEditingController controller,
    required String dica,
    TextInputType? teclado,
    List<TextInputFormatter>? formatos,
    int linhas = 1,
    Widget? fim,
  }) =>
      Row(
        children: [
          _icone(cs, icone),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: teclado,
              inputFormatters: formatos,
              minLines: 1,
              maxLines: linhas,
              style: ContasTokens.rotuloTexto(cs.onSurface),
              cursorColor: cs.primary,
              textCapitalization: TextCapitalization.sentences,
              decoration: _semBorda(cs, dica),
            ),
          ),
          if (fim != null) fim,
        ],
      );

  // ── Ações ─────────────────────────────────────────────────────────────────

  Future<void> _escolherImagem() async {
    final cs = Theme.of(context).colorScheme;
    final escolha =
        await Get.to<EscolhaDeImagem>(() => ImagePickerScreen(esquema: cs));
    if (escolha == null || !mounted) return;
    _mudou(() {
      _imagemId = escolha.bancoId;
      _imagemPath = escolha.caminhoDoArquivo;
    });
    // O nome vazio herda o da instituição, e nunca o que já foi escrito.
    if (_nome.text.trim().isEmpty && escolha.nome != null) {
      _nome.text = escolha.nome!;
    }
  }

  Future<void> _escolherCor() async {
    final cs = Theme.of(context).colorScheme;
    final cor = await escolherCor(
      context,
      atual: _cor ?? cs.primary,
      destaque: cs.primary,
      titulo: 'Cor do cartão',
      paleta: paletaDeCartoes,
      esquema: cs,
    );
    if (cor != null && mounted) _mudou(() => _cor = cor);
  }

  Future<void> _escolherDia({
    required String titulo,
    required String explicacao,
    required int? atual,
    required void Function(int) guardar,
  }) async {
    FocusScope.of(context).unfocus();
    final d = await escolherDiaDoMes(context,
        titulo: titulo, explicacao: explicacao, atual: atual);
    if (d != null && mounted) _mudou(() => guardar(d));
  }

  Future<void> _escolherConta() async {
    FocusScope.of(context).unfocus();
    final id = await escolherContaDoCartao(
      context,
      titulo: 'Conta de pagamento',
      contas: ctrl.contas,
      atual: _contaId,
      ofereceNenhuma: true,
    );
    if (id != null && mounted) {
      _mudou(() => _contaId = id.isEmpty ? null : id);
    }
  }

  Future<bool> _confirmarDescarte() {
    final cs = Theme.of(context).colorScheme;
    return perguntar(
      context,
      esquema: cs,
      titulo: 'Descartar alterações?',
      texto: 'O que você mudou neste cartão ainda não foi salvo.',
      rotuloConfirmar: 'Descartar',
      corConfirmar: tintaLegivel(cs.error, cs.surfaceContainerLow),
    );
  }

  /// Fecha sem passar de novo pela pergunta de descarte.
  void _sair() {
    if (!mounted) return;
    setState(() => _alterado = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  /// O cartão saiu da lista: volta até a tela que ainda faz sentido, e não
  /// para os detalhes dele.
  void _sairDoCartao() => _sair();

  Future<void> _salvar() async {
    FocusScope.of(context).unfocus();
    setState(() => _tentou = true);
    if (_problemas.isNotEmpty) return;

    final userId = _antes?.userId ?? ctrl.usuarioId;
    if (userId == null) {
      CustomToast.errorToast('Sem sessão', 'Entre de novo para salvar.');
      return;
    }

    final novo = _montar(userId);
    if (_antes != null &&
        (novo.closingDay != _antes!.closingDay ||
            novo.dueDay != _antes!.dueDay)) {
      final cs = Theme.of(context).colorScheme;
      final ok = await perguntar(
        context,
        esquema: cs,
        titulo: 'Mudar os dias da fatura?',
        texto: 'As faturas ainda abertas são refeitas com os dias novos. As já '
            'fechadas ou pagas ficam como estão.',
        rotuloConfirmar: 'Mudar',
        corConfirmar: cs.primary,
      );
      if (!ok || !mounted) return;
    }

    if (await ctrl.salvar(novo)) _sair();
  }
}

/// Quatro números, e os certos: quem cola o número inteiro quer o final dele.
/// Cortar pelo começo guardaria os do banco emissor, e a compra que chega por
/// SMS nunca acharia o cartão.
class _SoOFinal extends TextInputFormatter {
  const _SoOFinal();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final texto = newValue.text;
    if (texto.length <= 4) return newValue;
    if (texto.length - oldValue.text.length <= 1) return oldValue;
    return TextEditingValue(
      text: texto.substring(texto.length - 4),
      selection: const TextSelection.collapsed(offset: 4),
    );
  }
}
