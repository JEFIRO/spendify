// Escolher o ícone de uma categoria.
//
// São mais de cem desenhos, e rolar atrás de um é cansativo — por isso a
// busca fica no topo, pronta para receber o que o cliente escreveria: ele
// digita "gasolina", não "gas pump". O catálogo cuida dos apelidos.
//
// Ao abrir, o diálogo rola até o ícone que já está escolhido. Sem isso, quem
// entra para trocar um ícone encontra o começo do catálogo e perde de vista
// o que tinha — e a seção onde ele mora.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

const _fundoDoDialogo = Color(0xFF424242);
const _cinzaIcone = Color(0xFFE0E0E0);
const _cinzaTexto = Color(0xFFBDBDBD);
const _cabecalho = Color(0xFF4A4A4A);

/// Abre o catálogo. Devolve o nome do ícone escolhido, ou nulo se desistiu.
Future<String?> escolherIcone(
  BuildContext context, {
  required String atual,
  required Color destaque,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoDeIcones(atual: atual, destaque: destaque),
    );

class _DialogoDeIcones extends StatefulWidget {
  final String atual;
  final Color destaque;

  const _DialogoDeIcones({required this.atual, required this.destaque});

  @override
  State<_DialogoDeIcones> createState() => _DialogoDeIconesState();
}

class _DialogoDeIconesState extends State<_DialogoDeIcones> {
  final _busca = TextEditingController();
  final _rolagem = ScrollController();
  late String _escolhido = widget.atual;
  late List<SecaoDeIcones> _secoes = catalogoDeIcones;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _irAteOAtual());
  }

  @override
  void dispose() {
    _busca.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  /// Rola até onde o ícone atual está.
  ///
  /// A conta é por estimativa, não por medição: cada seção ocupa o cabeçalho
  /// mais as linhas de seis ícones que ela tem. Chegar perto basta — o que
  /// não pode é abrir no começo quando o ícone está lá no fim.
  void _irAteOAtual() {
    if (!_rolagem.hasClients) return;
    const alturaDaLinha = 56.0;
    const alturaDoCabecalho = 36.0;
    var y = 0.0;
    for (final secao in _secoes) {
      final indice = secao.icones.indexWhere((i) => i.nome == _escolhido);
      if (indice >= 0) {
        y += alturaDoCabecalho + (indice ~/ 6) * alturaDaLinha;
        final limite = _rolagem.position.maxScrollExtent;
        _rolagem.jumpTo(y.clamp(0, limite));
        return;
      }
      y += alturaDoCabecalho + ((secao.icones.length + 5) ~/ 6) * alturaDaLinha;
    }
  }

  void _buscar(String termo) {
    // A rolagem volta ao topo ANTES da lista encolher.
    //
    // O motivo direto é de leitura: o diálogo abre rolado até o ícone atual,
    // e um resultado de dois ícones não deve aparecer no meio da lista.
    //
    // Havia uma segunda razão, essa não confirmada: digitar nesta busca
    // travou o aparelho uma vez (ANR de 12s, CPU em 100%, sem exceção no
    // log), e um deslocamento além do fim da lista nova era a suspeita. Não
    // consegui reproduzir o travamento em teste, então isto não está provado
    // — se ele voltar, o problema é outro e começa a investigação de novo.
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
    setState(() => _secoes = buscarIcones(termo));
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: _fundoDoDialogo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: SizedBox(
        width: tela.width,
        height: tela.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _busca,
                onChanged: _buscar,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: const InputDecoration(
                  icon: Icon(Icons.search, color: _cinzaTexto),
                  hintText: 'Pesquisar ícones',
                  hintStyle: TextStyle(color: _cinzaTexto),
                  filled: false,
                  border: InputBorder.none,
                ),
              ),
            ),
            Expanded(
              child: _secoes.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum ícone com esse nome.',
                        style: TextStyle(color: _cinzaTexto, fontSize: 15),
                      ),
                    )
                  : CustomScrollView(
                      controller: _rolagem,
                      slivers: [
                        for (final secao in _secoes) ...[
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: _CabecalhoGrudado(secao.titulo),
                          ),
                          SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 6,
                              mainAxisExtent: 56,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (_, i) => _Botao(
                                icone: secao.icones[i],
                                marcado: secao.icones[i].nome == _escolhido,
                                destaque: widget.destaque,
                                aoTocar: () => setState(
                                    () => _escolhido = secao.icones[i].nome),
                              ),
                              childCount: secao.icones.length,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('CANCELAR',
                        style: TextStyle(
                            color: _cinzaIcone,
                            fontSize: 14,
                            letterSpacing: 0.8)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_escolhido),
                    child: const Text('SELECIONAR',
                        style: TextStyle(
                            color: _cinzaIcone,
                            fontSize: 14,
                            letterSpacing: 0.8)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Botao extends StatelessWidget {
  final IconeDoCatalogo icone;
  final bool marcado;
  final Color destaque;
  final VoidCallback aoTocar;

  const _Botao({
    required this.icone,
    required this.marcado,
    required this.destaque,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // O apelido diz o que o desenho é; o nome em inglês não diria.
      label: icone.apelidos.isEmpty ? icone.nome : icone.apelidos.first,
      button: true,
      selected: marcado,
      child: InkResponse(
        onTap: aoTocar,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: PhosphorIcon(
              icone.icone,
              size: 36,
              color: marcado ? destaque : _cinzaIcone,
            ),
          ),
        ),
      ),
    );
  }
}

/// O cabeçalho que fica no topo enquanto a seção dele passa.
///
/// Sem ele, quem rola um catálogo longo perde a noção de onde está: os
/// desenhos todos têm o mesmo peso, e só o título diz que ali começou
/// "Transporte e viagem".
class _CabecalhoGrudado extends SliverPersistentHeaderDelegate {
  final String titulo;

  const _CabecalhoGrudado(this.titulo);

  @override
  double get minExtent => 36;

  @override
  double get maxExtent => 36;

  @override
  Widget build(BuildContext context, double deslocado, bool sobreposto) {
    return Container(
      color: _cabecalho,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        titulo,
        style: const TextStyle(
          color: _cinzaTexto,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_CabecalhoGrudado antigo) => antigo.titulo != titulo;
}
