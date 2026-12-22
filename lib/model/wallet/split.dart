// Um lançamento dividido em várias categorias.
//
// A compra do mês no mercado não é só "Mercado": tem a carne, o material de
// limpeza e a ração do cachorro. Quem quer saber quanto gasta com o pet não
// consegue responder isso se a nota inteira foi parar numa categoria só.
//
// A regra que manda aqui é uma: **a soma das partes tem de ser o total**.
// Não é preciosismo de contador. Se sobrar, o lançamento diz que custou 300
// mas só explica 250, e os cinquenta somem do relatório por categoria; se
// passar, o mesmo dinheiro é contado duas vezes. Por isso salvar fica
// bloqueado até fechar, e a tela mostra o quanto falta o tempo todo.
//
// Tudo em CENTAVOS, inteiros. Dividir 100,00 em três partes com double dá
// 33.333…, e três dessas não voltam a 100,00 — a trava nunca liberaria.

import 'package:spendify/model/finance/category.dart';

/// Uma parte do lançamento.
class ParteDaDivisao {
  final Categoria categoria;
  final String subcategoria;
  final int centavos;

  const ParteDaDivisao({
    required this.categoria,
    this.subcategoria = 'Outros',
    this.centavos = 0,
  });

  double get valor => centavos / 100;

  ParteDaDivisao copyWith({
    Categoria? categoria,
    String? subcategoria,
    int? centavos,
  }) =>
      ParteDaDivisao(
        categoria: categoria ?? this.categoria,
        subcategoria: subcategoria ?? this.subcategoria,
        centavos: centavos ?? this.centavos,
      );
}

/// Quanto das partes já foi distribuído.
int distribuido(List<ParteDaDivisao> partes) =>
    partes.fold(0, (s, p) => s + p.centavos);

/// O que falta distribuir. Negativo quer dizer que passou do total.
int restante(int totalEmCentavos, List<ParteDaDivisao> partes) =>
    totalEmCentavos - distribuido(partes);

/// A divisão fecha quando as partes somam exatamente o total.
///
/// Um lançamento de valor zero não fecha: dividir nada em categorias não
/// descreve gasto nenhum, e deixar passar criaria linhas vazias no relatório.
bool divisaoFechada(int totalEmCentavos, List<ParteDaDivisao> partes) =>
    totalEmCentavos > 0 &&
    partes.isNotEmpty &&
    distribuido(partes) == totalEmCentavos;

/// Por que ainda não dá para salvar — ou nulo, se dá.
///
/// A mensagem diz o que fazer, não só o que está errado: "faltam R$ 50,00"
/// é acionável; "divisão inválida" manda o cliente adivinhar.
String? oQueFaltaNaDivisao(int totalEmCentavos, List<ParteDaDivisao> partes) {
  if (totalEmCentavos <= 0) return 'Informe o valor antes de dividir.';
  if (partes.isEmpty) return 'Adicione ao menos uma categoria.';

  final falta = restante(totalEmCentavos, partes);
  if (falta > 0) return 'Faltam ${_emReais(falta)} para fechar.';
  if (falta < 0) return 'Passou ${_emReais(-falta)} do valor.';
  return null;
}

/// A parte que vira a categoria do lançamento quando a divisão é desligada.
///
/// É a primeira da lista, e não a maior: a primeira é a que o cliente
/// escolheu antes de ligar a divisão, então desligar devolve a tela ao
/// estado em que ela estava. Escolher a maior seria o app trocando a
/// categoria dele por conta própria.
ParteDaDivisao? aoDesligarDivisao(List<ParteDaDivisao> partes) =>
    partes.isEmpty ? null : partes.first;

/// Distribui o que falta na parte indicada.
///
/// Serve ao "jogar o resto aqui", que é como a maioria termina a divisão:
/// digita as partes que sabe de cabeça e deixa a última fechar a conta.
List<ParteDaDivisao> fecharNaParte(
  int totalEmCentavos,
  List<ParteDaDivisao> partes,
  int indice,
) {
  if (indice < 0 || indice >= partes.length) return partes;
  final outras = [
    for (var i = 0; i < partes.length; i++)
      if (i != indice) partes[i],
  ];
  final sobra = totalEmCentavos - distribuido(outras);
  return [
    for (var i = 0; i < partes.length; i++)
      if (i == indice)
        partes[i].copyWith(centavos: sobra < 0 ? 0 : sobra)
      else
        partes[i],
  ];
}

String _emReais(int centavos) {
  final reais = centavos ~/ 100;
  final resto = (centavos % 100).toString().padLeft(2, '0');
  return 'R\$ $reais,$resto';
}
