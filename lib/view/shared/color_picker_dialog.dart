// Escolher a cor de uma categoria.
//
// A grade vem primeiro porque é como quase todo mundo escolhe: bate o olho e
// aponta. O ajuste fino fica embaixo, fechado, para quem quer exatamente o
// tom da marca do cartão ou da planilha antiga — e sem ele a única saída
// seria "nenhuma dessas serve".

import 'package:flutter/material.dart';

const _fundoDoDialogo = Color(0xFF161616);
const _cinzaTexto = Color(0xFF9A9A9A);
const _linha = Color(0x14FFFFFF);

/// A paleta que a grade oferece.
///
/// São os tons médios do Material: claros o bastante para contrastar com o
/// fundo escuro do app e distintos entre si quando viram discos de 40px numa
/// lista — dois verdes quase iguais não ajudariam ninguém a reconhecer uma
/// categoria de relance.
const paletaDeCategorias = <Color>[
  Color(0xFFE57373),
  Color(0xFFF06292),
  Color(0xFFBA68C8),
  Color(0xFF9575CD),
  Color(0xFF7986CB),
  Color(0xFF64B5F6),
  Color(0xFF4FC3F7),
  Color(0xFF4DD0E1),
  Color(0xFF4DB6AC),
  Color(0xFF81C784),
  Color(0xFFAED581),
  Color(0xFFDCE775),
  Color(0xFFFFF176),
  Color(0xFFFFD54F),
  Color(0xFFFFB74D),
  Color(0xFFFF8A65),
  Color(0xFFA1887F),
  Color(0xFF90A4AE),
  Color(0xFFE0E0E0),
  Color(0xFFB39DDB),
];

/// A cor com que uma categoria nova nasce.
const corPadraoDeCategoria = Color(0xFF4DD0E1);

/// A cor do ícone desenhado por cima de um disco desta cor.
///
/// A paleta é toda de tons médios claros, mas o "Ajustar o tom" desce a
/// claridade até 0.15 — e um ícone quase preto sobre um disco quase preto
/// some. O contraste é calculado, não escolhido no olho.
Color sobreODisco(Color fundo) =>
    ThemeData.estimateBrightnessForColor(fundo) == Brightness.dark
        ? const Color(0xFFF5F5F5)
        : const Color(0xFF1A1A1A);

/// Abre a grade de cores. Devolve a escolhida, ou nulo se desistiu.
///
/// O cartão usa a mesma grade com outro [titulo], outra [paleta] e, por morar
/// numa tela clara, o [esquema] do tema.
Future<Color?> escolherCor(
  BuildContext context, {
  required Color atual,
  required Color destaque,
  String titulo = 'Cor da categoria',
  List<Color> paleta = paletaDeCategorias,
  ColorScheme? esquema,
}) =>
    showDialog<Color>(
      context: context,
      builder: (_) => _DialogoDeCores(
        atual: atual,
        destaque: destaque,
        titulo: titulo,
        paleta: paleta,
        esquema: esquema,
      ),
    );

class _DialogoDeCores extends StatefulWidget {
  final Color atual;
  final Color destaque;
  final String titulo;
  final List<Color> paleta;
  final ColorScheme? esquema;

  const _DialogoDeCores({
    required this.atual,
    required this.destaque,
    required this.titulo,
    required this.paleta,
    required this.esquema,
  });

  @override
  State<_DialogoDeCores> createState() => _DialogoDeCoresState();
}

class _DialogoDeCoresState extends State<_DialogoDeCores> {
  late Color _cor = widget.atual;
  late HSVColor _hsv = HSVColor.fromColor(widget.atual);
  bool _afinando = false;

  void _daGrade(Color c) => setState(() {
        _cor = c;
        _hsv = HSVColor.fromColor(c);
      });

  void _doAjuste(HSVColor h) => setState(() {
        _hsv = h;
        _cor = h.toColor();
      });

  @override
  Widget build(BuildContext context) {
    final cs = widget.esquema;
    final corDoTexto = cs?.onSurface ?? Colors.white;
    final corDoRotulo = cs?.onSurfaceVariant ?? _cinzaTexto;
    final corDaLinha = cs?.outlineVariant ?? _linha;

    return AlertDialog(
      backgroundColor: cs?.surfaceContainerLow ?? _fundoDoDialogo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.titulo,
                      style: TextStyle(color: corDoTexto, fontSize: 18)),
                ),
                // A amostra fica no cabeçalho para a escolha ser vista sem
                // procurar qual disco está marcado lá embaixo.
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _cor,
                    shape: BoxShape.circle,
                    border: Border.all(color: corDaLinha),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in widget.paleta)
                  _Amostra(
                    cor: c,
                    marcada: c.toARGB32() == _cor.toARGB32(),
                    corDaBorda: corDaLinha,
                    corDaMarca: cs?.onSurface,
                    aoTocar: () => _daGrade(c),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => setState(() => _afinando = !_afinando),
              icon: Icon(_afinando ? Icons.expand_less : Icons.tune,
                  size: 18, color: corDoRotulo),
              label: Text('Ajustar o tom',
                  style: TextStyle(color: corDoRotulo, fontSize: 14)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
            ),
            if (_afinando) ...[
              _Faixa(
                rotulo: 'Matiz',
                valor: _hsv.hue,
                maximo: 360,
                // A própria faixa mostra as cores que ela percorre: é mais
                // rápido mirar o verde do que arrastar até achá-lo.
                gradiente: const [
                  Color(0xFFFF0000),
                  Color(0xFFFFFF00),
                  Color(0xFF00FF00),
                  Color(0xFF00FFFF),
                  Color(0xFF0000FF),
                  Color(0xFFFF00FF),
                  Color(0xFFFF0000),
                ],
                destaque: widget.destaque,
                corDoRotulo: corDoRotulo,
                aoMudar: (v) => _doAjuste(_hsv.withHue(v)),
              ),
              _Faixa(
                rotulo: 'Claridade',
                valor: _hsv.value,
                maximo: 1,
                gradiente: [Colors.black, _hsv.withValue(1).toColor()],
                destaque: widget.destaque,
                corDoRotulo: corDoRotulo,
                aoMudar: (v) => _doAjuste(_hsv.withValue(v.clamp(0.15, 1.0))),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: corDoRotulo)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_cor),
          child:
              Text('Usar esta cor', style: TextStyle(color: widget.destaque)),
        ),
      ],
    );
  }
}

class _Amostra extends StatelessWidget {
  final Color cor;
  final bool marcada;
  final VoidCallback aoTocar;
  final Color corDaBorda;

  /// O anel da cor marcada. Nulo é o branco da versão escura.
  final Color? corDaMarca;

  const _Amostra({
    required this.cor,
    required this.marcada,
    required this.aoTocar,
    required this.corDaBorda,
    this.corDaMarca,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: marcada,
      button: true,
      child: InkResponse(
        onTap: aoTocar,
        radius: 26,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cor,
            shape: BoxShape.circle,
            border: marcada
                ? Border.all(color: corDaMarca ?? Colors.white, width: 2.5)
                : Border.all(color: corDaBorda),
          ),
          // Na paleta das categorias o visto é escuro porque ela é toda clara;
          // um visto branco sumiria no amarelo e no cinza-claro. A dos cartões
          // tem preto e roxo, e aí o contraste é calculado.
          child: marcada
              ? Icon(
                  Icons.check,
                  size: 20,
                  color: corDaMarca == null
                      ? const Color(0xFF0A0A0A)
                      : sobreODisco(cor),
                )
              : null,
        ),
      ),
    );
  }
}

class _Faixa extends StatelessWidget {
  final String rotulo;
  final double valor;
  final double maximo;
  final List<Color> gradiente;
  final Color destaque;
  final Color corDoRotulo;
  final ValueChanged<double> aoMudar;

  const _Faixa({
    required this.rotulo,
    required this.valor,
    required this.maximo,
    required this.gradiente,
    required this.destaque,
    required this.corDoRotulo,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: TextStyle(color: corDoRotulo, fontSize: 12)),
          SizedBox(
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(colors: gradiente),
                  ),
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 8,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    thumbColor: Colors.white,
                    overlayColor: destaque.withValues(alpha: 0.2),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 9),
                  ),
                  child: Slider(
                    value: valor.clamp(0, maximo),
                    max: maximo,
                    onChanged: aoMudar,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
