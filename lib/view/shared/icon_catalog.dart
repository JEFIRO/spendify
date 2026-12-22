// O catálogo de ícones que o cliente pode escolher para uma categoria.
//
// Duas coisas moram aqui, e nenhuma delas por acaso.
//
// A primeira é o NOME. Uma categoria guarda 'fork_knife', nunca o codepoint
// 0xe4a6. Codepoint é endereço dentro de uma fonte, e muda quando o pacote de
// ícones é atualizado: no dia seguinte "Alimentação" apareceria com um
// guarda-chuva. O nome não muda, e um nome que suma do catálogo cai no ícone
// padrão em vez de desenhar lixo.
//
// A segunda são os APELIDOS. O cliente procura em português e escreve do
// jeito que fala: digita "mercado" e espera o carrinho, digita "gasolina" e
// espera a bomba. O nome do ícone é inglês, então quem não tiver apelido só
// seria encontrado por quem adivinhasse a palavra em inglês.

import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Um ícone do catálogo: o nome que fica guardado, o desenho e como achá-lo.
class IconeDoCatalogo {
  /// Identificador estável, em snake_case. É isto que vai para o banco.
  final String nome;
  final PhosphorIconData icone;

  /// Palavras pelas quais o cliente procura, em português.
  final List<String> apelidos;

  const IconeDoCatalogo(this.nome, this.icone, this.apelidos);
}

/// Uma seção do seletor, com o cabeçalho que fica grudado no topo.
class SecaoDeIcones {
  final String titulo;
  final List<IconeDoCatalogo> icones;

  const SecaoDeIcones(this.titulo, this.icones);
}

/// O ícone de quem ainda não escolheu nenhum.
const iconePadrao = 'shapes';

const catalogoDeIcones = <SecaoDeIcones>[
  SecaoDeIcones('Caracteres e símbolos', [
    IconeDoCatalogo('shapes', PhosphorIconsLight.shapes, ['formas', 'geral']),
    IconeDoCatalogo('circle', PhosphorIconsLight.circle, ['círculo', 'bola']),
    IconeDoCatalogo('square', PhosphorIconsLight.square, ['quadrado']),
    IconeDoCatalogo('triangle', PhosphorIconsLight.triangle, ['triângulo']),
    IconeDoCatalogo('diamond', PhosphorIconsLight.diamond, ['losango']),
    IconeDoCatalogo('star', PhosphorIconsLight.star, ['estrela', 'favorito']),
    IconeDoCatalogo(
        'hash', PhosphorIconsLight.hash, ['cerquilha', 'jogo da velha']),
    IconeDoCatalogo(
        'question', PhosphorIconsLight.question, ['interrogação', 'dúvida']),
    IconeDoCatalogo(
        'recycle', PhosphorIconsLight.recycle, ['reciclar', 'reciclagem']),
    IconeDoCatalogo(
        'arrow_right', PhosphorIconsLight.arrowRight, ['seta', 'direita']),
    IconeDoCatalogo('arrows_left_right', PhosphorIconsLight.arrowsLeftRight,
        ['setas', 'troca']),
    IconeDoCatalogo('code', PhosphorIconsLight.code, ['código', 'programação']),
    IconeDoCatalogo('table', PhosphorIconsLight.table, ['tabela', 'planilha']),
    IconeDoCatalogo('tag', PhosphorIconsLight.tag, ['etiqueta', 'marcador']),
    IconeDoCatalogo(
        'dots_three', PhosphorIconsLight.dotsThree, ['outros', 'reticências']),
  ]),
  SecaoDeIcones('Computação', [
    IconeDoCatalogo('file', PhosphorIconsLight.file, ['arquivo', 'documento']),
    IconeDoCatalogo('folder', PhosphorIconsLight.folder, ['pasta']),
    IconeDoCatalogo(
        'file_code', PhosphorIconsLight.fileCode, ['arquivo de código']),
    IconeDoCatalogo('brackets_curly', PhosphorIconsLight.bracketsCurly,
        ['chaves', 'código']),
    IconeDoCatalogo(
        'terminal', PhosphorIconsLight.terminal, ['terminal', 'console']),
    IconeDoCatalogo('cursor', PhosphorIconsLight.cursor, ['cursor', 'mouse']),
    IconeDoCatalogo('link', PhosphorIconsLight.link, ['link', 'ligação']),
    IconeDoCatalogo(
        'desktop', PhosphorIconsLight.desktop, ['computador', 'pc']),
    IconeDoCatalogo('device_mobile', PhosphorIconsLight.deviceMobile,
        ['celular', 'telefone']),
    IconeDoCatalogo(
        'wifi_high', PhosphorIconsLight.wifiHigh, ['wifi', 'internet']),
    IconeDoCatalogo('cloud', PhosphorIconsLight.cloud, ['nuvem', 'assinatura']),
    IconeDoCatalogo(
        'database', PhosphorIconsLight.database, ['banco de dados']),
  ]),
  SecaoDeIcones('Família e pessoas', [
    IconeDoCatalogo('user', PhosphorIconsLight.user, ['pessoa', 'eu']),
    IconeDoCatalogo(
        'users', PhosphorIconsLight.users, ['pessoas', 'família', 'casal']),
    IconeDoCatalogo(
        'users_three', PhosphorIconsLight.usersThree, ['família', 'grupo']),
    IconeDoCatalogo(
        'baby', PhosphorIconsLight.baby, ['bebê', 'filho', 'criança']),
    IconeDoCatalogo('person_simple', PhosphorIconsLight.personSimple,
        ['pessoa', 'caminhada']),
    IconeDoCatalogo(
        'heart', PhosphorIconsLight.heart, ['coração', 'amor', 'namoro']),
    IconeDoCatalogo(
        'hand_heart', PhosphorIconsLight.handHeart, ['doação', 'caridade']),
    IconeDoCatalogo('graduation_cap', PhosphorIconsLight.graduationCap,
        ['educação', 'faculdade', 'escola']),
    IconeDoCatalogo('dog', PhosphorIconsLight.dog, ['cachorro', 'pet', 'cão']),
    IconeDoCatalogo('cat', PhosphorIconsLight.cat, ['gato', 'pet']),
    IconeDoCatalogo(
        'paw_print', PhosphorIconsLight.pawPrint, ['pata', 'pet', 'ração']),
  ]),
  SecaoDeIcones('Casa e vida', [
    IconeDoCatalogo(
        'house', PhosphorIconsLight.house, ['casa', 'aluguel', 'lar']),
    IconeDoCatalogo('bed', PhosphorIconsLight.bed, ['cama', 'quarto', 'hotel']),
    IconeDoCatalogo('door', PhosphorIconsLight.door, ['porta']),
    IconeDoCatalogo(
        'gift', PhosphorIconsLight.gift, ['presente', 'aniversário']),
    IconeDoCatalogo(
        'eyeglasses', PhosphorIconsLight.eyeglasses, ['óculos', 'vista']),
    IconeDoCatalogo(
        'coat_hanger', PhosphorIconsLight.coatHanger, ['cabide', 'roupa']),
    IconeDoCatalogo('t_shirt', PhosphorIconsLight.tShirt,
        ['camiseta', 'roupa', 'vestuário']),
    IconeDoCatalogo(
        'sneaker', PhosphorIconsLight.sneaker, ['tênis', 'calçado', 'sapato']),
    IconeDoCatalogo('heartbeat', PhosphorIconsLight.heartbeat,
        ['batimento', 'saúde', 'plano']),
    IconeDoCatalogo('first_aid', PhosphorIconsLight.firstAid,
        ['primeiros socorros', 'saúde', 'remédio']),
    IconeDoCatalogo(
        'pill', PhosphorIconsLight.pill, ['remédio', 'farmácia', 'comprimido']),
    IconeDoCatalogo(
        'stethoscope', PhosphorIconsLight.stethoscope, ['médico', 'consulta']),
    IconeDoCatalogo('tooth', PhosphorIconsLight.tooth, ['dente', 'dentista']),
    IconeDoCatalogo(
        'fan', PhosphorIconsLight.fan, ['ventilador', 'ar-condicionado']),
    IconeDoCatalogo('washing_machine', PhosphorIconsLight.washingMachine,
        ['máquina de lavar', 'lavanderia']),
    IconeDoCatalogo('key', PhosphorIconsLight.key, ['chave', 'chaves']),
    IconeDoCatalogo(
        'lightbulb', PhosphorIconsLight.lightbulb, ['lâmpada', 'ideia', 'luz']),
    IconeDoCatalogo(
        'lightning', PhosphorIconsLight.lightning, ['energia', 'luz', 'conta']),
    IconeDoCatalogo('drop', PhosphorIconsLight.drop, ['água', 'gota', 'conta']),
    IconeDoCatalogo(
        'broom', PhosphorIconsLight.broom, ['limpeza', 'faxina', 'vassoura']),
    IconeDoCatalogo('plant', PhosphorIconsLight.plant, ['planta', 'jardim']),
    IconeDoCatalogo('toolbox', PhosphorIconsLight.toolbox,
        ['ferramentas', 'reforma', 'manutenção']),
    IconeDoCatalogo(
        'wrench', PhosphorIconsLight.wrench, ['chave inglesa', 'conserto']),
    IconeDoCatalogo('hammer', PhosphorIconsLight.hammer, ['martelo', 'obra']),
    IconeDoCatalogo('scissors', PhosphorIconsLight.scissors,
        ['tesoura', 'cabelo', 'salão']),
    IconeDoCatalogo(
        'umbrella', PhosphorIconsLight.umbrella, ['guarda-chuva', 'seguro']),
  ]),
  SecaoDeIcones('Comida e bebida', [
    IconeDoCatalogo('fork_knife', PhosphorIconsLight.forkKnife,
        ['comida', 'restaurante', 'almoço', 'alimentação']),
    IconeDoCatalogo('shopping_cart', PhosphorIconsLight.shoppingCart,
        ['mercado', 'compras', 'supermercado']),
    IconeDoCatalogo(
        'basket', PhosphorIconsLight.basket, ['cesta', 'feira', 'compras']),
    IconeDoCatalogo('pizza', PhosphorIconsLight.pizza, ['pizza', 'delivery']),
    IconeDoCatalogo('hamburger', PhosphorIconsLight.hamburger,
        ['lanche', 'hambúrguer', 'fast food']),
    IconeDoCatalogo('coffee', PhosphorIconsLight.coffee, ['café', 'padaria']),
    IconeDoCatalogo(
        'beer_bottle', PhosphorIconsLight.beerBottle, ['cerveja', 'bar']),
    IconeDoCatalogo('wine', PhosphorIconsLight.wine, ['vinho', 'bebida']),
    IconeDoCatalogo('cake', PhosphorIconsLight.cake, ['bolo', 'festa', 'doce']),
    IconeDoCatalogo('bag', PhosphorIconsLight.bag, ['sacola', 'compras']),
  ]),
  SecaoDeIcones('Lazer', [
    IconeDoCatalogo('game_controller', PhosphorIconsLight.gameController,
        ['videogame', 'jogo', 'controle']),
    IconeDoCatalogo(
        'cards', PhosphorIconsLight.cards, ['cartas', 'baralho', 'jogo']),
    IconeDoCatalogo('drone', PhosphorIconsLight.drone, ['drone']),
    IconeDoCatalogo(
        'lifebuoy', PhosphorIconsLight.lifebuoy, ['boia', 'piscina', 'praia']),
    IconeDoCatalogo(
        'mask_happy', PhosphorIconsLight.maskHappy, ['máscara', 'teatro']),
    IconeDoCatalogo('mountains', PhosphorIconsLight.mountains,
        ['montanha', 'trilha', 'natureza']),
    IconeDoCatalogo('newspaper', PhosphorIconsLight.newspaper,
        ['jornal', 'notícia', 'assinatura']),
    IconeDoCatalogo(
        'boat', PhosphorIconsLight.boat, ['barco', 'remo', 'passeio']),
    IconeDoCatalogo('puzzle_piece', PhosphorIconsLight.puzzlePiece,
        ['quebra-cabeça', 'hobby']),
    IconeDoCatalogo(
        'tent', PhosphorIconsLight.tent, ['barraca', 'camping', 'acampamento']),
    IconeDoCatalogo(
        'ticket', PhosphorIconsLight.ticket, ['ingresso', 'show', 'cinema']),
    IconeDoCatalogo(
        'snowflake', PhosphorIconsLight.snowflake, ['neve', 'frio', 'inverno']),
    IconeDoCatalogo(
        'film_slate', PhosphorIconsLight.filmSlate, ['cinema', 'filme']),
    IconeDoCatalogo('music_notes', PhosphorIconsLight.musicNotes,
        ['música', 'show', 'streaming']),
    IconeDoCatalogo('television', PhosphorIconsLight.television,
        ['tv', 'streaming', 'televisão']),
    IconeDoCatalogo('camera', PhosphorIconsLight.camera, ['câmera', 'foto']),
    IconeDoCatalogo('barbell', PhosphorIconsLight.barbell,
        ['academia', 'musculação', 'treino']),
    IconeDoCatalogo('church', PhosphorIconsLight.church, ['igreja', 'dízimo']),
    IconeDoCatalogo('book_open', PhosphorIconsLight.bookOpen,
        ['livro', 'leitura', 'curso']),
    IconeDoCatalogo('paint_brush', PhosphorIconsLight.paintBrush,
        ['pintura', 'arte', 'hobby']),
  ]),
  SecaoDeIcones('Transporte e viagem', [
    IconeDoCatalogo('car', PhosphorIconsLight.car, ['carro', 'automóvel']),
    IconeDoCatalogo(
        'taxi', PhosphorIconsLight.taxi, ['táxi', 'aplicativo', 'uber']),
    IconeDoCatalogo('bus', PhosphorIconsLight.bus, ['ônibus', 'transporte']),
    IconeDoCatalogo('train', PhosphorIconsLight.train, ['trem', 'metrô']),
    IconeDoCatalogo(
        'bicycle', PhosphorIconsLight.bicycle, ['bicicleta', 'bike']),
    IconeDoCatalogo(
        'motorcycle', PhosphorIconsLight.motorcycle, ['moto', 'motocicleta']),
    IconeDoCatalogo('airplane', PhosphorIconsLight.airplane,
        ['avião', 'viagem', 'passagem']),
    IconeDoCatalogo('gas_pump', PhosphorIconsLight.gasPump,
        ['gasolina', 'combustível', 'posto']),
    IconeDoCatalogo('engine', PhosphorIconsLight.engine, ['motor', 'mecânico']),
    IconeDoCatalogo('battery_charging', PhosphorIconsLight.batteryCharging,
        ['carregamento', 'elétrico']),
    IconeDoCatalogo('oil_can', PhosphorIconsLight.drop,
        ['óleo', 'troca de óleo', 'lubrificante']),
    IconeDoCatalogo(
        'map_pin', PhosphorIconsLight.mapPin, ['local', 'mapa', 'endereço']),
    IconeDoCatalogo(
        'suitcase', PhosphorIconsLight.suitcase, ['mala', 'viagem', 'bagagem']),
    IconeDoCatalogo(
        'globe', PhosphorIconsLight.globe, ['mundo', 'exterior', 'viagem']),
  ]),
  SecaoDeIcones('Dinheiro e trabalho', [
    IconeDoCatalogo('wallet', PhosphorIconsLight.wallet,
        ['carteira', 'salário', 'dinheiro']),
    IconeDoCatalogo('bank', PhosphorIconsLight.bank, ['banco', 'conta']),
    IconeDoCatalogo(
        'credit_card', PhosphorIconsLight.creditCard, ['cartão', 'crédito']),
    IconeDoCatalogo(
        'coins', PhosphorIconsLight.coins, ['moedas', 'dinheiro', 'troco']),
    IconeDoCatalogo('piggy_bank', PhosphorIconsLight.piggyBank,
        ['cofrinho', 'poupança', 'reserva']),
    IconeDoCatalogo('hand_coins', PhosphorIconsLight.handCoins,
        ['pagamento', 'recebimento']),
    IconeDoCatalogo('receipt', PhosphorIconsLight.receipt,
        ['recibo', 'nota', 'assinatura']),
    IconeDoCatalogo('trend_up', PhosphorIconsLight.trendUp,
        ['investimento', 'alta', 'rendimento']),
    IconeDoCatalogo(
        'trend_down', PhosphorIconsLight.trendDown, ['queda', 'prejuízo']),
    IconeDoCatalogo('briefcase', PhosphorIconsLight.briefcase,
        ['trabalho', 'maleta', 'emprego']),
    IconeDoCatalogo('buildings', PhosphorIconsLight.buildings,
        ['empresa', 'prédio', 'escritório']),
    IconeDoCatalogo('arrow_u_down_left', PhosphorIconsLight.arrowUDownLeft,
        ['reembolso', 'estorno', 'devolução']),
    IconeDoCatalogo('scales', PhosphorIconsLight.scales,
        ['imposto', 'justiça', 'advogado']),
    IconeDoCatalogo(
        'percent', PhosphorIconsLight.percent, ['juros', 'desconto', 'taxa']),
  ]),
];

/// Todos os ícones, achatados, na ordem em que aparecem.
final todosOsIcones = <IconeDoCatalogo>[
  for (final s in catalogoDeIcones) ...s.icones,
];

final Map<String, IconeDoCatalogo> _porNome = {
  for (final i in todosOsIcones) i.nome: i,
};

/// O desenho de um nome guardado.
///
/// Um nome que não existe mais no catálogo cai no padrão: é melhor a
/// categoria aparecer com o ícone genérico do que a tela quebrar por causa
/// de um ícone que saiu do pacote.
PhosphorIconData iconePeloNome(String? nome) =>
    _porNome[nome]?.icone ?? _porNome[iconePadrao]!.icone;

/// Se o catálogo conhece este nome. Quem lê um nome do banco usa isto para
/// cair no próprio padrão em vez de no `shapes` genérico.
bool temIcone(String? nome) => nome != null && _porNome.containsKey(nome);

/// Tira acento e caixa, para "educação" encontrar "educacao".
String semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().runes) {
    final ch = String.fromCharCode(c);
    final i = de.indexOf(ch);
    b.write(i >= 0 ? para[i] : ch);
  }
  return b.toString();
}

/// Filtra o catálogo pela busca, mantendo as seções que sobraram.
///
/// A busca olha o nome e os apelidos; uma busca vazia devolve tudo, para o
/// diálogo abrir mostrando o catálogo inteiro em vez de um vazio.
List<SecaoDeIcones> buscarIcones(String termo) {
  final t = semAcento(termo.trim());
  if (t.isEmpty) return catalogoDeIcones;

  final achados = <SecaoDeIcones>[];
  for (final secao in catalogoDeIcones) {
    final icones = secao.icones.where((i) {
      if (semAcento(i.nome).replaceAll('_', ' ').contains(t)) return true;
      return i.apelidos.any((a) => semAcento(a).contains(t));
    }).toList();
    if (icones.isNotEmpty) achados.add(SecaoDeIcones(secao.titulo, icones));
  }
  return achados;
}
