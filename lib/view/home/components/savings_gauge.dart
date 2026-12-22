// O arco de "Economia mensal".
//
// 270°, aberto embaixo. O trilho é partido em três segmentos arredondados com
// um vão pequeno entre eles, e o progresso corre por cima — recortado pelos
// mesmos vãos, para o arco continuar lendo-se como três pedaços mesmo cheio.
//
// Um CustomPainter em vez de um CircularProgressIndicator: ele não faz arco
// parcial, não faz segmento, e girar um indicador de 360° com máscara custaria
// mais código do que desenhar o arco certo.

import 'dart:math' as math;

import 'package:flutter/material.dart';

class ArcoDeEconomia extends StatelessWidget {
  /// De 0 a 1.
  final double fracao;

  /// Cor do progresso: verde quando economiza, coral quando as despesas
  /// passam das receitas. Quem decide é o card.
  final Color corDoProgresso;

  final Color corDoTrilho;

  /// O que vai no meio do arco.
  final Widget centro;

  final double tamanho;
  final double espessura;

  /// Sobe a cada carga do mês: é o que faz o arco reanimar ao trocar de mês
  /// mesmo quando a fração coincide.
  final int geracao;

  final Duration duracao;

  const ArcoDeEconomia({
    super.key,
    required this.fracao,
    required this.corDoProgresso,
    required this.corDoTrilho,
    required this.centro,
    required this.geracao,
    this.tamanho = 148,
    this.espessura = 12,
    this.duracao = const Duration(milliseconds: 520),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: tamanho,
      child: TweenAnimationBuilder<double>(
        // A chave reinicia o tween na troca de mês; sem ela o arco iria do
        // valor do mês anterior ao novo sem recomeçar, e dois meses de mesma
        // fração não animariam nada.
        key: ValueKey(geracao),
        tween: Tween(begin: 0, end: fracao.clamp(0.0, 1.0)),
        duration: duracao,
        curve: Curves.easeOutCubic,
        builder: (context, valor, _) => CustomPaint(
          painter: _PintorDoArco(
            fracao: valor,
            corDoProgresso: corDoProgresso,
            corDoTrilho: corDoTrilho,
            espessura: espessura,
          ),
          child: Center(
            child: Padding(
              // O conteúdo fica dentro do anel, não por baixo dele.
              padding: EdgeInsets.all(espessura + 10),
              child: centro,
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorDoArco extends CustomPainter {
  final double fracao;
  final Color corDoProgresso;
  final Color corDoTrilho;
  final double espessura;

  _PintorDoArco({
    required this.fracao,
    required this.corDoProgresso,
    required this.corDoTrilho,
    required this.espessura,
  });

  /// Começa embaixo à esquerda e varre 270° no sentido horário, terminando
  /// embaixo à direita. A abertura fica centrada na base.
  static const double _inicio = 3 * math.pi / 4;
  static const double _varredura = 3 * math.pi / 2;

  /// O vão entre segmentos, em radianos (~14°).
  ///
  /// Parece largo no número e não é na tela: a ponta ARREDONDADA de cada
  /// segmento avança meia espessura para fora do arco desenhado, e duas pontas
  /// vizinhas comem (espessura / raio) radianos de vão — com 12 de espessura e
  /// raio ~68, isso é 0,176 sozinho. Um vão de 5° fecharia por completo. Este
  /// deixa uns 4px de respiro de verdade entre os pedaços.
  static const double _vao = 0.24;
  static const int _segmentos = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final raio = (size.shortestSide - espessura) / 2;
    final retangulo = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: raio,
    );

    final trilho = Paint()
      ..color = corDoTrilho
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..strokeCap = StrokeCap.round;

    final progresso = Paint()
      ..color = corDoProgresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..strokeCap = StrokeCap.round;

    // Cada segmento perde metade de um vão em cada ponta interna.
    const porSegmento = (_varredura - _vao * (_segmentos - 1)) / _segmentos;
    final fimDoProgresso = _inicio + _varredura * fracao;

    for (var i = 0; i < _segmentos; i++) {
      final comeco = _inicio + i * (porSegmento + _vao);
      canvas.drawArc(retangulo, comeco, porSegmento, false, trilho);

      // O progresso é recortado segmento a segmento: a parte dele que cai
      // dentro deste pedaço, e nada além. É isso que mantém os vãos visíveis
      // com o arco cheio.
      if (fracao <= 0) continue;
      final fim = math.min(fimDoProgresso, comeco + porSegmento);
      if (fim <= comeco) continue;
      canvas.drawArc(retangulo, comeco, fim - comeco, false, progresso);
    }
  }

  @override
  bool shouldRepaint(_PintorDoArco anterior) =>
      anterior.fracao != fracao ||
      anterior.corDoProgresso != corDoProgresso ||
      anterior.corDoTrilho != corDoTrilho ||
      anterior.espessura != espessura;
}
