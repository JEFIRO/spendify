// A linha de Categoria (e a de Subcategoria) nas telas de lançamento.
//
// É um componente só porque a linha é a mesma em três lugares — receita,
// despesa e conta — e a única diferença entre elas é a cor de destaque. Ter
// três cópias foi o que fez a subcategoria herdar o título "Nova categoria"
// no sheet: o conserto num lugar não chegava nos outros.
//
// A seta e o "+" são alvos de toque separados, com 48px cada. São ações
// diferentes — escolher uma que existe, criar uma que não existe — e um
// toque perto da borda não pode fazer a outra.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/view/shared/color_picker_dialog.dart';

const _cinzaIcone = Color(0xFFB0B0B0);
const _cinzaTexto = Color(0xFF9A9A9A);

class CategoryPickerField extends StatelessWidget {
  /// O rótulo pequeno acima da linha: "Categoria", "Subcategoria".
  final String rotulo;
  final String nome;
  final Color cor;
  final PhosphorIconData icone;

  /// Abre o menu com as que existem. A seta e o corpo da linha chamam isto.
  final VoidCallback aoAbrirMenu;

  /// O "+". Nulo esconde o botão — uma subcategoria sem categoria escolhida
  /// não tem onde nascer.
  final VoidCallback? aoCriar;

  const CategoryPickerField({
    super.key,
    required this.rotulo,
    required this.nome,
    required this.cor,
    required this.icone,
    required this.aoAbrirMenu,
    this.aoCriar,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 2),
          child: Text(rotulo,
              style: const TextStyle(color: _cinzaTexto, fontSize: 12)),
        ),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: aoAbrirMenu,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration:
                            BoxDecoration(color: cor, shape: BoxShape.circle),
                        child: Center(
                          child: PhosphorIcon(icone,
                              size: 19, color: sobreODisco(cor)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          nome,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down,
                          color: _cinzaIcone, size: 26),
                    ],
                  ),
                ),
              ),
            ),
            if (aoCriar != null)
              Semantics(
                label: 'Criar ${rotulo.toLowerCase()}',
                button: true,
                child: IconButton(
                  onPressed: aoCriar,
                  tooltip: 'Nova ${rotulo.toLowerCase()}',
                  icon: const Icon(Icons.add, color: _cinzaIcone, size: 24),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A linha pronta a partir de uma categoria.
class CampoDeCategoria extends StatelessWidget {
  final Categoria? categoria;
  final VoidCallback aoAbrirMenu;
  final VoidCallback aoCriar;

  const CampoDeCategoria({
    super.key,
    required this.categoria,
    required this.aoAbrirMenu,
    required this.aoCriar,
  });

  @override
  Widget build(BuildContext context) {
    final c = categoria;
    return CategoryPickerField(
      rotulo: 'Categoria',
      nome: c?.nome ?? 'Outros',
      cor: c?.cor ?? const Color(0xFF90A4AE),
      icone: c?.icone ?? PhosphorIconsLight.shapes,
      aoAbrirMenu: aoAbrirMenu,
      aoCriar: aoCriar,
    );
  }
}

/// A linha pronta a partir de uma subcategoria, que herda a cor da mãe.
class CampoDeSubcategoria extends StatelessWidget {
  final Categoria? mae;
  final String nome;
  final VoidCallback aoAbrirMenu;
  final VoidCallback aoCriar;

  const CampoDeSubcategoria({
    super.key,
    required this.mae,
    required this.nome,
    required this.aoAbrirMenu,
    required this.aoCriar,
  });

  @override
  Widget build(BuildContext context) {
    final m = mae;
    final sub = m?.subcategorias
        .where((s) => s.nome == nome)
        .cast<Subcategoria?>()
        .firstWhere((_) => true, orElse: () => null);

    return CategoryPickerField(
      rotulo: 'Subcategoria',
      nome: nome,
      cor: m == null ? const Color(0xFF8D7A72) : (sub?.corCom(m) ?? m.cor),
      icone: sub?.icone ?? PhosphorIconsLight.shapes,
      aoAbrirMenu: aoAbrirMenu,
      aoCriar: m == null ? null : aoCriar,
    );
  }
}
