// Seletor de mês/ano em folha inferior: para pular direto, sem clicar a seta
// doze vezes.

import 'package:flutter/material.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';

Future<void> abrirSeletorDeMes(
  BuildContext context,
  SelectedMonthController ctrl,
) {
  // Os textos já seguiam o tema e o fundo não: no claro, sobrava texto escuro
  // sobre folha escura.
  final escuro = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor:
        escuro ? const Color(0xFF141414) : MonthlyPalette.clara.fundo,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _FolhaDeMes(ctrl: ctrl),
  );
}

class _FolhaDeMes extends StatefulWidget {
  final SelectedMonthController ctrl;
  const _FolhaDeMes({required this.ctrl});

  @override
  State<_FolhaDeMes> createState() => _FolhaDeMesState();
}

class _FolhaDeMesState extends State<_FolhaDeMes> {
  late int ano = widget.ctrl.mesSelecionado.value.year;

  int get anoMin => widget.ctrl.primeiroMes.year;
  int get anoMax => widget.ctrl.ultimoMes.year;

  /// Um mês só é escolhível se estiver dentro dos limites de navegação — o
  /// mesmo contrato das setas, para o seletor não furar o limite.
  bool _habilitado(int mes) {
    final alvo = DateTime(ano, mes);
    return !alvo.isBefore(widget.ctrl.primeiroMes) &&
        !alvo.isAfter(widget.ctrl.ultimoMes);
  }

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    final selecionado = widget.ctrl.mesSelecionado.value;
    final escuro = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: escuro ? const Color(0xFF3A3A3A) : pal.linhaBase,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 20),
            // Seletor de ano
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SetaDeAno(
                  icone: Icons.chevron_left,
                  ativa: ano > anoMin,
                  onTap: () => setState(() => ano--),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text('$ano',
                      style: MonthlyTokens.mes(pal.textoPrimario)),
                ),
                _SetaDeAno(
                  icone: Icons.chevron_right,
                  ativa: ano < anoMax,
                  onTap: () => setState(() => ano++),
                ),
              ],
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 12,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.4,
              ),
              itemBuilder: (_, i) {
                final mes = i + 1;
                final ativo = _habilitado(mes);
                final atual =
                    selecionado.year == ano && selecionado.month == mes;

                return _BotaoDeMes(
                  texto: MonthlyFmt.nomeDoMes(DateTime(ano, mes)),
                  ativo: ativo,
                  selecionado: atual,
                  onTap: () {
                    widget.ctrl.irPara(DateTime(ano, mes));
                    Navigator.of(context).pop();
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BotaoDeMes extends StatelessWidget {
  final String texto;
  final bool ativo;
  final bool selecionado;
  final VoidCallback onTap;

  const _BotaoDeMes({
    required this.texto,
    required this.ativo,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    final corTexto = !ativo
        ? pal.textoTerciario.withValues(alpha: 0.6)
        : selecionado
            ? pal.textoPrimario
            : pal.textoSecundario;

    return Material(
      color: selecionado ? pal.destaque : pal.pilula,
      borderRadius: BorderRadius.circular(MonthlyTokens.raioPilula),
      child: InkWell(
        onTap: ativo ? onTap : null,
        borderRadius: BorderRadius.circular(MonthlyTokens.raioPilula),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MonthlyTokens.raioPilula),
            border: Border.all(
              color: selecionado ? pal.coral : Colors.transparent,
              width: 1,
            ),
          ),
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MonthlyTokens.rotuloDestaque(corTexto),
          ),
        ),
      ),
    );
  }
}

class _SetaDeAno extends StatelessWidget {
  final IconData icone;
  final bool ativa;
  final VoidCallback onTap;

  const _SetaDeAno({
    required this.icone,
    required this.ativa,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return InkWell(
      onTap: ativa ? onTap : null,
      customBorder: const CircleBorder(),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Opacity(
          opacity: ativa ? 1 : 0.28,
          child: Icon(icone, size: 22, color: pal.textoSecundario),
        ),
      ),
    );
  }
}
