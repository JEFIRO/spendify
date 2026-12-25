// Criar ou editar um modelo de planilha, em três passos: um arquivo de exemplo, o
// que é cada coluna, e o nome. O exemplo é lido e esquecido: do arquivo só fica o
// formato.

import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/modelos_csv_controller.dart';
import 'package:spendify/data/repositories/categories_repository.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/leitor_de_planilha.dart';
import 'package:spendify/view/finance/csv_pecas.dart';

class ModeloCsvScreen extends StatefulWidget {
  /// O que se edita. Nulo cria um novo.
  final ModeloCsv? modelo;

  /// Um arquivo já aberto, para não pedir de novo.
  final Uint8List? bytes;
  const ModeloCsvScreen({super.key, this.modelo, this.bytes});

  @override
  State<ModeloCsvScreen> createState() => _ModeloCsvScreenState();
}

class _ModeloCsvScreenState extends State<ModeloCsvScreen> {
  final _leitor = LeitorDePlanilha();
  final _rolagem = ScrollController();
  late final _nome = TextEditingController(text: widget.modelo?.nome);

  var _passo = 0;
  Uint8List? _bytes;
  LeituraCsv? _leitura;
  late FormatoCsv _formato = widget.modelo?.formato ?? const FormatoCsv();
  late String _destino = switch (widget.modelo) {
    ModeloCsv(:final contaId?) => 'c:$contaId',
    ModeloCsv(:final cartaoId?) => 'k:$cartaoId',
    _ => '',
  };
  var _lendo = false;
  var _salvando = false;
  String? _erro;
  String? _erroDoNome;

  var _contas = const <AccountModel>[];
  var _cartoes = const <CardModel>[];
  var _categorias = const <String>[];

  bool get _editando => widget.modelo != null;

  @override
  void initState() {
    super.initState();
    if (widget.bytes case final b?) _abrir(b);
    _carregarListas();
  }

  @override
  void dispose() {
    _leitor.cancelar();
    _rolagem.dispose();
    _nome.dispose();
    super.dispose();
  }

  /// Conta padrão e regras são opcionais: sem rede, o resto do assistente anda.
  Future<void> _carregarListas() async {
    try {
      final fin = FinanceRepository();
      final cat = CategoriesRepository();
      final (contas, cartoes, despesas, receitas) = await (
        fin.accountsWithBalance(),
        fin.cards(),
        cat.doTipo(TipoDeCategoria.despesa),
        cat.doTipo(TipoDeCategoria.receita),
      ).wait;
      if (!mounted) return;
      setState(() {
        _contas = contas;
        _cartoes = cartoes;
        _categorias = {
          for (final c in [...despesas, ...receitas]) c.nome,
        }.toList();
      });
    } catch (e) {
      debugPrint('ModeloCsvScreen._carregarListas: $e');
    }
  }

  // ───────────────────────────────────────────────────────── o exemplo

  Future<void> _escolher() async {
    try {
      final arquivo = await FilePicker.pickFile(
        dialogTitle: 'Escolha um extrato de exemplo',
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
      if (arquivo == null) return;
      final bytes = await arquivo.readAsBytes();
      if (mounted) await _abrir(bytes);
    } catch (e) {
      debugPrint('ModeloCsvScreen._escolher: $e');
      if (mounted) {
        setState(() =>
            _erro = 'Não consegui abrir este arquivo. Tente baixar de novo.');
      }
    }
  }

  Future<void> _abrir(Uint8List bytes) async {
    if (pareceBinario(bytes)) {
      setState(() => _erro = 'Este arquivo não é CSV. Se for uma planilha do '
          'Excel, abra e use "Salvar como" > CSV.');
      return;
    }
    _bytes = bytes;
    _leitura = null;
    await _ler(primeira: true);
  }

  /// Na [primeira], vale o que o app detecta ou o modelo em edição. Depois, o que
  /// a pessoa ajustou.
  Future<void> _ler({bool primeira = false}) async {
    final bytes = _bytes;
    if (bytes == null) return;
    setState(() {
      _lendo = true;
      _erro = null;
    });
    final modelo = widget.modelo;
    try {
      final lida = await _leitor.ler(PedidoCsv(
        bytes: bytes,
        hoje: DateTime.now(),
        ajuste: primeira ? null : _formato,
        modelos: [if (primeira && modelo != null) modelo],
        forcado: primeira ? modelo?.id : null,
        destino: _destino,
      ));
      // Nula: outra leitura tomou o lugar, e é ela que conta.
      if (lida == null || !mounted) return;
      setState(() {
        _leitura = lida;
        _formato = formatoResolvido(_formato, lida);
        _lendo = false;
      });
    } catch (e) {
      debugPrint('ModeloCsvScreen._ler: $e');
      if (!mounted) return;
      setState(() {
        _lendo = false;
        _erro = 'Não consegui ler esta planilha.';
      });
    }
  }

  void _mudar(FormatoCsv f) {
    setState(() => _formato = f);
    _ler();
  }

  // ───────────────────────────────────────────────────────── os passos

  void _ir(int passo) {
    setState(() => _passo = passo);
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
  }

  bool get _podeAvancar =>
      !_lendo &&
      !_salvando &&
      switch (_passo) {
        0 => _leitura != null || _editando,
        1 => _formato.completo,
        _ => _formato.completo && (_leitura?.linhas.isNotEmpty ?? true),
      };

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    final destino = (
      conta: _destino.startsWith('c:') ? _destino.substring(2) : null,
      cartao: _destino.startsWith('k:') ? _destino.substring(2) : null,
    );
    final antigo = widget.modelo;
    final m = antigo == null
        ? ModeloCsv.novo(
            nome: _nome.text,
            assinatura: _leitura!.assinatura,
            formato: _formato,
            contaId: destino.conta,
            cartaoId: destino.cartao,
          )
        : antigo.copyWith(
            nome: _nome.text,
            assinatura: _leitura?.assinatura,
            formato: _formato,
            destino: destino,
            // O padrão era da conta antiga.
            padraoDaConta: antigo.padraoDaConta &&
                destino.conta == antigo.contaId &&
                destino.cartao == antigo.cartaoId,
          );
    final problema = await modelosCsv().salvar(m);
    if (!mounted) return;
    if (problema == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _salvando = false;
      _erroDoNome = problema;
    });
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: _passo == 0,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) _ir(_passo - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_editando ? 'Editar modelo' : 'Novo modelo',
              style: AppTypography.heading3(cs.onSurface)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(6),
            child: Semantics(
              label: 'Passo ${_passo + 1} de 3',
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (_passo + 1) / 3),
                duration: duracaoCurta(context),
                builder: (_, v, __) =>
                    LinearProgressIndicator(value: v, minHeight: 4),
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                AppDimens.spaceSM, AppDimens.spaceXL, AppDimens.spaceLG),
            child: ElevatedButton(
              onPressed: !_podeAvancar
                  ? null
                  : _passo == 2
                      ? _salvar
                      : () => _ir(_passo + 1),
              child: Text(_passo == 2 ? 'Salvar modelo' : 'Continuar'),
            ),
          ),
        ),
        body: Column(
          children: [
            if (_lendo)
              const LinearProgressIndicator(
                  minHeight: 2, semanticsLabel: 'Lendo a planilha'),
            Expanded(
              child: AnimatedSwitcher(
                duration: duracaoCurta(context),
                child: ListView(
                  key: ValueKey(_passo),
                  // Durante a troca há duas listas, e a rolagem é de uma só.
                  controller: _rolagemDe(_passo),
                  padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                      AppDimens.spaceLG, AppDimens.spaceXL, AppDimens.spaceXXL),
                  children: [
                    if (_erro case final erro?)
                      Semantics(
                        liveRegion: true,
                        child: AvisoCsv(erro,
                            icone: PhosphorIconsLight.warningCircle,
                            erro: true),
                      ),
                    ...switch (_passo) {
                      0 => _exemplo(cs),
                      1 => _colunas(cs),
                      _ => _final(cs),
                    },
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  ScrollController? _rolagemDe(int passo) => passo == 2 ? _rolagem : null;

  List<Widget> _titulo(ColorScheme cs, String titulo, String texto) => [
        Text(titulo, style: AppTypography.heading2(cs.onSurface)),
        const SizedBox(height: AppDimens.spaceSM),
        Text(texto, style: AppTypography.body(cs.onSurfaceVariant)),
        const SizedBox(height: AppDimens.spaceXL),
      ];

  List<Widget> _exemplo(ColorScheme cs) {
    final l = _leitura;
    return [
      ..._titulo(
        cs,
        'Um arquivo de exemplo',
        _editando
            ? 'Escolha um extrato para conferir as mudanças, ou continue sem '
                'ele.'
            : 'Escolha um extrato deste banco. Eu descubro o formato e não '
                'guardo o arquivo.',
      ),
      OutlinedButton(
        onPressed: _lendo ? null : _escolher,
        style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48)),
        child: Text(l == null ? 'Escolher arquivo' : 'Outro arquivo'),
      ),
      if (l != null) ...[
        const SizedBox(height: AppDimens.spaceXL),
        Text('As primeiras linhas',
            style: AppTypography.bodySemiBold(cs.onSurface)),
        const SizedBox(height: AppDimens.spaceSM),
        CartaoCsv(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (l.cabecalho != null)
                  Text(l.cabecalho!.join('  ·  '),
                      style: AppTypography.captionSemiBold(cs.onSurface)),
                for (final linha in l.amostra.take(5))
                  Text(linha.join('  ·  '),
                      style: AppTypography.caption(cs.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  List<Widget> _colunas(ColorScheme cs) {
    final l = _leitura;
    final titulos = _titulosDasColunas();
    return [
      ..._titulo(
        cs,
        'O que é cada coluna?',
        'Já preenchi o que reconheci. Toque no nome em cima da coluna para '
            'mudar. O valor pode estar numa coluna com sinal ou em duas, Débito '
            'e Crédito.',
      ),
      TabelaDeColunas(
        titulos: titulos,
        amostra: l?.amostra.take(5).toList() ?? const [],
        colunas: _formato.colunas,
        aoEscolher: (i, campo) => _mudar(_formato.comColuna(i, campo)),
      ),
      const SizedBox(height: AppDimens.spaceLG),
      if (l != null)
        LinhaAoVivo(l)
      else if (!_formato.completo)
        const AvisoCsv('Diga qual coluna é a data e qual é o valor.',
            erro: true),
    ];
  }

  List<String> _titulosDasColunas() {
    if (_leitura case final l?) {
      return [for (var i = 0; i < l.colunas; i++) l.titulo(i)];
    }
    final pronto = widget.modelo == null ? null : prontoDaCopia(widget.modelo!);
    if (pronto != null) return pronto.titulos.keys.toList();
    final ultima = _formato.colunas.keys.fold(-1, max);
    return [for (var i = 0; i <= ultima; i++) 'Coluna ${i + 1}'];
  }

  List<Widget> _final(ColorScheme cs) => [
        ..._titulo(cs, 'Dê um nome',
            'É por ele que você acha o modelo depois.'),
        TextField(
          controller: _nome,
          maxLength: tamanhoDoNome,
          style: AppTypography.bodyLarge(cs.onSurface),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) {
            if (_erroDoNome != null) setState(() => _erroDoNome = null);
          },
          decoration: campoCsv(context, 'Nome do modelo')
              .copyWith(errorText: _erroDoNome, errorMaxLines: 3),
        ),
        const SizedBox(height: AppDimens.spaceSM),
        if (_contas.isNotEmpty || _cartoes.isNotEmpty)
          SeletorDeDestino(
            contas: _contas,
            cartoes: _cartoes,
            valor: _destino,
            opcional: true,
            rotulo: 'Conta ou cartão padrão',
            aoEscolher: (v) {
              setState(() => _destino = v);
              // Fatura e extrato leem o sinal de jeitos diferentes.
              _ler();
            },
          ),
        const SizedBox(height: AppDimens.spaceLG),
        if (_leitura case final l?) _Teste(l),
        const SizedBox(height: AppDimens.spaceLG),
        Recolhida(titulo: 'Opções', children: [
          OpcoesDeFormato(
            formato: _formato,
            usado: _leitura?.formato,
            aoMudar: _mudar,
          ),
          const SizedBox(height: AppDimens.spaceLG),
          _Regras(
            regras: _formato.regras,
            categorias: _categorias,
            aoMudar: (r) => _mudar(_formato.copyWith(regras: r)),
          ),
        ]),
      ];
}

/// "Funcionou em 70 de 70 linhas", ou o que não deu certo.
class _Teste extends StatelessWidget {
  final LeituraCsv l;
  const _Teste(this.l);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Saldo, recusada e texto ignorado ficaram de fora de propósito: não são
    // erro do modelo.
    final erros = {
      for (final m in [MotivoCsv.data, MotivoCsv.valor, MotivoCsv.incompleta])
        if (l.quantas(m) > 0) m: l.quantas(m),
    };
    final lidas = l.linhas.length;
    final total = lidas + erros.values.fold<int>(0, (a, b) => a + b);
    return CartaoCsv(
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lidas == 0
                  ? 'Nenhuma linha foi entendida'
                  : 'Funcionou em ${Fmt.integer(lidas)} de '
                      '${quantos(total, 'linha', 'linhas')}',
              style: AppTypography.bodySemiBold(
                  lidas == 0 ? corDaSaida(cs) : cs.onSurface),
            ),
            for (final MapEntry(:key, :value) in erros.entries)
              AvisoCsv('${quantos(value, 'linha', 'linhas')}: ${key.rotulo}.'),
          ],
        ),
      ),
    );
  }
}

/// "Se a descrição tiver X, é Y".
class _Regras extends StatelessWidget {
  final List<RegraDeCategoria> regras;
  final List<String> categorias;
  final ValueChanged<List<RegraDeCategoria>> aoMudar;
  const _Regras({
    required this.regras,
    required this.categorias,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListaDeTextos(
          rotulo: 'Categoria pela descrição',
          exemplo: 'Ex.: farmácia',
          textos: const [],
          aoMudar: (novo) async {
            if (categorias.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Suas categorias ainda não carregaram.')));
              return;
            }
            final categoria = await escolherNaFolha<String>(
              context,
              titulo: 'Se tiver "${novo.single}", é…',
              opcoes: [for (final c in categorias) (null, c, c, null)],
            );
            if (categoria == null) return;
            aoMudar([
              for (final r in regras)
                if (r.contem != novo.single) r,
              RegraDeCategoria(novo.single, categoria),
            ]);
          },
        ),
        Wrap(
          spacing: AppDimens.spaceSM,
          children: [
            for (final r in regras)
              InputChip(
                label: Text('${r.contem} → ${r.categoria}',
                    style: AppTypography.caption(cs.onSurface)),
                deleteButtonTooltipMessage: 'Tirar',
                onDeleted: () =>
                    aoMudar([for (final x in regras) if (x != r) x]),
              ),
          ],
        ),
      ],
    );
  }
}
