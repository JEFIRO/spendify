// As categorias com que um cliente começa.
//
// São exatamente as que o app já mostrava quando elas eram constantes: quem
// já usa o Spendify não pode abrir a tela e encontrar outra lista, nem ver
// "Alimentação" mudar de cor da noite para o dia. A lista fixa sai do código
// e entra aqui só como ponto de partida; depois da semeadura cada cliente
// segue com as suas.
//
// "Outros" vem primeiro de propósito. É o destino de quem não quer escolher,
// e deixá-lo no fim obrigaria a rolar a lista inteira para não categorizar
// nada — justo o caminho que precisa ser o mais curto.

import 'package:spendify/config/app_color.dart';
import 'package:spendify/model/finance/category.dart';

/// Uma linha da semente: nome, ícone, subcategorias.
typedef _Semente = (String, String, List<String>);

const _despesas = <_Semente>[
  ('Outros', 'tag', ['Outros']),
  (
    'Alimentação',
    'fork_knife',
    ['Restaurante', 'Delivery', 'Lanche', 'Outros']
  ),
  ('Mercado', 'shopping_cart', ['Supermercado', 'Feira', 'Açougue', 'Outros']),
  ('Transporte', 'bus', ['Aplicativo', 'Ônibus', 'Combustível', 'Outros']),
  ('Carro', 'car', ['Combustível', 'Manutenção', 'Seguro', 'IPVA', 'Outros']),
  ('Compras', 'bag', ['Roupas', 'Casa', 'Eletrônicos', 'Outros']),
  (
    'Contas',
    'lightning',
    ['Luz', 'Água', 'Internet', 'Telefone', 'Aluguel', 'Outros']
  ),
  ('Saúde', 'pill', ['Farmácia', 'Consulta', 'Plano', 'Exames', 'Outros']),
  ('Lazer', 'film_slate', ['Cinema', 'Bar', 'Streaming', 'Outros']),
  ('Viagem', 'airplane', ['Passagem', 'Hospedagem', 'Passeio', 'Outros']),
  ('Investimentos', 'trend_up', ['Aporte', 'Outros']),
  (
    'Educação',
    'graduation_cap',
    ['Curso', 'Material', 'Mensalidade', 'Outros']
  ),
  ('Assinaturas', 'receipt', ['Streaming', 'Software', 'Outros']),
  ('Presentes', 'gift', ['Outros']),
];

/// As de receita nasceram junto com a tela de receita e nunca tiveram cor
/// pela função de despesa — por isso a cor delas vem escrita aqui.
const _receitas = <(String, String, int, List<String>)>[
  ('Outros', 'dots_three', 0xFF90A4AE, ['Outros']),
  (
    'Salário',
    'wallet',
    0xFF81C995,
    ['Mensal', '13º', 'Férias', 'Adiantamento', 'Outros']
  ),
  (
    'Pagamentos',
    'hand_coins',
    0xFF4DB6AC,
    ['Cliente', 'Freelance', 'Comissão', 'Outros']
  ),
  (
    'Investimentos',
    'trend_up',
    0xFF64B5F6,
    ['Rendimento', 'Dividendos', 'Resgate', 'Outros']
  ),
  ('Aluguéis', 'house', 0xFFBA9BE8, ['Imóvel', 'Equipamento', 'Outros']),
  (
    'Reembolsos',
    'arrow_u_down_left',
    0xFFFFB74D,
    ['Despesa adiantada', 'Estorno', 'Outros']
  ),
  ('Presentes', 'gift', 0xFFF06292, ['Outros']),
  ('Vendas', 'tag', 0xFF9FA8DA, ['Produto', 'Usado', 'Outros']),
];

/// A semente de um tipo, já com a ordem e as subcategorias.
///
/// A cor das despesas sai de `AppColor.categoryColor`, a mesma função que as
/// pintava quando eram constantes: é o que faz a lista continuar com a cara
/// de antes para quem já usava o app.
List<Categoria> categoriasIniciais(TipoDeCategoria tipo) {
  if (tipo == TipoDeCategoria.receita) {
    return [
      for (final (i, s) in _receitas.indexed)
        Categoria(
          nome: s.$1,
          iconeNome: s.$2,
          corValor: s.$3,
          tipo: tipo,
          ordem: i,
          subcategorias: [
            for (final n in s.$4) Subcategoria(categoriaId: '', nome: n),
          ],
        ),
    ];
  }
  return [
    for (final (i, s) in _despesas.indexed)
      Categoria(
        nome: s.$1,
        iconeNome: s.$2,
        corValor: AppColor.categoryColor(s.$1).toARGB32(),
        tipo: tipo,
        ordem: i,
        subcategorias: [
          for (final n in s.$3) Subcategoria(categoriaId: '', nome: n),
        ],
      ),
  ];
}
