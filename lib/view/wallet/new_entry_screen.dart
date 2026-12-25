// Tela de lançamento: "Nova Receita" e "Nova Despesa" são a mesma tela.
//
// O `TransactionType` troca título, cor de destaque e a lista de categorias.
// Nada mais muda — as regras do razão valem igual para os dois lados.

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/redactor.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:uuid/uuid.dart';

import 'package:spendify/config/formatters.dart';
import 'package:spendify/model/wallet/dictation.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/split.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/shared/category_menu.dart';
import 'package:spendify/view/shared/category_picker_field.dart';
import 'package:spendify/view/shared/new_category_sheet.dart';
import 'package:spendify/model/wallet/series_edit.dart';
import 'package:spendify/view/wallet/entry_menu.dart';
import 'package:spendify/view/wallet/new_entry_sheets.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/shared/na_frente.dart';

const Color _fundo = Color(0xFF0A0A0A);
const Color _divisor = Color(0x14FFFFFF);
const Color _iconeCinza = Color(0xFFB0B0B0);
const Color _rotuloCinza = Color(0xFF9AA0A6);
const double _colunaDoIcone = 64;

/// O campo de categoria não traz margem própria, porque na tela de Conta quem
/// dá a margem é a lista. Aqui quem dá é cada linha: sem isto o disco encostava
/// na borda da tela, fora da coluna da Conta logo abaixo.
const _margemDaCategoria = EdgeInsets.fromLTRB(_colunaDoIcone, 8, 16, 0);

final NumberFormat _real =
    NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final DateFormat _dia = DateFormat('dd/MM/yyyy', 'pt_BR');
final DateFormat _hora = DateFormat('HH:mm');
final DateFormat _mesPorExtenso = DateFormat('MMMM', 'pt_BR');

class NewEntryScreen extends StatefulWidget {
  final TransactionType tipo;

  /// Quando vem preenchido, a tela abre para corrigir essa linha em vez de
  /// criar uma nova.
  final TransactionModel? editando;

  /// Abre com este cartão já escolhido no lugar da conta.
  final String? cartaoId;

  /// O que a pessoa ditou. A tela abre com o que o app entendeu da frase, para
  /// ela conferir e salvar.
  final Ditado? ditado;

  const NewEntryScreen({
    super.key,
    this.tipo = TransactionType.income,
    this.editando,
    this.cartaoId,
    this.ditado,
  });

  @override
  State<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends State<NewEntryScreen> {
  late final EntryFormController f =
      Get.put(EntryFormController(widget.tipo), tag: widget.tipo.name);

  final _repo = TransactionRepository();
  final _descricaoFocus = FocusNode();

  /// Some ao limpar os campos: dali em diante o lançamento é digitado.
  late Ditado? _ditado = widget.ditado;

  AccountsController? _contasCtrl;
  SelectedMonthController? _mesCtrl;

  /// Descrições já usadas, para o autocompletar. Vêm do que o mês carregado
  /// já tem em mãos — nenhuma consulta nova só para sugerir texto.
  List<String> _descricoesConhecidas = const [];
  List<String> _tagsConhecidas = const [];

  @override
  void initState() {
    super.initState();
    _contasCtrl = Get.isRegistered<AccountsController>()
        ? Get.find<AccountsController>()
        : Get.put(AccountsController());
    if (Get.isRegistered<SelectedMonthController>()) {
      _mesCtrl = Get.find<SelectedMonthController>();
      _descricoesConhecidas = _mesCtrl!.transacoes
          .map((t) => t.descricao.trim())
          .where((d) => d.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
    }
    final alvo = widget.editando;
    if (alvo != null) {
      f.carregarDe(alvo);
    } else if (widget.cartaoId != null) {
      f.escolherCartaoId(widget.cartaoId!);
    } else {
      final ditado = _ditado;
      if (ditado != null) _preencherDoDitado(ditado);
      _preSelecionarConta();
    }
    _tags.rodar();
  }

  void _preencherDoDitado(Ditado d) {
    if (d.valor != null) f.definirValor(d.valor!);
    f.descricao.text = d.descricao ?? '';
    f.categoriaInicial = d.categoria;
    final cartao =
        widget.tipo.ehReceita ? null : d.cartao(_cartoes.cartoes);
    if (cartao != null) f.escolherCartaoId(cartao.id!);
  }

  /// O app leu "recebi" onde era gasto, ou o contrário: a mesma frase, na
  /// outra tela.
  void _trocarTipo() => Get.off(
        () => NewEntryScreen(
          tipo: widget.tipo.ehReceita
              ? TransactionType.expense
              : TransactionType.income,
          ditado: _ditado,
        ),
        // As duas telas têm o mesmo nome de rota, e sem isto o GetX ignora.
        preventDuplicates: false,
        transition: Transition.noTransition,
      );

  /// As tags do cliente, não uma lista inventada. Se a consulta falhar, a
  /// tela segue: o seletor ainda deixa criar as tags na hora.
  late final _tags = LeituraDeTela(() async {
    try {
      final tags = await _repo.tagsUsadas();
      if (!mounted || LeituraDeTela.superada) return;
      if (!listEquals(tags, _tagsConhecidas)) {
        setState(() => _tagsConhecidas = tags);
      }
    } catch (e) {
      debugPrint('NewEntryScreen: não deu para ler as tags — $e');
      LeituraDeTela.falhou();
    }
  });

  /// A última conta usada vem marcada; na falta dela, a primeira da lista.
  ///
  /// Quem guarda essa escolha é o aparelho: o mês carregado traz as
  /// movimentações, mas não de qual conta cada uma saiu.
  static const _chaveDaUltimaConta = 'ultima_conta_do_lancamento';

  Future<void> _preSelecionarConta() async {
    final prefs = await SharedPreferences.getInstance();
    final ultima = prefs.getString(_chaveDaUltimaConta);
    final contas = _contasCtrl?.contas;
    if (contas == null) return;

    void escolher() {
      if (f.contaId.value != null || f.noCartao || contas.isEmpty) return;
      f.contaId.value =
          contas.any((c) => c.id == ultima) ? ultima : contas.first.id;
    }

    escolher();
    ever<List<AccountModel>>(contas, (_) => escolher());
  }

  final _cartoes = CardsController.instancia;

  /// Os cartões que cabem neste lançamento, com o padrão na frente. Receita no
  /// cartão é estorno, e só aparece quando a linha já é um.
  List<CardModel> get _cartoesOferecidos {
    _cartoes.geracao.value;
    if (widget.tipo.ehReceita && !f.noCartao) return const [];
    final lista = _cartoes.cartoes;
    return [
      ...lista.where((c) => c.isDefault),
      ...lista.where((c) => !c.isDefault),
    ];
  }

  Future<void> _lembrarConta(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chaveDaUltimaConta, id);
  }

  @override
  void dispose() {
    _tags.encerrar();
    _descricaoFocus.dispose();
    Get.delete<EntryFormController>(tag: widget.tipo.name);
    super.dispose();
  }

  // ───────────────────────────────────────────────────────── ações

  Future<void> _fechar() async {
    if (!f.temAlteracoes) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final descartar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: fundoDoSheet,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Descartar alterações?',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: const Text(
          'O que você preencheu não será salvo.',
          style: TextStyle(color: _rotuloCinza, fontSize: 15, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child:
                const Text('Cancelar', style: TextStyle(color: _rotuloCinza)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Descartar',
                style: TextStyle(color: widget.tipo.destaque)),
          ),
        ],
      ),
    );
    if (descartar == true && mounted) Navigator.of(context).pop();
  }

  /// Salvar não espera a rede: os lançamentos entram nas telas, o formulário
  /// fecha, e a gravação corre por trás (acao_imediata.dart).
  Future<void> _salvar() async {
    // O segundo toque de um toque duplo chega com o formulário já saindo, e
    // lançaria a mesma conta outra vez.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final falta = f.faltando;
    if (falta.isNotEmpty) {
      f.errosVisiveis.addAll(falta);
      _avisar(_textoDoQueFalta(falta));
      return;
    }

    // O molde da conta fixa guarda uma categoria só.
    if (f.repeticao.value.ehFixa && f.multicategoria.value) {
      _avisar('Conta fixa tem uma categoria só. Desligue a divisão.');
      return;
    }

    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) {
      _avisar('Sua sessão expirou. Entre de novo para salvar.');
      return;
    }

    f.salvando.value = true;
    try {
      if (f.ehEdicao) {
        await _salvarEdicao();
        return;
      }
      final base = f.dataDoMes;
      final rep = f.repeticao.value;
      final total = f.ocorrencias;

      final cartaoId = f.cartaoId.value;
      final cartao = cartaoId == null
          ? null
          : _cartoes.porId(cartaoId) ?? await FinanceRepository().card(cartaoId);
      if (cartaoId != null && cartao == null) {
        _avisar('Este cartão não existe mais. Escolha outro.');
        return;
      }
      final parcelada = cartao != null && rep.ehParcelada;
      final valor = f.valorDaOcorrencia;
      final descricao = f.descricao.text.trim().isEmpty
          ? (f.categoria.value?.nome ?? widget.tipo.substantivo)
          : f.descricao.text.trim();
      final observacoes = f.observacoes.text.trim();
      final marcadores = f.tagsComHashtags;
      // Quantos dias o vencimento está à frente da data que vai para `date`:
      // a mesma distância vale para cada ocorrência da recorrência.
      final adianto = f.vencimento.value.difference(base).inDays;

      // Com a divisão ligada, cada parte vira uma linha. É o que mantém o
      // total do mês, o gráfico e o saldo somando do jeito de sempre; só o
      // `split_group` lembra que elas são a mesma compra.
      final pedacos = f.multicategoria.value
          ? [
              for (final p in f.partes)
                (p.categoria.nome, p.subcategoria, p.valor)
            ]
          : [
              (
                f.categoria.value?.nome ?? 'Outros',
                f.subcategoria.value,
                valor,
              )
            ];

      // A fixa é um molde: daqui sai só a ocorrência deste mês, ligada a ele, e
      // as próximas nascem sozinhas, esperando confirmação.
      final fixa = !rep.ehFixa
          ? null
          : RecurrenceModel(
              id: const Uuid().v4(),
              userId: userId,
              description: descricao,
              amount: valor,
              type: widget.tipo.valorNoBanco,
              category: f.categoria.value?.nome ?? 'Outros',
              accountId: cartao == null ? f.contaId.value : null,
              cardId: cartaoId,
              dayOfMonth: f.diaDaFixa,
              startDate: base,
            );

      final linhas = <LinhaMudada>[];
      for (var i = 0; i < total; i++) {
        // Um grupo por ocorrência: a divisão de janeiro não é a de fevereiro.
        final grupo = pedacos.length > 1 ? const Uuid().v4() : null;
        // Só a primeira ocorrência nasce efetivada: as seguintes ainda não
        // aconteceram, e entrar como realizadas inflaria o saldo. A parcela do
        // cartão é diferente: a compra já foi feita, e o limite dela também.
        final confirmada = f.efetivada.value && (i == 0 || parcelada);
        final data = rep.proxima(base, i);

        for (final (categoria, subcategoria, quanto) in pedacos) {
          final nova = TransactionModel(
            id: const Uuid().v4(),
            userId: userId,
            // Em parcelada, o valor digitado é o total; a divisão já veio em
            // cima dele, então cada parte se divide pelas parcelas junto.
            amount: f.multicategoria.value && rep.ehParcelada && total > 1
                ? quanto / total
                : quanto,
            description: descricao,
            type: widget.tipo.valorNoBanco,
            category: categoria,
            date: data,
            accountId: f.contaId.value,
            cardId: cartaoId,
            recurrenceId: fixa?.id,
            paymentMethod: cartao == null ? null : 'credit',
            confirmationStatus: confirmada ? 'confirmed' : 'pending',
            source: _ditado == null ? 'manual' : 'audio',
            installmentNumber: rep.ehParcelada ? i + 1 : null,
            installmentsTotal: rep.ehParcelada ? total : null,
            subcategory: subcategoria,
            notes: observacoes.isEmpty ? null : observacoes,
            tags: marcadores,
            // No cartão, quem vence e quem é paga é a fatura.
            dueDate:
                cartao != null ? null : data.add(Duration(days: adianto)),
            // Só a ocorrência que nasce efetivada tem data de efetivação; as
            // outras recebem a sua quando forem confirmadas.
            settledDate:
                confirmada && cartao == null ? f.efetivacao.value : null,
            splitGroup: grupo,
          );
          linhas.add(LinhaMudada(depois: nova.toLinha()));
        }
      }

      if (!mounted) return;
      final nome = widget.tipo.ehReceita ? 'salvar_receita' : 'salvar_despesa';
      _mostrarEFechar(
        'salvar',
        linhas,
        base,
        // Um toque em salvar é uma ação só, mesmo quando vira doze linhas.
        gravar: () => audited(
          nome,
          dados: {'faixa_valor': Redactor.faixaDeValor(valor)},
          () async {
            // O molde primeiro: a ocorrência aponta para ele.
            if (fixa != null) await FinanceRepository().createRecurrence(fixa);
            return parcelada
                ? _gravarParcelas(cartao, base, linhas)
                : _repo.gravar(linhas);
          },
        ),
        // Desfazer tiraria a ocorrência e deixaria a conta fixa valendo.
        comDesfazer: fixa == null,
      );
    } catch (e) {
      debugPrint('NewEntryScreen: falha ao salvar — $e');
      _avisar('Não deu para salvar. Confira a conexão e tente de novo.');
    } finally {
      f.salvando.value = false;
    }
  }

  /// Compra parcelada no cartão: uma parcela por fatura, em faturas seguidas,
  /// mesmo quando o mês curto encosta uma data na outra.
  Future<List<Linha?>> _gravarParcelas(
      CardModel cartao, DateTime base, List<LinhaMudada> linhas) async {
    int parcela(LinhaMudada l) => l.depois!['installment_number'] as int;
    final faturas = await FinanceRepository()
        .invoicesForInstallments(cartao, base, parcela(linhas.last));
    return _repo.gravar([
      for (final l in linhas)
        LinhaMudada(depois: {
          ...l.depois!,
          'card_invoice_id': faturas[parcela(l) - 1].id,
        }),
    ]);
  }

  /// Põe [linhas] nas telas, manda gravar e fecha o formulário.
  ///
  /// Se o lançamento caiu em outro mês, o aviso oferece ir até lá no lugar do
  /// "Desfazer" — senão ele some da vista sem explicação.
  void _mostrarEFechar(
    String acao,
    List<LinhaMudada> linhas,
    DateTime data, {
    Gravacao? gravar,
    bool comDesfazer = true,
  }) {
    final ctrl = _mesCtrl;
    final atual = ctrl?.mesSelecionado.value;
    final outroMes = atual != null &&
        (data.year != atual.year || data.month != atual.month);
    final nome = _mesPorExtenso.format(data);

    if (f.contaId.value != null) unawaited(_lembrarConta(f.contaId.value!));
    mudarNaHora(
      context,
      acao,
      linhas,
      gravar: gravar,
      feito: outroMes
          ? '${widget.tipo.substantivo} salva em '
              '${nome[0].toUpperCase()}${nome.substring(1)}'
          : '${widget.tipo.substantivo} salva',
      falhou: 'Não deu para salvar. Confira a conexão.',
      comDesfazer: comDesfazer,
      botao: outroMes
          ? ('Ver', () => ctrl!.irPara(DateTime(data.year, data.month)))
          : null,
      cor: widget.tipo.destaque,
    );
    Navigator.of(context).pop(true);
  }

  /// Grava as correções na linha que já existe.
  ///
  /// Só os campos do formulário são tocados: o que a efetivação escreveu —
  /// de onde a linha veio, se é de uma série — fica como está. A data que
  /// decide o mês segue a mesma regra do lançamento novo, senão corrigir
  /// uma linha poderia mudá-la de mês sem que o cliente pedisse.
  Future<void> _salvarEdicao() async {
    final t = widget.editando!;

    // Numa conta fixa, perguntar antes de gravar: depois de escrito não
    // adianta o cliente descobrir que a correção valia para doze meses.
    var alcance = AlcanceDaEdicao.soEsta;
    var serie = const <TransactionModel>[];
    if (t.ehFixa) {
      f.salvando.value = false;
      final escolha = await escolherNaSerie(
        context,
        t,
        widget.tipo,
        titulo: 'Salvar ${widget.tipo.artigoSubstantivo}',
      );
      if (escolha == null || !mounted) return;
      (alcance, serie) = escolha;
      f.salvando.value = true;
    }

    final base = f.dataDoMes;
    final descricao = f.descricao.text.trim().isEmpty
        ? (f.categoria.value?.nome ?? widget.tipo.substantivo)
        : f.descricao.text.trim();
    final observacoes = f.observacoes.text.trim();

    final campos = <String, dynamic>{
      'amount': f.valorDaOcorrencia,
      'description': descricao,
      'category': f.categoria.value?.nome ?? 'Outros',
      'subcategory': f.subcategoria.value,
      'account_id': f.contaId.value,
      // Só vai quando há cartão no meio: numa edição comum, mexer na coluna
      // refaria a fatura de quem nunca teve uma.
      if (f.noCartao || t.cardId != null) ...{
        'card_id': f.cartaoId.value,
        'payment_method': f.noCartao ? 'credit' : null,
      },
      'date': _soData(base),
      'due_date': f.noCartao ? null : _soData(f.vencimento.value),
      'notes': observacoes.isEmpty ? null : observacoes,
      'tags': f.tagsComHashtags,
      'confirmation_status': f.efetivada.value ? 'confirmed' : 'pending',
      'settled_date': f.efetivada.value && !f.noCartao
          ? _soData(f.efetivacao.value)
          : null,
    };

    // Só o que a série compartilha viaja para as outras ocorrências: as datas
    // e a efetivação de cada mês continuam sendo daquele mês.
    final comuns = oQueVaiParaASerie(campos);
    final linhas = [
      LinhaMudada(antes: t.toLinha(), depois: corrigida(t.toLinha(), campos)),
      for (final o in ocorrenciasAlcancadas(
          alcance: alcance, serie: serie, atual: t))
        LinhaMudada(antes: o.toLinha(), depois: corrigida(o.toLinha(), comuns)),
    ];
    if (!alcance.vaiAlemDesta) {
      _mostrarEFechar('corrigir', linhas, base);
      return;
    }
    _mostrarEFechar(
      'corrigir',
      linhas,
      base,
      // O molde vai junto, senão o mês seguinte nasceria com os dados antigos.
      // Ele não volta com as linhas, e por isso aqui não há "Desfazer".
      comDesfazer: false,
      gravar: () => audited('editar_lancamento', () async {
        final ficaram = await _repo.gravar(linhas);
        await FinanceRepository()
            .updateRecurrence(t.recurrenceId!, moldeAtualizado(campos));
        return ficaram;
      }, dados: {'entidade_id': t.id}),
    );
  }

  static String _soData(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _textoDoQueFalta(List<String> falta) {
    if (falta.contains('valor')) return 'Informe um valor maior que zero.';
    if (falta.contains('conta')) {
      return widget.tipo.ehReceita
          ? 'Escolha a conta.'
          : 'Escolha a conta ou o cartão.';
    }
    return 'Escolha a categoria.';
  }

  void _avisar(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: fundoDoSheet,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Text(texto, style: const TextStyle(color: Colors.white)),
      ));
  }

  // ───────────────────────────────────────────────────────── build

  @override
  Widget build(BuildContext context) => NaFrente(child: _tela(context));

  Widget _tela(BuildContext context) {
    final destaque = widget.tipo.destaque;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (jaSaiu, _) {
        if (!jaSaiu) _fechar();
      },
      child: Scaffold(
        backgroundColor: _fundo,
        resizeToAvoidBottomInset: true,
        appBar: _barra(destaque),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_ditado != null) ...[
                  _linhaDoDitado(_ditado!, destaque),
                  const _Divisor(),
                ],
                _linhaDescricao(),
                const _Divisor(),
                _linhaValor(destaque),
                const _Divisor(),
                // Numa edição a repetição fica de fora: mudar a série é
                // outro assunto, com outras perguntas — e aqui se corrige
                // esta ocorrência.
                if (!f.ehEdicao) ...[
                  _linhaRepeticao(),
                  _linhaDeVezes(destaque),
                  const _Divisor(),
                ],
                _linhaMulticategorias(destaque),
                const _Divisor(),
                _linhaVencimento(),
                const _Divisor(),
                Obx(() => _mostraEfetivada
                    ? Column(children: [
                        _linhaEfetivada(destaque),
                        const _Divisor(),
                      ])
                    : const SizedBox.shrink()),
                // Com a divisão ligada, categoria e subcategoria dão lugar
                // à lista: uma despesa dividida não tem uma categoria só, e
                // mostrar as duas coisas ao mesmo tempo faria o cliente
                // preencher um campo que não vale mais.
                Obx(() => f.multicategoria.value
                    ? _blocoDaDivisao(destaque)
                    : Column(
                        children: [
                          Padding(
                            padding: _margemDaCategoria,
                            child: _linhaCategoria(destaque),
                          ),
                          const _Divisor(),
                          Padding(
                            padding: _margemDaCategoria,
                            child: _linhaSubcategoria(destaque),
                          ),
                        ],
                      )),
                const _Divisor(),
                _linhaConta(destaque),
                const _Divisor(),
                _linhaTags(destaque),
                const _Divisor(),
                _linhaLancamento(),
                _linhaEfetivacao(),
                const _Divisor(),
                _linhaObservacoes(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _barra(Color destaque) {
    return AppBar(
      backgroundColor: _fundo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        onPressed: _fechar,
        tooltip: 'Fechar',
        icon: const Icon(Icons.close, color: Colors.white),
      ),
      title: Text(
        widget.editando == null
            ? widget.tipo.titulo
            : widget.tipo.tituloDaEdicao,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w500,
        ),
      ),
      titleSpacing: 0,
      actions: [
        Obx(() {
          final pode = f.podeSalvar && !f.salvando.value;
          return Opacity(
            opacity: pode ? 1 : 0.4,
            child: Semantics(
              button: true,
              enabled: pode,
              label: 'Salvar ${widget.tipo.substantivo.toLowerCase()}',
              child: FilledButton(
                onPressed: pode ? _salvar : null,
                style: FilledButton.styleFrom(
                  backgroundColor: destaque,
                  disabledBackgroundColor: destaque,
                  foregroundColor: const Color(0xFF0A0A0A),
                  disabledForegroundColor: const Color(0xFF0A0A0A),
                  minimumSize: const Size(84, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: f.salvando.value
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF0A0A0A),
                        ),
                      )
                    : const Text('Salvar',
                        style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          );
        }),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: Colors.white),
          tooltip: 'Mais opções',
          color: fundoDoSheet,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onSelected: (v) {
            if (v == 'limpar') {
              f.limpar();
              setState(() => _ditado = null);
            } else {
              _duplicarUltima();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'limpar',
              child:
                  Text('Limpar campos', style: TextStyle(color: Colors.white)),
            ),
            PopupMenuItem(
              value: 'duplicar',
              child: Text(widget.tipo.duplicarUltima,
                  style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  /// Copia o último lançamento do mesmo tipo: valor, descrição e categoria.
  /// A data não vem junto — duplicar é repetir o gasto, não a data dele.
  void _duplicarUltima() {
    final ultima = _mesCtrl?.transacoes.firstWhereOrNull(
        (t) => widget.tipo.ehReceita ? t.valor > 0 : t.valor < 0);
    if (ultima == null) {
      _avisar('Não há ${widget.tipo.substantivo.toLowerCase()} anterior '
          'neste mês para duplicar.');
      return;
    }
    f.definirValor(ultima.valor.abs());
    f.descricao.text = ultima.descricao;
    final cat =
        f.categorias.firstWhereOrNull((c) => c.nome == ultima.categoria);
    if (cat != null) f.escolherCategoria(cat);
    setState(() {});
  }

  // ───────────────────────────────────────────────────────── linhas

  /// A frase que a pessoa disse, para ela ter com o que comparar os campos.
  Widget _linhaDoDitado(Ditado d, Color destaque) {
    return _Linha(
      icone: PhosphorIconsLight.microphone,
      rotuloSemantico: 'O que você disse',
      conteudo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '“${d.frase}”',
            style: const TextStyle(
                color: Colors.white, fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 4),
          Text(
            d.valor == null
                ? 'Não entendi o valor. Preencha antes de salvar.'
                : 'Confira os campos antes de salvar.',
            style: const TextStyle(
                color: _rotuloCinza, fontSize: 14, height: 1.35),
          ),
          TextButton(
            onPressed: _trocarTipo,
            style: TextButton.styleFrom(
              foregroundColor: destaque,
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              minimumSize: const Size(0, 44),
            ),
            child: Text(
                widget.tipo.ehReceita ? 'Era uma despesa' : 'Era uma receita'),
          ),
        ],
      ),
    );
  }

  Widget _linhaDescricao() {
    return _Linha(
      icone: PhosphorIconsLight.textAlignLeft,
      rotuloSemantico: 'Descrição',
      conteudo: Autocomplete<String>(
        // O Autocomplete nasce com o controlador dele, vazio. Numa edição
        // isso apagava a descrição aos olhos do cliente: o texto seguia no
        // formulário, mas o campo aparecia em branco.
        initialValue: TextEditingValue(text: f.descricao.text),
        optionsBuilder: (valor) {
          final t = valor.text.trim().toLowerCase();
          if (t.isEmpty) return const Iterable<String>.empty();
          return _descricoesConhecidas
              .where((d) => d.toLowerCase().contains(t))
              .take(5);
        },
        onSelected: (v) => f.descricao.text = v,
        optionsViewBuilder: (ctx, aoEscolher, opcoes) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: fundoDoSheet,
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200, maxWidth: 280),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final o in opcoes)
                    InkWell(
                      onTap: () => aoEscolher(o),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Text(o,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 15)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        fieldViewBuilder: (ctx, texto, foco, aoEnviar) {
          // O Autocomplete tem controlador próprio; espelhamos no do
          // formulário para o resto da tela continuar lendo um lugar só.
          texto.addListener(() => f.descricao.text = texto.text);
          return TextField(
            controller: texto,
            focusNode: foco,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            style: const TextStyle(color: Colors.white, fontSize: 20),
            decoration: const InputDecoration(
              hintText: 'Descrição',
              hintStyle: TextStyle(color: _rotuloCinza, fontSize: 20),
              // O tema do app pinta e emoldura todo TextField. Nesta tela
              // quem separa os campos é o divisor, não uma caixa.
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          );
        },
      ),
    );
  }

  Widget _linhaValor(Color destaque) {
    return Obx(() {
      final erro = f.errosVisiveis.contains('valor');
      return _Linha(
        icone: PhosphorIconsLight.currencyCircleDollar,
        rotuloSemantico: 'Valor',
        conteudo: _CampoDeValor(
          centavos: f.centavos.value,
          erro: erro,
          aoDigitar: f.digitar,
        ),
        fim: IconButton(
          tooltip: 'Calculadora',
          onPressed: () async {
            final r = await abrirCalculadora(
              context,
              inicial: f.valor,
              destaque: destaque,
            );
            if (r != null) f.definirValor(r);
          },
          icon: const Icon(PhosphorIconsLight.calculator,
              color: _iconeCinza, size: 24),
        ),
      );
    });
  }

  Widget _linhaRepeticao() {
    return Obx(() => _LinhaRotulada(
          icone: PhosphorIconsLight.repeat,
          rotulo: 'Repetição',
          valor: f.repeticao.value.rotulo,
          aoTocar: () => escolherRepeticao(context, f),
          fim: const Icon(Icons.keyboard_arrow_down,
              color: _iconeCinza, size: 24),
        ));
  }

  Widget _linhaDeVezes(Color destaque) {
    return Obx(() {
      final rep = f.repeticao.value;
      return AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: rep.ehFixa
            ? Padding(
                padding: const EdgeInsets.fromLTRB(_colunaDoIcone, 0, 24, 16),
                child: Text(
                  'Todo mês, no dia ${f.diaDaFixa}. As próximas aparecem em '
                  '"A confirmar". Para pausar, use o menu Contas fixas.',
                  style: const TextStyle(
                      color: _rotuloCinza, fontSize: 14, height: 1.4),
                ),
              )
            : !rep.temContagem
            ? const SizedBox(width: double.infinity)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Divisor(),
                  _Linha(
                    icone: PhosphorIconsLight.listNumbers,
                    rotuloSemantico: rep.rotuloDaContagem,
                    conteudo: Row(
                      children: [
                        Text(rep.rotuloDaContagem,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 17)),
                        const Spacer(),
                        _Contador(
                          valor: f.vezes.value,
                          destaque: destaque,
                          aoMudar: (v) => f.vezes.value = v,
                        ),
                      ],
                    ),
                  ),
                  if (rep.ehParcelada && f.centavos.value > 0)
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(_colunaDoIcone, 0, 24, 12),
                      child: Text(
                        '${f.vezes.value}x de ${_real.format(f.valorDaOcorrencia)}',
                        style:
                            const TextStyle(color: _rotuloCinza, fontSize: 14),
                      ),
                    ),
                ],
              ),
      );
    });
  }

  Widget _linhaVencimento() {
    return Obx(() => _LinhaSimples(
          icone: PhosphorIconsLight.calendarBlank,
          texto: f.noCartao ? 'Data da compra' : 'Data vencimento',
          valor: _apelidoDaData(f.vencimento.value),
          aoTocar: () async {
            final d = await _escolherData(f.vencimento.value);
            if (d != null) f.vencimento.value = d;
          },
        ));
  }

  /// Compra no cartão não tem o que efetivar: quem é paga é a fatura. Sobra o
  /// caso da que chegou por SMS, planilha ou conta fixa e espera confirmação.
  bool get _mostraEfetivada =>
      !f.noCartao || (widget.editando?.isPending ?? false);

  Widget _linhaEfetivada(Color destaque) {
    return Obx(() => _Linha(
          icone: PhosphorIconsLight.checkCircle,
          rotuloSemantico: 'Efetivada',
          aoTocar: () => f.efetivada.toggle(),
          conteudo: Row(
            children: [
              const Expanded(
                child: Text('Efetivada',
                    style: TextStyle(color: Colors.white, fontSize: 17)),
              ),
              Switch(
                value: f.efetivada.value,
                onChanged: (v) => f.efetivada.value = v,
                activeTrackColor: destaque,
                activeThumbColor: const Color(0xFF0A0A0A),
              ),
            ],
          ),
        ));
  }

  /// A linha de Categoria.
  ///
  /// A seta abre o menu com as que existem; o "+" cria uma nova. São dois
  /// alvos de toque separados porque são duas ações diferentes, e um toque
  /// perto da borda não pode disparar a outra.
  /// A chave que liga a divisão por categorias.
  ///
  /// Fica junto da repetição, antes das datas, porque é uma decisão sobre o
  /// que este lançamento é — e não sobre quando ele acontece.
  Widget _linhaMulticategorias(Color destaque) {
    return Obx(() => _Linha(
          icone: PhosphorIconsLight.shapes,
          rotuloSemantico: 'Multicategorias',
          aoTocar: () => f.alternarDivisao(!f.multicategoria.value),
          conteudo: Row(
            children: [
              const Expanded(
                child: Text('Multicategorias',
                    style: TextStyle(color: Colors.white, fontSize: 17)),
              ),
              Switch(
                value: f.multicategoria.value,
                onChanged: f.alternarDivisao,
                activeTrackColor: destaque,
                activeThumbColor: const Color(0xFF0A0A0A),
              ),
            ],
          ),
        ));
  }

  /// A lista de partes, com o quanto ainda falta.
  ///
  /// O "restante" fica visível o tempo todo, e não só quando dá erro: quem
  /// está dividindo R$ 312,47 precisa saber a cada linha quanto sobrou, ou
  /// vai somar de cabeça e errar.
  Widget _blocoDaDivisao(Color destaque) {
    return Obx(() {
      final falta = restante(f.centavos.value, f.partes);
      final fechada = falta == 0 && f.partes.isNotEmpty;

      return Padding(
        // Começa na coluna dos ícones, e não na do texto: a linha leva nome,
        // valor e dois botões, e em 360 de largura o nome não caberia.
        padding: const EdgeInsets.fromLTRB(24, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 16, bottom: 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Divisão por categorias',
                        style: TextStyle(color: Colors.white, fontSize: 15)),
                  ),
                  Text(
                    fechada
                        ? 'Fechou'
                        : falta > 0
                            ? 'Restante: ${Fmt.money(falta / 100)}'
                            : 'Passou: ${Fmt.money(-falta / 100)}',
                    style: TextStyle(
                      fontSize: 13,
                      color: fechada ? destaque : const Color(0xFFE57373),
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < f.partes.length; i++)
              _ItemDaDivisao(
                parte: f.partes[i],
                destaque: destaque,
                aoTrocarCategoria: () => _trocarCategoriaDaParte(i),
                aoTrocarValor: () => _trocarValorDaParte(i, destaque),
                aoFechar: falta == 0 ? null : () => _fecharNaParte(i),
                aoRemover: f.partes.length > 1 ? () => _removerParte(i) : null,
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _adicionarParte(destaque),
                icon: Icon(Icons.add, size: 20, color: destaque),
                label: Text('Adicionar categoria',
                    style: TextStyle(color: destaque, fontSize: 15)),
              ),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _adicionarParte(Color destaque) async {
    if (f.categorias.isEmpty) return;
    final escolha = await abrirMenuDeCategorias(
      context,
      categorias: f.categorias,
    );
    if (escolha == null) return;
    f.partes.add(ParteDaDivisao(
      categoria: escolha,
      subcategoria: _subPadrao(escolha),
      // Nasce com o que falta: é quase sempre o que o cliente ia digitar, e
      // quando não é, ele corrige um número em vez de somar dois.
      centavos: restante(f.centavos.value, f.partes).clamp(0, 999999999),
    ));
  }

  /// A subcategoria com que uma categoria entra numa parte da divisão.
  /// Mesma regra do formulário: "Outros" na frente.
  String _subPadrao(Categoria c) {
    for (final s in c.subcategorias) {
      if (s.nome.toLowerCase().trim() == 'outros') return s.nome;
    }
    return c.subcategorias.isEmpty ? 'Outros' : c.subcategorias.first.nome;
  }

  Future<void> _trocarCategoriaDaParte(int i) async {
    final escolha = await abrirMenuDeCategorias(
      context,
      categorias: f.categorias,
      selecionadaId: f.partes[i].categoria.id,
    );
    if (escolha == null) return;
    f.partes[i] = f.partes[i].copyWith(
      categoria: escolha,
      subcategoria: _subPadrao(escolha),
    );
  }

  Future<void> _trocarValorDaParte(int i, Color destaque) async {
    final novo = await abrirCalculadora(
      context,
      inicial: f.partes[i].valor,
      destaque: destaque,
    );
    if (novo == null) return;
    f.partes[i] = f.partes[i].copyWith(centavos: (novo * 100).round().abs());
  }

  void _fecharNaParte(int i) =>
      f.partes.assignAll(fecharNaParte(f.centavos.value, f.partes, i));

  void _removerParte(int i) => f.partes.removeAt(i);

  Widget _linhaCategoria(Color destaque) {
    return Obx(() {
      final c = f.categoria.value;
      return Builder(
        builder: (ctx) => CampoDeCategoria(
          categoria: c,
          aoAbrirMenu: () async {
            final escolha = await abrirMenuDeCategorias(
              ctx,
              categorias: f.categorias,
              selecionadaId: c?.id,
            );
            if (escolha != null) f.escolherCategoria(escolha);
          },
          aoCriar: () => _criarCategoria(destaque),
        ),
      );
    });
  }

  Future<void> _criarCategoria(Color destaque) async {
    final rascunho = await criarCategoria(
      context,
      tipo: widget.tipo.ehReceita
          ? TipoDeCategoria.receita
          : TipoDeCategoria.despesa,
      destaque: destaque,
      jaUsados: f.categorias.map((c) => c.nome),
    );
    if (rascunho == null || !mounted) return;
    try {
      await f.adicionarCategoria(Categoria(
        nome: rascunho.nome,
        corValor: rascunho.cor.toARGB32(),
        iconeNome: rascunho.iconeNome,
        tipo: widget.tipo.ehReceita
            ? TipoDeCategoria.receita
            : TipoDeCategoria.despesa,
        mostrarNoResumo: rascunho.mostrarNoResumo,
      ));
    } catch (e) {
      if (mounted) _avisar('Não deu para criar a categoria: $e');
    }
  }

  Widget _linhaSubcategoria(Color destaque) {
    return Obx(() {
      final mae = f.categoria.value;
      return Builder(
        builder: (ctx) => CampoDeSubcategoria(
          mae: mae,
          nome: f.subcategoria.value,
          aoAbrirMenu: () async {
            if (mae == null) return;
            final escolha = await abrirMenuDeSubcategorias(
              ctx,
              categoria: mae,
              selecionadaNome: f.subcategoria.value,
            );
            if (escolha != null) f.subcategoria.value = escolha.nome;
          },
          aoCriar: () => _criarSubcategoria(destaque),
        ),
      );
    });
  }

  Future<void> _criarSubcategoria(Color destaque) async {
    final mae = f.categoria.value;
    if (mae == null || mae.id == null) return;
    final rascunho = await criarSubcategoria(
      context,
      mae: mae,
      candidatas: f.categorias.where((c) => c.id != null).toList(),
      destaque: destaque,
    );
    if (rascunho == null || !mounted) return;
    final destino = rascunho.mae ?? mae;
    try {
      await f.adicionarSubcategoria(Subcategoria(
        categoriaId: destino.id!,
        nome: rascunho.nome,
        // Cor igual à da mãe é herança, não escolha: guardar nulo deixa a
        // subcategoria acompanhar a mãe se ela mudar de cor depois.
        corValor: rascunho.cor.toARGB32() == destino.cor.toARGB32()
            ? null
            : rascunho.cor.toARGB32(),
        iconeNome: rascunho.iconeNome,
      ));
      // Criou dentro de outra categoria: a tela vai junto, senão a
      // subcategoria escolhida não seria a de quem está no campo acima.
      if (destino.id != mae.id) f.categoria.value = destino;
    } catch (e) {
      if (mounted) _avisar('Não deu para criar a subcategoria: $e');
    }
  }

  Widget _linhaConta(Color destaque) {
    return Obx(() {
      final contas = _contasCtrl?.contas ?? <AccountModel>[];
      final conta = contas.firstWhereOrNull((c) => c.id == f.contaId.value);
      final cartoes = _cartoesOferecidos;
      final cartao = _cartoes.porId(f.cartaoId.value);
      // Em qual fatura a compra cai é a dúvida de quem compra perto do
      // fechamento: a resposta fica à vista antes de salvar.
      final vence = cartao == null
          ? null
          : _cartoes.vencimentoDaCompra(cartao, f.vencimento.value);
      return _LinhaRotulada(
        rotulo: f.noCartao
            ? vence == null
                ? 'Cartão'
                : 'Cartão, na fatura que vence em ${_dia.format(vence)}'
            : cartoes.isEmpty
                ? 'Conta'
                : 'Conta ou cartão',
        valor: cartao?.name ??
            conta?.name ??
            (f.noCartao ? 'Carregando…' : 'Escolher'),
        erro: f.errosVisiveis.contains('conta'),
        inicio: cartao != null
            ? SizedBox(
                height: 36,
                child: FittedBox(child: CardVisual(cartao: cartao)))
            : conta == null
                ? null
                : SeloDaConta(conta: conta),
        aoTocar: () =>
            escolherConta(context, f, contas.toList(), cartoes: cartoes),
        fim: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.keyboard_arrow_down, color: _iconeCinza, size: 24),
            IconButton(
              tooltip: 'Anexar comprovante',
              onPressed: () => _avisar(
                  'Anexar comprovante ainda não está ligado nesta versão.'),
              icon: const Icon(PhosphorIconsLight.receipt,
                  color: _iconeCinza, size: 22),
            ),
          ],
        ),
      );
    });
  }

  Widget _linhaTags(Color destaque) {
    return Obx(() {
      final escolhidas = f.tags.toList();
      return _Linha(
        icone: PhosphorIconsLight.tag,
        rotuloSemantico: 'Tags',
        aoTocar: () async {
          final r = await escolherTags(
            context,
            escolhidas: escolhidas,
            conhecidas: _tagsConhecidas,
            destaque: destaque,
          );
          if (r != null) {
            f.tags.value = r;
            _tagsConhecidas = {..._tagsConhecidas, ...r}.toList()..sort();
          }
        },
        conteudo: Row(
          children: [
            const Text('Tags',
                style: TextStyle(color: Colors.white, fontSize: 17)),
            const SizedBox(width: 12),
            Expanded(
              child: escolhidas.isEmpty
                  ? const SizedBox.shrink()
                  : Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in escolhidas.take(3))
                          _Chip(texto: t, cor: destaque),
                        if (escolhidas.length > 3)
                          _Chip(
                              texto: '+${escolhidas.length - 3}',
                              cor: destaque),
                      ],
                    ),
            ),
          ],
        ),
        fim: const Icon(Icons.keyboard_arrow_right,
            color: _iconeCinza, size: 24),
      );
    });
  }

  Widget _linhaLancamento() {
    return Obx(() => _Linha(
          icone: PhosphorIconsLight.calendarPlus,
          rotuloSemantico: 'Data de lançamento',
          conteudo: Row(
            children: [
              const Expanded(
                child: Text('Data lançamento',
                    style: TextStyle(color: Colors.white, fontSize: 17)),
              ),
              _BotaoDeTexto(
                texto: _apelidoDaData(f.lancamento.value),
                aoTocar: () async {
                  final d = await _escolherData(f.lancamento.value);
                  if (d == null) return;
                  final h = f.lancamento.value;
                  f.lancamento.value =
                      DateTime(d.year, d.month, d.day, h.hour, h.minute);
                },
              ),
              const SizedBox(width: 8),
              _BotaoDeTexto(
                texto: _hora.format(f.lancamento.value),
                aoTocar: _escolherHora,
              ),
            ],
          ),
        ));
  }

  Widget _linhaEfetivacao() {
    return Obx(() => AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !f.efetivada.value || f.noCartao
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Divisor(),
                    _LinhaSimples(
                      icone: PhosphorIconsLight.calendarCheck,
                      texto: 'Data efetivação',
                      valor: _apelidoDaData(f.efetivacao.value),
                      aoTocar: () async {
                        final d = await _escolherData(f.efetivacao.value);
                        if (d != null) f.definirEfetivacao(d);
                      },
                    ),
                  ],
                ),
        ));
  }

  Widget _linhaObservacoes() {
    return _Linha(
      icone: PhosphorIconsLight.note,
      rotuloSemantico: 'Observações e hashtags',
      conteudo: TextField(
        controller: f.observacoes,
        maxLines: null,
        minLines: 1,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(color: Colors.white, fontSize: 17),
        decoration: const InputDecoration(
          hintText: 'Observações e hashtags',
          hintStyle: TextStyle(color: _rotuloCinza, fontSize: 17),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        ),
      ),
      fim: IconButton(
        tooltip: 'O que são hashtags',
        onPressed: _explicarHashtags,
        icon: const Icon(PhosphorIconsLight.question,
            color: _iconeCinza, size: 22),
      ),
    );
  }

  void _explicarHashtags() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: fundoDoSheet,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Hashtags',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: const Text(
          'Escreva #viagem no texto e "viagem" entra como tag do lançamento, '
          'sem você precisar escolher na lista.',
          style: TextStyle(color: _rotuloCinza, fontSize: 15, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child:
                Text('Entendi', style: TextStyle(color: widget.tipo.destaque)),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────── datas

  Future<DateTime?> _escolherData(DateTime atual) {
    return showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: DateTime(atual.year - 5),
      lastDate: DateTime(atual.year + 5),
      builder: (ctx, filho) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: ColorScheme.dark(
            primary: widget.tipo.destaque,
            onPrimary: const Color(0xFF0A0A0A),
            surface: fundoDoSheet,
            onSurface: Colors.white,
          ),
          dialogTheme: const DialogThemeData(backgroundColor: fundoDoSheet),
        ),
        child: filho!,
      ),
    );
  }

  Future<void> _escolherHora() async {
    final atual = f.lancamento.value;
    final h = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: atual.hour, minute: atual.minute),
      builder: (ctx, filho) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: ColorScheme.dark(
            primary: widget.tipo.destaque,
            onPrimary: const Color(0xFF0A0A0A),
            surface: fundoDoSheet,
            onSurface: Colors.white,
          ),
        ),
        child: filho!,
      ),
    );
    if (h == null) return;
    f.lancamento.value =
        DateTime(atual.year, atual.month, atual.day, h.hour, h.minute);
  }

  /// "Hoje", "Ontem", "Amanhã" ou a data cheia.
  static String _apelidoDaData(DateTime d) {
    final hoje = DateTime.now();
    final so = DateTime(d.year, d.month, d.day);
    final base = DateTime(hoje.year, hoje.month, hoje.day);
    final dias = so.difference(base).inDays;
    switch (dias) {
      case 0:
        return 'Hoje';
      case -1:
        return 'Ontem';
      case 1:
        return 'Amanhã';
      default:
        return _dia.format(d);
    }
  }
}

// ═══════════════════════════════════════════════════════════ peças

/// A linha padrão: coluna fixa do ícone à esquerda, conteúdo no meio, algo
/// opcional à direita. Altura mínima de 64 para o toque nunca ficar apertado.
class _Linha extends StatelessWidget {
  final IconData? icone;
  final Widget conteudo;
  final Widget? fim;
  final VoidCallback? aoTocar;
  final String rotuloSemantico;
  final double alturaMinima;

  const _Linha({
    required this.conteudo,
    required this.rotuloSemantico,
    this.icone,
    this.fim,
    this.aoTocar,
    this.alturaMinima = 64,
  });

  @override
  Widget build(BuildContext context) {
    final linha = Container(
      constraints: BoxConstraints(minHeight: alturaMinima),
      padding: const EdgeInsets.only(right: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: _colunaDoIcone,
            child: icone == null
                ? null
                : ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Icon(icone, color: _iconeCinza, size: 24),
                    ),
                  ),
          ),
          Expanded(child: conteudo),
          if (fim != null) fim!,
        ],
      ),
    );

    return Semantics(
      label: rotuloSemantico,
      button: aoTocar != null,
      child: aoTocar == null ? linha : InkWell(onTap: aoTocar, child: linha),
    );
  }
}

/// Linha de rótulo pequeno em cima e valor embaixo.
class _LinhaRotulada extends StatelessWidget {
  final IconData? icone;
  final String rotulo;
  final String valor;
  final Widget? inicio;
  final Widget? fim;
  final VoidCallback aoTocar;
  final bool erro;

  const _LinhaRotulada({
    required this.rotulo,
    required this.valor,
    required this.aoTocar,
    this.icone,
    this.inicio,
    this.fim,
    this.erro = false,
  });

  @override
  Widget build(BuildContext context) {
    return _Linha(
      icone: icone,
      rotuloSemantico: '$rotulo: $valor',
      aoTocar: aoTocar,
      alturaMinima: 72,
      fim: fim,
      conteudo: Padding(
        padding: EdgeInsets.only(left: icone == null ? 0 : 0, right: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(rotulo,
                style: const TextStyle(color: _rotuloCinza, fontSize: 13)),
            const SizedBox(height: 4),
            Row(
              children: [
                if (inicio != null) ...[inicio!, const SizedBox(width: 10)],
                Expanded(
                  child: Text(
                    valor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: erro ? const Color(0xFFE57373) : Colors.white,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Texto à esquerda, valor à direita.
class _LinhaSimples extends StatelessWidget {
  final IconData icone;
  final String texto;
  final String valor;
  final VoidCallback aoTocar;

  const _LinhaSimples({
    required this.icone,
    required this.texto,
    required this.valor,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    return _Linha(
      icone: icone,
      rotuloSemantico: '$texto: $valor',
      aoTocar: aoTocar,
      conteudo: Row(
        children: [
          Expanded(
            child: Text(texto,
                style: const TextStyle(color: Colors.white, fontSize: 17)),
          ),
          Text(valor,
              style: const TextStyle(color: _rotuloCinza, fontSize: 16)),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _Divisor extends StatelessWidget {
  const _Divisor();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: _divisor);
}

/// O campo do valor. Não é um TextField: os centavos entram pela direita,
/// como em caixa de banco, e a máscara nunca briga com o cursor.
class _CampoDeValor extends StatefulWidget {
  final int centavos;
  final bool erro;
  final ValueChanged<int> aoDigitar;

  const _CampoDeValor({
    required this.centavos,
    required this.erro,
    required this.aoDigitar,
  });

  @override
  State<_CampoDeValor> createState() => _CampoDeValorState();
}

class _CampoDeValorState extends State<_CampoDeValor> {
  /// 99.999.999,99 é teto de sobra.
  static const _maximoDeDigitos = 10;

  final _foco = FocusNode();

  /// Só os algarismos do valor. É daqui que ele sai inteiro a cada tecla:
  /// olhar só a última fazia a de apagar repetir um número.
  late final _digitos = TextEditingController(text: _emDigitos);

  String get _emDigitos => widget.centavos == 0 ? '' : '${widget.centavos}';

  int get _digitado => int.tryParse(_digitos.text) ?? 0;

  @override
  void didUpdateWidget(_CampoDeValor antigo) {
    super.didUpdateWidget(antigo);
    // A calculadora, o ditado e o duplicar mudam o valor por fora.
    if (_digitado != widget.centavos) {
      _digitos.value = TextEditingValue(
        text: _emDigitos,
        selection: TextSelection.collapsed(offset: _emDigitos.length),
      );
    }
  }

  @override
  void dispose() {
    _digitos.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texto = _real.format(widget.centavos / 100);
    return Semantics(
      label: 'Valor',
      value: texto,
      textField: true,
      child: Stack(
        children: [
          // O campo de verdade fica invisível: ele só serve para abrir o
          // teclado numérico e receber as teclas.
          SizedBox(
            height: 1,
            width: 1,
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _digitos,
                focusNode: _foco,
                keyboardType: TextInputType.number,
                showCursor: false,
                style: const TextStyle(color: Colors.transparent, fontSize: 1),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(_maximoDeDigitos),
                ],
                onChanged: (_) => widget.aoDigitar(_digitado),
                onTapOutside: (_) => _foco.unfocus(),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _foco.requestFocus(),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.centerLeft,
              decoration: widget.erro
                  ? const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFE57373)),
                      ),
                    )
                  : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  texto,
                  maxLines: 1,
                  style: TextStyle(
                    color: widget.erro
                        ? const Color(0xFFE57373)
                        : widget.centavos == 0
                            ? _rotuloCinza
                            : Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// − n + para repetições e parcelas. Mínimo de 2.
class _Contador extends StatelessWidget {
  final int valor;
  final Color destaque;
  final ValueChanged<int> aoMudar;

  const _Contador({
    required this.valor,
    required this.destaque,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Menos uma',
          onPressed: valor > 2 ? () => aoMudar(valor - 1) : null,
          icon: Icon(Icons.remove,
              color: valor > 2 ? _iconeCinza : Colors.white24, size: 22),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$valor',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Mais uma',
          onPressed: valor < 120 ? () => aoMudar(valor + 1) : null,
          icon: Icon(Icons.add, color: destaque, size: 22),
        ),
      ],
    );
  }
}

class _BotaoDeTexto extends StatelessWidget {
  final String texto;
  final VoidCallback aoTocar;
  const _BotaoDeTexto({required this.texto, required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Text(texto,
            style: const TextStyle(color: _rotuloCinza, fontSize: 16)),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String texto;
  final Color cor;
  const _Chip({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: cor, fontSize: 13),
      ),
    );
  }
}

/// Uma parte da divisão: categoria, subcategoria e valor.
///
/// O valor fica à direita e abre a mesma calculadora do campo principal —
/// quem divide uma nota costuma somar itens, e digitar "12+8,50" é o que ele
/// faria no papel.
class _ItemDaDivisao extends StatelessWidget {
  final ParteDaDivisao parte;
  final Color destaque;
  final VoidCallback aoTrocarCategoria;
  final VoidCallback aoTrocarValor;

  /// Joga o que falta nesta parte. Nulo quando já fechou.
  final VoidCallback? aoFechar;

  /// Nulo na última parte: uma divisão sem nenhuma categoria não é divisão.
  final VoidCallback? aoRemover;

  const _ItemDaDivisao({
    required this.parte,
    required this.destaque,
    required this.aoTrocarCategoria,
    required this.aoTrocarValor,
    this.aoFechar,
    this.aoRemover,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: aoTrocarCategoria,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: parte.categoria.cor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: PhosphorIcon(parte.categoria.icone,
                            size: 17, color: const Color(0xFF1A1A1A)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(parte.categoria.nome,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15)),
                          Text(parte.subcategoria,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _iconeCinza, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: aoTrocarValor,
            child: Text(Fmt.money(parte.valor),
                style: const TextStyle(color: Colors.white, fontSize: 15)),
          ),
          if (aoFechar != null)
            IconButton(
              onPressed: aoFechar,
              tooltip: 'Jogar o restante aqui',
              icon:
                  Icon(Icons.vertical_align_bottom, size: 20, color: destaque),
            ),
          if (aoRemover != null)
            IconButton(
              onPressed: aoRemover,
              tooltip: 'Tirar da divisão',
              icon: const Icon(Icons.close, size: 20, color: _iconeCinza),
            ),
        ],
      ),
    );
  }
}
