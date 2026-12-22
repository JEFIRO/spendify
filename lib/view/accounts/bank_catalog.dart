// O catálogo de instituições do Seletor de Imagem.
//
// Os logos são SVG, em `assets/banks/`: do repositório Tgentil/Bancos-em-SVG,
// que o cliente indicou, e dos arquivos que as próprias instituições publicam.
// São marcas de terceiros usadas só para identificar a conta do próprio
// usuário, e nada é baixado em tempo de execução.
//
// Só entra no catálogo quem tem logo. Conta de outra instituição, ou sem
// imagem nenhuma, fica com as iniciais sobre um disco de cor estável.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:spendify/model/finance/account.dart';

@immutable
class BankBrand {
  final String id;
  final String nome;

  /// Logo colorido, desenhado sobre disco branco por ter sido feito para
  /// fundo claro. É a última escolha.
  final String? assetPath;

  /// A marca com o fundo dela — o roxo do Nubank, o azul do Itaú. Preenche o
  /// avatar inteiro, como o ícone do app do banco, e é a primeira escolha:
  /// é assim que a pessoa reconhece a conta na lista.
  final String? tileAssetPath;

  /// Marca desenhada em branco ou em tom claro. Em vez de sumir no disco
  /// branco, ela entra sobre um disco escuro ou colorido.
  final String? whiteAssetPath;

  /// A cor desse disco. Sem uma informada, escurece a cor estável da marca
  /// até o branco ter contraste sobrando.
  final Color? whiteBackground;

  const BankBrand({
    required this.id,
    required this.nome,
    this.assetPath,
    this.tileAssetPath,
    this.whiteAssetPath,
    this.whiteBackground,
  });

  Color get fundoDoBranco =>
      whiteBackground ?? HSLColor.fromColor(cor).withLightness(0.30).toColor();

  bool get temLogo =>
      tileAssetPath != null || whiteAssetPath != null || assetPath != null;

  String get iniciais => iniciaisDe(nome);

  /// Cor estável: o hash do id escolhe um tom da paleta do app. Mesma
  /// instituição, mesma cor, em qualquer aparelho e em qualquer carga.
  Color get cor => _paleta[id.hashCode.abs() % _paleta.length];

  static const List<Color> _paleta = [
    Color(0xFF8AB4F8),
    Color(0xFF81C995),
    Color(0xFFE57373),
    Color(0xFFFDD663),
    Color(0xFFC58AF9),
    Color(0xFF4DD0E1),
    Color(0xFF5F7F8F),
    Color(0xFFF28B82),
    Color(0xFF78D9EC),
    Color(0xFFFCAD70),
  ];
}

class BankCatalog {
  BankCatalog._();

  /// Em ordem alfabética, como a tela mostra.
  static final List<BankBrand> todas = List<BankBrand>.unmodifiable(
    [..._marcas]..sort(
        (a, b) => _semAcento(a.nome.toLowerCase())
            .compareTo(_semAcento(b.nome.toLowerCase())),
      ),
  );

  static BankBrand? porId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final b in todas) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// A instituição que o nome da conta diz ser, para quem nunca abriu o
  /// Seletor de Imagem: "Nubank" e "Conta Itaú" já bastam.
  ///
  /// Só vale o nome inteiro, descontadas as palavras genéricas. Procurar um
  /// pedaço daria o logo do Inter para "Internacional", e logo errada é pior
  /// que inicial.
  static BankBrand? porNome(String nome) => _porNome[_chave(nome)];

  static const _genericas = {'banco', 'conta', 'corrente', 'poupanca'};

  static String _chave(String nome) => _semAcento(nome.toLowerCase())
      .split(RegExp(r'[^a-z0-9]+'))
      .where((p) => p.isNotEmpty && !_genericas.contains(p))
      .join(' ');

  static final Map<String, BankBrand> _porNome = () {
    final mapa = {for (final b in todas) _chave(b.nome): b}..remove('');
    // Como as pessoas chamam, quando não é o nome do catálogo.
    const apelidos = {
      'caixa': 'caixa economica federal',
      'bb': 'do brasil',
      'c6': 'c6 bank',
      'btg': 'btg pactual',
      'xp': 'xp investimentos',
      'brb': 'brb de brasilia',
      'minha carteira': 'carteira',
    };
    apelidos.forEach((apelido, chave) {
      final banco = mapa[chave];
      if (banco != null) mapa.putIfAbsent(apelido, () => banco);
    });
    return mapa;
  }();

  /// Filtra por nome, ignorando acento e caixa.
  static List<BankBrand> buscar(String termo) {
    final alvo = _semAcento(termo.trim().toLowerCase());
    if (alvo.isEmpty) return todas;
    return todas
        .where((b) => _semAcento(b.nome.toLowerCase()).contains(alvo))
        .toList();
  }

  // ── As marcas ────────────────────────────────────────────────────────────
  // Todo SVG daqui já vem com a caixa medida pela tinta da marca: centralizada
  // e inteira dentro do círculo. Logo nova precisa passar pelo mesmo cuidado, e
  // sem `<style>` interno, que o flutter_svg ignora e pinta de preto.
  static const List<BankBrand> _marcas = [
    // Com o fundo da própria marca.
    BankBrand(id: 'ailos', nome: 'Ailos', tileAssetPath: 'assets/banks/tile/ailos.svg'),
    BankBrand(id: 'asaas', nome: 'Asaas', tileAssetPath: 'assets/banks/tile/asaas.svg'),
    BankBrand(id: 'bnp-paribas', nome: 'BNP Paribas', tileAssetPath: 'assets/banks/tile/bnp-paribas.svg'),
    BankBrand(id: 'banco-bmg', nome: 'Banco BMG', tileAssetPath: 'assets/banks/tile/banco-bmg.svg'),
    BankBrand(id: 'btg-pactual', nome: 'BTG Pactual', tileAssetPath: 'assets/banks/tile/btg-pactual.svg'),
    BankBrand(id: 'banco-industrial', nome: 'Banco Industrial do Brasil', tileAssetPath: 'assets/banks/tile/banco-industrial.svg'),
    BankBrand(id: 'banco-inter', nome: 'Banco Inter', tileAssetPath: 'assets/banks/tile/banco-inter.svg'),
    BankBrand(id: 'banco-pan', nome: 'Banco Pan', tileAssetPath: 'assets/banks/tile/banco-pan.svg'),
    BankBrand(id: 'santander', nome: 'Santander', tileAssetPath: 'assets/banks/tile/santander.svg'),
    BankBrand(id: 'tribanco', nome: 'Tribanco', tileAssetPath: 'assets/banks/tile/tribanco.svg'),
    BankBrand(id: 'banco-do-brasil', nome: 'Banco do Brasil', tileAssetPath: 'assets/banks/tile/banco-do-brasil.svg'),
    BankBrand(id: 'banpara', nome: 'Banpará', tileAssetPath: 'assets/banks/tile/banpara.svg'),
    BankBrand(id: 'banese', nome: 'Banese', tileAssetPath: 'assets/banks/tile/banese.svg'),
    BankBrand(id: 'bradesco', nome: 'Bradesco', tileAssetPath: 'assets/banks/tile/bradesco.svg'),
    BankBrand(id: 'caixa', nome: 'Caixa Econômica Federal', tileAssetPath: 'assets/banks/tile/caixa.svg'),
    BankBrand(id: 'cora', nome: 'Cora', tileAssetPath: 'assets/banks/tile/cora.svg'),
    BankBrand(id: 'infinitepay', nome: 'InfinitePay', tileAssetPath: 'assets/banks/tile/infinitepay.svg'),
    BankBrand(id: 'itau', nome: 'Itaú', tileAssetPath: 'assets/banks/tile/itau.svg'),
    BankBrand(id: 'neon', nome: 'Neon', tileAssetPath: 'assets/banks/tile/neon.svg'),
    BankBrand(id: 'nubank', nome: 'Nubank', tileAssetPath: 'assets/banks/tile/nubank.svg'),
    BankBrand(id: 'picpay', nome: 'PicPay', tileAssetPath: 'assets/banks/tile/picpay.svg'),
    BankBrand(id: 'unicred', nome: 'Unicred', tileAssetPath: 'assets/banks/tile/unicred.svg'),
    BankBrand(id: 'xp-investimentos', nome: 'XP Investimentos', tileAssetPath: 'assets/banks/tile/xp-investimentos.svg'),
    BankBrand(id: 'ifood-pago', nome: 'iFood Pago', tileAssetPath: 'assets/banks/tile/ifood-pago.svg'),
    BankBrand(id: 'banco-daycoval', nome: 'Banco Daycoval', tileAssetPath: 'assets/banks/tile/banco-daycoval.svg'),
    BankBrand(id: 'next', nome: 'Next', tileAssetPath: 'assets/banks/tile/next.svg'),
    BankBrand(id: 'rico', nome: 'Rico', tileAssetPath: 'assets/banks/tile/rico.svg'),
    BankBrand(id: 'vr-beneficios', nome: 'VR Benefícios', tileAssetPath: 'assets/banks/tile/vr-beneficios.svg'),
    BankBrand(id: 'will-bank', nome: 'Will Bank', tileAssetPath: 'assets/banks/tile/will-bank.svg'),

    // Coloridas, sobre disco branco. A carteira não é banco: é o dinheiro em
    // espécie, e o id dela é gravado pela migration 0034.
    BankBrand(id: 'carteira', nome: 'Carteira', assetPath: 'assets/banks/carteira.svg'),
    BankBrand(id: 'abc-brasil', nome: 'Banco ABC Brasil', assetPath: 'assets/banks/abc-brasil.svg'),
    BankBrand(id: 'almah', nome: 'Almah Conta', assetPath: 'assets/banks/almah.svg'),
    BankBrand(id: 'bk-bank', nome: 'BK Bank', assetPath: 'assets/banks/bk-bank.svg'),
    BankBrand(id: 'brb', nome: 'BRB - Banco de Brasília', assetPath: 'assets/banks/brb.svg'),
    BankBrand(id: 'banco-arbi', nome: 'Banco Arbi', assetPath: 'assets/banks/banco-arbi.svg'),
    BankBrand(id: 'banco-bmp', nome: 'Banco BMP', assetPath: 'assets/banks/banco-bmp.svg'),
    BankBrand(id: 'banco-bs2', nome: 'Banco BS2', assetPath: 'assets/banks/banco-bs2.svg'),
    BankBrand(id: 'c6-bank', nome: 'C6 Bank', assetPath: 'assets/banks/c6-bank.svg'),
    BankBrand(id: 'banco-mercantil', nome: 'Banco Mercantil do Brasil', assetPath: 'assets/banks/banco-mercantil.svg'),
    BankBrand(id: 'banco-original', nome: 'Banco Original', assetPath: 'assets/banks/banco-original.svg'),
    BankBrand(id: 'banco-paulista', nome: 'Banco Paulista', assetPath: 'assets/banks/banco-paulista.svg'),
    BankBrand(id: 'banco-rendimento', nome: 'Banco Rendimento', assetPath: 'assets/banks/banco-rendimento.svg'),
    BankBrand(id: 'banco-safra', nome: 'Banco Safra', assetPath: 'assets/banks/banco-safra.svg'),
    BankBrand(id: 'banco-sofisa', nome: 'Banco Sofisa', assetPath: 'assets/banks/banco-sofisa.svg'),
    BankBrand(id: 'banco-topazio', nome: 'Banco Topázio', assetPath: 'assets/banks/banco-topazio.svg'),
    BankBrand(id: 'banco-bv', nome: 'Banco BV', assetPath: 'assets/banks/banco-bv.svg'),
    BankBrand(id: 'banco-amazonia', nome: 'Banco da Amazônia', assetPath: 'assets/banks/banco-amazonia.svg'),
    BankBrand(id: 'banestes', nome: 'Banestes', assetPath: 'assets/banks/banestes.svg'),
    BankBrand(id: 'banco-do-nordeste', nome: 'Banco do Nordeste', assetPath: 'assets/banks/banco-do-nordeste.svg'),
    BankBrand(id: 'bank-of-america', nome: 'Bank of America', assetPath: 'assets/banks/bank-of-america.svg'),
    BankBrand(id: 'banrisul', nome: 'Banrisul', assetPath: 'assets/banks/banrisul.svg'),
    BankBrand(id: 'bees-bank', nome: 'Bees Bank', assetPath: 'assets/banks/bees-bank.svg'),
    BankBrand(id: 'conta-simples', nome: 'Conta Simples', assetPath: 'assets/banks/conta-simples.svg'),
    BankBrand(id: 'contbank', nome: 'Contbank', assetPath: 'assets/banks/contbank.svg'),
    BankBrand(id: 'credisis', nome: 'Credisis', assetPath: 'assets/banks/credisis.svg'),
    BankBrand(id: 'cresol', nome: 'Cresol', assetPath: 'assets/banks/cresol.svg'),
    BankBrand(id: 'dock', nome: 'Dock', assetPath: 'assets/banks/dock.svg'),
    BankBrand(id: 'duepay', nome: 'DuePay', assetPath: 'assets/banks/duepay.svg'),
    BankBrand(id: 'efi', nome: 'Efí', assetPath: 'assets/banks/efi.svg'),
    BankBrand(id: 'grafeno', nome: 'Grafeno', assetPath: 'assets/banks/grafeno.svg'),
    BankBrand(id: 'iugo', nome: 'Iugo', assetPath: 'assets/banks/iugo.svg'),
    BankBrand(id: 'lets-bank', nome: 'Lets Bank', assetPath: 'assets/banks/lets-bank.svg'),
    BankBrand(id: 'linker', nome: 'Linker', assetPath: 'assets/banks/linker.svg'),
    BankBrand(id: 'mufg', nome: 'MUFG', assetPath: 'assets/banks/mufg.svg'),
    BankBrand(id: 'magalupay', nome: 'MagaluPay', assetPath: 'assets/banks/magalupay.svg'),
    BankBrand(id: 'mercado-pago', nome: 'Mercado Pago', assetPath: 'assets/banks/mercado-pago.svg'),
    BankBrand(id: 'modobank', nome: 'ModoBank', assetPath: 'assets/banks/modobank.svg'),
    BankBrand(id: 'multiplo-bank', nome: 'Multiplo Bank', assetPath: 'assets/banks/multiplo-bank.svg'),
    BankBrand(id: 'omie-cash', nome: 'Omie.Cash', assetPath: 'assets/banks/omie-cash.svg'),
    BankBrand(id: 'omni', nome: 'Omni', assetPath: 'assets/banks/omni.svg'),
    BankBrand(id: 'orionpay', nome: 'OrionPay', assetPath: 'assets/banks/orionpay.svg'),
    BankBrand(id: 'pagbank', nome: 'PagBank', assetPath: 'assets/banks/pagbank.svg'),
    BankBrand(id: 'pinbank', nome: 'PinBank', assetPath: 'assets/banks/pinbank.svg'),
    BankBrand(id: 'quality-digital', nome: 'Quality Digital Bank', assetPath: 'assets/banks/quality-digital.svg'),
    BankBrand(id: 'recargapay', nome: 'RecargaPay', assetPath: 'assets/banks/recargapay.svg'),
    BankBrand(id: 'sicoob', nome: 'Sicoob', assetPath: 'assets/banks/sicoob.svg'),
    BankBrand(id: 'sicredi', nome: 'Sicredi', assetPath: 'assets/banks/sicredi.svg'),
    BankBrand(id: 'sisprime', nome: 'Sisprime', assetPath: 'assets/banks/sisprime.svg'),
    BankBrand(id: 'squid', nome: 'Squid', assetPath: 'assets/banks/squid.svg'),
    BankBrand(id: 'starbank', nome: 'StarBank', assetPath: 'assets/banks/starbank.svg'),
    BankBrand(id: 'stone', nome: 'Stone', assetPath: 'assets/banks/stone.svg'),
    BankBrand(id: 'sulcredi', nome: 'Sulcredi', assetPath: 'assets/banks/sulcredi.svg'),
    BankBrand(id: 'transfeera', nome: 'Transfeera', assetPath: 'assets/banks/transfeera.svg'),
    BankBrand(id: 'uniprime', nome: 'Uniprime', assetPath: 'assets/banks/uniprime.svg'),
    BankBrand(id: 'agibank', nome: 'Agibank', assetPath: 'assets/banks/agibank.svg'),
    BankBrand(id: 'alelo', nome: 'Alelo', assetPath: 'assets/banks/alelo.svg'),
    BankBrand(id: 'auchan', nome: 'Auchan', assetPath: 'assets/banks/auchan.svg'),
    BankBrand(id: 'avenue', nome: 'Avenue', assetPath: 'assets/banks/avenue.svg'),
    BankBrand(id: 'banco-alfa', nome: 'Banco Alfa', assetPath: 'assets/banks/banco-alfa.svg'),
    BankBrand(id: 'banco-bari', nome: 'Banco Bari', assetPath: 'assets/banks/banco-bari.svg'),
    BankBrand(id: 'citibank', nome: 'Citibank', assetPath: 'assets/banks/citibank.svg'),
    BankBrand(id: 'credicard', nome: 'Credicard', assetPath: 'assets/banks/credicard.svg'),
    BankBrand(id: 'digio', nome: 'Digio', assetPath: 'assets/banks/digio.svg'),
    BankBrand(id: 'modalmais', nome: 'Modalmais', assetPath: 'assets/banks/modalmais.svg'),
    BankBrand(id: 'ticket', nome: 'Ticket', assetPath: 'assets/banks/ticket.svg'),

    // Desenhadas para fundo escuro: somem no branco.
    BankBrand(id: 'banco-pine', nome: 'Banco Pine', whiteAssetPath: 'assets/banks/white/banco-pine.svg', whiteBackground: Color(0xFF2E2A25)),
    BankBrand(id: 'capitual', nome: 'Capitual', whiteAssetPath: 'assets/banks/white/capitual.svg', whiteBackground: Color(0xFF12122B)),
    BankBrand(id: 'ip4y', nome: 'Ip4y', whiteAssetPath: 'assets/banks/white/ip4y.svg', whiteBackground: Color(0xFF0B2A33)),
    BankBrand(id: 'zemo-bank', nome: 'Zemo Bank', whiteAssetPath: 'assets/banks/white/zemo-bank.svg', whiteBackground: Color(0xFF0B3C6E)),
    BankBrand(id: 'uzzipay', nome: 'UzziPay', whiteAssetPath: 'assets/banks/white/uzzipay.svg', whiteBackground: Color(0xFF2F5C00)),
    BankBrand(id: 'paycash', nome: 'PayCash', whiteAssetPath: 'assets/banks/white/paycash.svg', whiteBackground: Color(0xFF1F5C7A)),
    BankBrand(id: 'artta', nome: 'Artta', whiteAssetPath: 'assets/banks/white/artta.svg', whiteBackground: Color(0xFF3B5BDB)),
  ];

  static String _semAcento(String s) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';
    final sb = StringBuffer();
    for (final ch in s.split('')) {
      final i = de.indexOf(ch);
      sb.write(i == -1 ? ch : para[i]);
    }
    return sb.toString();
  }
}

/// A imagem própria do usuário, lida do arquivo escolhido. Fica num helper
/// para o widget de avatar não importar `dart:io` e continuar testável.
ImageProvider imagemDoArquivo(String caminho) => FileImage(File(caminho));
