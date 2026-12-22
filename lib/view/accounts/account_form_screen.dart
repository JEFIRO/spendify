// "Nova Conta" e "Editando Conta" — a mesma tela.
//
// Uma tela só para os dois casos é de propósito: o que o cliente vê ao criar
// é exatamente o que ele vê ao corrigir, e não há um segundo formulário para
// manter em dia. É a mesma decisão que o formulário de lançamento tomou.
//
// Mudar o Saldo Inicial no modo editar recalcula TODOS os meses — é a base que
// `computeAccountMonth` acumula. A tela avisa antes de salvar.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/image_picker_screen.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class ContaFormScreen extends StatefulWidget {
  /// Preenchido, a tela abre para corrigir essa conta em vez de criar uma.
  final Account? editando;

  const ContaFormScreen({super.key, this.editando});

  @override
  State<ContaFormScreen> createState() => _ContaFormScreenState();
}

class _ContaFormScreenState extends State<ContaFormScreen> {
  final AccountsMonthController ctrl = AccountsMonthController.instancia;

  late final TextEditingController _nome =
      TextEditingController(text: widget.editando?.nome ?? '');
  late final TextEditingController _saldo = TextEditingController(
      text: textoDeMoeda(widget.editando?.saldoInicial ?? 0));
  late final TextEditingController _cheque = TextEditingController(
      text: textoDeMoeda(widget.editando?.chequeEspecial ?? 0));
  late final TextEditingController _numero =
      TextEditingController(text: widget.editando?.numero ?? '');
  late final TextEditingController _dados =
      TextEditingController(text: widget.editando?.dadosAdicionais ?? '');

  late AccountCategory _categoria =
      widget.editando?.categoria ?? AccountCategory.contaCorrente;
  late String? _imagemId = widget.editando?.imagemId;
  late String? _imagemPath = widget.editando?.imagemPath;
  late String? _agrupadaEmId = widget.editando?.agrupadaEmId;

  late bool _padrao = widget.editando?.padrao ?? false;
  late bool _padraoImportacao = widget.editando?.padraoDeImportacao ?? false;
  // Nasce ligado: uma conta nova invisível no resumo é uma conta que o
  // usuário perde de vista sem perceber.
  late bool _exibirNoResumo = widget.editando?.exibirNoResumo ?? true;
  late bool _investimentos = widget.editando?.paraInvestimentos ?? false;
  late bool _ignorarNosTotais = widget.editando?.ignorarNosTotais ?? false;
  late bool _arquivada = widget.editando?.arquivada ?? false;

  bool _alterado = false;

  bool get _editando => widget.editando != null;
  bool get _podeSalvar => _nome.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    for (final c in [_nome, _saldo, _cheque, _numero, _dados]) {
      c.addListener(_marcarAlterado);
    }
  }

  @override
  void dispose() {
    for (final c in [_nome, _saldo, _cheque, _numero, _dados]) {
      c.removeListener(_marcarAlterado);
      c.dispose();
    }
    super.dispose();
  }

  void _marcarAlterado() {
    if (!_alterado) _alterado = true;
    // O botão Salvar acende e apaga com o nome.
    setState(() {});
  }

  void _mudou(VoidCallback f) => setState(() {
        _alterado = true;
        f();
      });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_alterado,
      onPopInvokedWithResult: (jaSaiu, _) async {
        if (jaSaiu) return;
        if (await _confirmarDescarte()) Get.back<void>();
      },
      child: Scaffold(
        backgroundColor: ContasTokens.fundo,
        appBar: _barra(),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            _linhaDoNome(),
            _divisor(),
            _linhaDeMoeda(
              icone: _discoDeIcone(PhosphorIconsLight.currencyDollar),
              rotulo: 'Saldo Inicial',
              controller: _saldo,
              semantica: 'Saldo inicial da conta',
            ),
            _divisor(),
            _linhaDeMoeda(
              icone: const Icon(PhosphorIconsLight.money,
                  size: 22, color: ContasTokens.rotulo),
              rotulo: 'Cheque especial',
              controller: _cheque,
              aceitaNegativo: false,
              semantica: 'Limite do cheque especial',
              ajuda: 'O limite do cheque especial. Enquanto o saldo ficar '
                  'negativo dentro desse limite, o app não trata como alerta.',
            ),
            _divisor(),
            _linhaDaCategoria(),
            _divisor(),
            _linhaDeAgrupamento(),
            _divisor(),
            _linhaDoNumero(),
            _divisor(),
            _linhaDeDados(),
            const SizedBox(height: 8),
            _divisor(),
            ..._switches(),
          ],
        ),
      ),
    );
  }

  // ── Barra ─────────────────────────────────────────────────────────────────

  PreferredSizeWidget _barra() {
    return AppBar(
      backgroundColor: ContasTokens.fundo,
      surfaceTintColor: ContasTokens.fundo,
      elevation: 0,
      leading: IconButton(
        tooltip: 'Fechar',
        icon: const Icon(Icons.close, color: ContasTokens.texto),
        onPressed: () async {
          if (!_alterado || await _confirmarDescarte()) Get.back<void>();
        },
      ),
      titleSpacing: 0,
      title: Text(
        _editando ? 'Editando Conta' : 'Nova Conta',
        style: ContasTokens.tituloBarra(ContasTokens.texto),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Obx(() {
            final salvando = ctrl.salvando.value;
            final ativo = _podeSalvar && !salvando;
            return FilledButton(
              onPressed: ativo ? _salvar : null,
              style: FilledButton.styleFrom(
                backgroundColor: ContasTokens.azul,
                foregroundColor: const Color(0xFF101010),
                disabledBackgroundColor: const Color(0xFF2A2A2A),
                disabledForegroundColor: ContasTokens.apagado,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: salvando
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Color(0xFF101010)),
                    )
                  : Text(
                      'Salvar',
                      style: ContasTokens.botao(
                        ativo ? const Color(0xFF101010) : ContasTokens.apagado,
                      ),
                    ),
            );
          }),
        ),
        if (_editando)
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            icon: const Icon(Icons.more_vert,
                color: ContasTokens.texto, size: 22),
            color: ContasTokens.popup,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
            ),
            onSelected: (v) async {
              final conta = widget.editando!;
              if (v == 'arquivar') {
                await confirmarArquivamento(context, conta);
              } else {
                await confirmarExclusao(context, conta);
              }
              if (mounted && ctrl.porId(conta.id) == null) Get.back<void>();
            },
            itemBuilder: (_) => [
              _itemDoMenu('arquivar', Icons.archive_outlined, 'Arquivar'),
              _itemDoMenu('excluir', Icons.delete_outline, 'Excluir'),
            ],
          )
        else
          const SizedBox(width: 8),
      ],
    );
  }

  PopupMenuItem<String> _itemDoMenu(
          String valor, IconData icone, String texto) =>
      PopupMenuItem<String>(
        value: valor,
        child: Row(
          children: [
            Icon(icone, size: 19, color: ContasTokens.rotulo),
            const SizedBox(width: 12),
            Text(texto, style: ContasTokens.rotuloTexto(ContasTokens.texto)),
          ],
        ),
      );

  // ── Linhas ────────────────────────────────────────────────────────────────

  Widget _divisor() =>
      const Divider(height: 1, thickness: 1, color: ContasTokens.divisor);

  Widget _discoDeIcone(IconData icone) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          border: Border.all(color: ContasTokens.rotulo, width: 1.2),
          shape: BoxShape.circle,
        ),
        child: Icon(icone, size: 14, color: ContasTokens.rotulo),
      );

  Widget _linhaDoNome() {
    final previa = Account(
      userId: '',
      nome: _nome.text,
      categoria: _categoria,
      imagemId: _imagemId,
      imagemPath: _imagemPath,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Icon(PhosphorIconsLight.textAa,
              size: 22, color: ContasTokens.rotulo),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: _nome,
              style: ContasTokens.campoGrande(ContasTokens.texto),
              cursorColor: ContasTokens.azul,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Nome',
                hintStyle: ContasTokens.campoGrande(ContasTokens.apagado),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Escolher a imagem da conta',
            child: InkWell(
              onTap: _escolherImagem,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_imagemId == null && _imagemPath == null)
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF1F1F1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(PhosphorIconsLight.bank,
                            size: 20, color: Color(0xFF202124)),
                      )
                    else
                      AvatarDaConta(conta: previa, tamanho: 40),
                    const Icon(Icons.chevron_right,
                        size: 22, color: ContasTokens.rotulo),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaDeMoeda({
    required Widget icone,
    required String rotulo,
    required TextEditingController controller,
    required String semantica,
    bool aceitaNegativo = true,
    String? ajuda,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          SizedBox(width: 26, child: Center(child: icone)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(rotulo,
                style: ContasTokens.rotuloTexto(ContasTokens.rotulo)),
          ),
          if (ajuda != null)
            IconButton(
              tooltip: 'O que é isto?',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(Icons.help_outline,
                  size: 18, color: ContasTokens.rotulo),
              onPressed: () =>
                  explicar(context, titulo: rotulo, texto: ajuda),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: CampoDeMoeda(
              controller: controller,
              aceitaNegativo: aceitaNegativo,
              semanticaLabel: semantica,
              estilo: ContasTokens.valor(ContasTokens.rotulo),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaDaCategoria() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Categoria',
              style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _categoria.cor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(_categoria.icone, size: 18, color: _categoria.cor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(_categoria.nome,
                    style: ContasTokens.rotuloTexto(ContasTokens.texto)),
              ),
              PopupMenuButton<AccountCategory>(
                tooltip: 'Escolher categoria',
                icon: const Icon(Icons.keyboard_arrow_down,
                    color: ContasTokens.rotulo, size: 24),
                color: ContasTokens.popup,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
                ),
                onSelected: (c) => _mudou(() => _categoria = c),
                itemBuilder: (_) => [
                  for (final c in _categoriasOferecidas)
                    PopupMenuItem<AccountCategory>(
                      value: c,
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: c.cor.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(c.icone, size: 15, color: c.cor),
                          ),
                          const SizedBox(width: 12),
                          Text(c.nome,
                              style: ContasTokens.rotuloTexto(
                                  ContasTokens.texto)),
                        ],
                      ),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Criar categoria',
                icon: const Icon(Icons.add, color: ContasTokens.rotulo, size: 22),
                onPressed: _criarCategoria,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// As cinco fixas, mais a categoria criada nesta sessão, se houver.
  List<AccountCategory> get _categoriasOferecidas {
    const fixas = AccountCategory.padroes;
    if (fixas.any((c) => c.nome == _categoria.nome)) return fixas;
    return [...fixas, _categoria];
  }

  Widget _linhaDeAgrupamento() {
    final mae = ctrl.porId(_agrupadaEmId);
    final previa = mae == null
        ? null
        : Account(
            userId: '',
            nome: mae.nome,
            categoria: mae.categoria,
            imagemId: mae.imagemId,
            imagemPath: mae.imagemPath,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Agrupar em',
              style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
          const SizedBox(height: 8),
          InkWell(
            onTap: _escolherAgrupamento,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  if (previa != null)
                    AvatarDaConta(conta: previa, tamanho: 34)
                  else
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F1F1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(PhosphorIconsLight.bank,
                          size: 17, color: Color(0xFF202124)),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(mae?.nome ?? 'Nenhuma',
                        style: ContasTokens.rotuloTexto(
                            mae == null
                                ? ContasTokens.rotulo
                                : ContasTokens.texto)),
                  ),
                  const Icon(Icons.keyboard_arrow_down,
                      color: ContasTokens.rotulo, size: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaDoNumero() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Icon(PhosphorIconsLight.hash,
              size: 22, color: ContasTokens.rotulo),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: _numero,
              style: ContasTokens.rotuloTexto(ContasTokens.texto),
              cursorColor: ContasTokens.azul,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Número da conta',
                hintStyle: ContasTokens.rotuloTexto(ContasTokens.apagado),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Para que serve o número',
            icon: const Icon(Icons.help_outline,
                size: 18, color: ContasTokens.rotulo),
            onPressed: () => explicar(
              context,
              titulo: 'Número da conta',
              texto: 'O número ajuda o app a reconhecer esta conta quando um '
                  'extrato é importado ou quando chega uma notificação do '
                  'banco — é por ele que o lançamento cai na conta certa, sem '
                  'você precisar escolher.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaDeDados() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(PhosphorIconsLight.note,
                size: 22, color: ContasTokens.rotulo),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: _dados,
              minLines: 1,
              maxLines: 5,
              style: ContasTokens.rotuloTexto(ContasTokens.texto),
              cursorColor: ContasTokens.azul,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Dados adicionais',
                hintStyle: ContasTokens.rotuloTexto(ContasTokens.apagado),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _switches() => [
        _Chave(
          icone: PhosphorIconsLight.star,
          rotulo: 'Conta padrão',
          descricao: 'Vem escolhida nos novos lançamentos. Só uma conta pode '
              'ser padrão: ligar aqui desliga a anterior.',
          valor: _padrao,
          onChanged: (v) => _mudou(() => _padrao = v),
        ),
        _Chave(
          icone: PhosphorIconsLight.bell,
          rotulo: 'Padrão para importação de notificações deste banco',
          valor: _padraoImportacao,
          onChanged: (v) => _mudou(() => _padraoImportacao = v),
        ),
        _Chave(
          icone: PhosphorIconsLight.squaresFour,
          rotulo: 'Exibir na tela de Resumo',
          descricao: 'Entra no card "Contas" da tela inicial.',
          valor: _exibirNoResumo,
          onChanged: (v) => _mudou(() => _exibirNoResumo = v),
        ),
        _Chave(
          icone: PhosphorIconsLight.chartBar,
          rotulo: 'Conta para investimentos',
          valor: _investimentos,
          onChanged: (v) => _mudou(() => _investimentos = v),
        ),
        _Chave(
          icone: PhosphorIconsLight.currencyDollarSimple,
          rotulo: 'Ignorar nos totais',
          descricao: 'O saldo continua visível, mas separado: aparece em '
              '"Não somadas" no detalhamento.',
          valor: _ignorarNosTotais,
          onChanged: (v) => _mudou(() => _ignorarNosTotais = v),
        ),
        _Chave(
          icone: PhosphorIconsLight.archive,
          rotulo: 'Arquivada',
          descricao: 'Sai da lista sem apagar nada. As movimentações '
              'continuam no histórico.',
          valor: _arquivada,
          onChanged: (v) => _mudou(() => _arquivada = v),
        ),
      ];

  // ── Ações ─────────────────────────────────────────────────────────────────

  Future<void> _escolherImagem() async {
    final escolha = await Get.to<EscolhaDeImagem>(
      () => const ImagePickerScreen(),
    );
    if (escolha == null) return;

    _mudou(() {
      _imagemId = escolha.bancoId;
      _imagemPath = escolha.caminhoDoArquivo;
    });

    // O nome vazio herda o nome da instituição — é o atalho que o briefing
    // pede, e nunca sobrescreve o que o usuário já escreveu.
    if (_nome.text.trim().isEmpty && escolha.nome != null) {
      _nome.text = escolha.nome!;
    }
  }

  Future<void> _escolherAgrupamento() async {
    final candidatas = ctrl.contas
        .where((c) => c.id != widget.editando?.id && c.agrupadaEmId == null)
        .toList();

    await abrirFolhaDoModulo<void>(
      context,
      alturaInicial: 0.5,
      conteudo: (ctx) => Column(
        children: [
          const AlcaDaFolha(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Agrupar em',
                  style: ContasTokens.nomeGrande(ContasTokens.texto)),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              children: [
                ListTile(
                  leading: const Icon(Icons.block,
                      color: ContasTokens.rotulo, size: 22),
                  title: Text('Nenhuma',
                      style: ContasTokens.rotuloTexto(ContasTokens.texto)),
                  onTap: () {
                    _mudou(() => _agrupadaEmId = null);
                    Navigator.of(ctx).pop();
                  },
                ),
                for (final c in candidatas)
                  ListTile(
                    leading: AvatarDaConta(conta: c, tamanho: 34),
                    title: Text(c.nome,
                        style: ContasTokens.rotuloTexto(ContasTokens.texto)),
                    subtitle: Text(c.categoria.nome,
                        style:
                            ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
                    onTap: () {
                      _mudou(() => _agrupadaEmId = c.id);
                      Navigator.of(ctx).pop();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _criarCategoria() async {
    final nome = TextEditingController();
    var cor = AccountCategory.coresDisponiveis.first;
    var icone = AccountCategory.iconesDisponiveis.first;

    final criada = await showDialog<AccountCategory>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, redesenhar) => AlertDialog(
          backgroundColor: ContasTokens.popup,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
          ),
          title: Text('Nova categoria',
              style: ContasTokens.nomeDaConta(ContasTokens.texto)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nome,
                autofocus: true,
                style: ContasTokens.rotuloTexto(ContasTokens.texto),
                cursorColor: ContasTokens.azul,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Nome da categoria',
                  hintStyle: ContasTokens.rotuloTexto(ContasTokens.apagado),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: ContasTokens.divisor),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: ContasTokens.azul),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('Ícone',
                  style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final i in AccountCategory.iconesDisponiveis)
                    _Opcao(
                      selecionada: i.codePoint == icone.codePoint,
                      onTap: () => redesenhar(() => icone = i),
                      filho: Icon(i, size: 18, color: ContasTokens.texto),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Cor',
                  style: ContasTokens.rotuloPequeno(ContasTokens.rotulo)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in AccountCategory.coresDisponiveis)
                    _Opcao(
                      selecionada: c.toARGB32() == cor.toARGB32(),
                      onTap: () => redesenhar(() => cor = c),
                      filho: Container(
                        width: 18,
                        height: 18,
                        decoration:
                            BoxDecoration(color: c, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancelar',
                  style: ContasTokens.botao(ContasTokens.rotulo)),
            ),
            TextButton(
              onPressed: () {
                final texto = nome.text.trim();
                if (texto.isEmpty) return;
                Navigator.of(ctx).pop(AccountCategory(
                  nome: texto,
                  cor: cor,
                  icone: icone,
                  // Categoria criada pelo usuário entra como "outros" no
                  // `kind`: é o valor que o banco aceita, e o nome rico viaja
                  // ao lado dele.
                  kind: AccountCategory.outros.kind,
                ));
              },
              child:
                  Text('Criar', style: ContasTokens.botao(ContasTokens.azul)),
            ),
          ],
        ),
      ),
    );

    nome.dispose();
    if (criada != null) _mudou(() => _categoria = criada);
  }

  Future<bool> _confirmarDescarte() => perguntar(
        context,
        titulo: 'Descartar alterações?',
        texto: 'O que você mudou nesta conta ainda não foi salvo.',
        rotuloConfirmar: 'Descartar',
        corConfirmar: ContasTokens.negativo,
      );

  Future<void> _salvar() async {
    final nome = _nome.text.trim();
    if (nome.isEmpty) return;

    if (ctrl.nomeRepetido(nome, ignorandoId: widget.editando?.id)) {
      CustomToast.errorToast(
        'Nome repetido',
        'Já existe uma conta chamada "$nome".',
      );
      return;
    }

    final novoSaldoInicial = valorDeMoeda(_saldo.text);
    if (_editando &&
        (novoSaldoInicial - widget.editando!.saldoInicial).abs() >= 0.005) {
      final ok = await perguntar(
        context,
        titulo: 'Mudar o Saldo Inicial?',
        texto: 'O Saldo Inicial é a base de todos os meses desta conta. '
            'Mudá-lo recalcula o saldo de cada mês, inclusive os já '
            'fechados.',
        rotuloConfirmar: 'Mudar',
      );
      if (!ok) return;
    }

    final userId = widget.editando?.userId ?? ctrl.usuarioId;
    if (userId == null) {
      CustomToast.errorToast('Sem sessão', 'Entre de novo para salvar.');
      return;
    }

    final conta = Account(
      id: widget.editando?.id,
      userId: userId,
      nome: nome,
      categoria: _categoria,
      saldoInicial: novoSaldoInicial,
      chequeEspecial: valorDeMoeda(_cheque.text),
      imagemId: _imagemId,
      imagemPath: _imagemPath,
      agrupadaEmId: _agrupadaEmId,
      numero: _numero.text,
      dadosAdicionais: _dados.text,
      padrao: _padrao,
      padraoDeImportacao: _padraoImportacao,
      exibirNoResumo: _exibirNoResumo,
      paraInvestimentos: _investimentos,
      ignorarNosTotais: _ignorarNosTotais,
      arquivada: _arquivada,
      ordem: widget.editando?.ordem ?? ctrl.contas.length,
    );

    final ok = await ctrl.salvar(conta);
    if (ok && mounted) {
      _alterado = false;
      Get.back<void>();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Peças locais
// ─────────────────────────────────────────────────────────────────────────────

class _Chave extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final String? descricao;
  final bool valor;
  final ValueChanged<bool> onChanged;

  const _Chave({
    required this.icone,
    required this.rotulo,
    this.descricao,
    required this.valor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icone, size: 22, color: ContasTokens.rotulo),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo,
                    style: ContasTokens.rotuloTexto(ContasTokens.texto)),
                if (descricao != null) ...[
                  const SizedBox(height: 2),
                  Text(descricao!,
                      style:
                          ContasTokens.rotuloPequeno(ContasTokens.apagado)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            value: valor,
            onChanged: onChanged,
            activeThumbColor: const Color(0xFF101010),
            activeTrackColor: ContasTokens.azul,
            inactiveThumbColor: const Color(0xFFD5D5D5),
            inactiveTrackColor: ContasTokens.trilhoDesligado,
            trackOutlineColor:
                const WidgetStatePropertyAll<Color>(Colors.transparent),
          ),
        ],
      ),
    );
  }
}

class _Opcao extends StatelessWidget {
  final bool selecionada;
  final VoidCallback onTap;
  final Widget filho;

  const _Opcao({
    required this.selecionada,
    required this.onTap,
    required this.filho,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selecionada ? ContasTokens.azulSuave : ContasTokens.card,
          border: Border.all(
            color: selecionada ? ContasTokens.azul : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: filho,
      ),
    );
  }
}
