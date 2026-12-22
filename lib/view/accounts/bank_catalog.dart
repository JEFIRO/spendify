// O catálogo de instituições do Seletor de Imagem.
//
// Os logos são SVG, em `assets/banks/`, vindos do repositório público
// Tgentil/Bancos-em-SVG que o cliente indicou. São marcas de terceiros usadas
// só para identificar a conta do próprio usuário, e nada é baixado em tempo
// de execução.
//
// Instituição sem logo no catálogo não fica de fora: ela entra com as
// iniciais sobre um disco de cor estável, derivada do próprio id. É o mesmo
// recuo que vale para uma conta sem imagem nenhuma.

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

  /// Marca que só existe em branco. Em vez de ficar de fora, ela entra sobre
  /// um disco colorido — é o fundo que faz o desenho branco aparecer.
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
    [..._comLogo, ..._semLogo]..sort(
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

  /// Filtra por nome, ignorando acento e caixa.
  static List<BankBrand> buscar(String termo) {
    final alvo = _semAcento(termo.trim().toLowerCase());
    if (alvo.isEmpty) return todas;
    return todas
        .where((b) => _semAcento(b.nome.toLowerCase()).contains(alvo))
        .toList();
  }

  // ── Com logo ─────────────────────────────────────────────────────────────
  static const List<BankBrand> _comLogo = [
    BankBrand(id: 'abc-brasil', nome: 'Banco ABC Brasil', assetPath: 'assets/banks/abc-brasil.svg'),
    BankBrand(id: 'ailos', nome: 'Ailos', assetPath: 'assets/banks/ailos.svg', tileAssetPath: 'assets/banks/tile/ailos.svg'),
    BankBrand(id: 'almah', nome: 'Almah Conta', assetPath: 'assets/banks/almah.svg'),
    BankBrand(id: 'asaas', nome: 'Asaas', assetPath: 'assets/banks/asaas.svg'),
    BankBrand(id: 'bk-bank', nome: 'BK Bank', assetPath: 'assets/banks/bk-bank.svg'),
    BankBrand(id: 'bnp-paribas', nome: 'BNP Paribas', assetPath: 'assets/banks/bnp-paribas.svg'),
    BankBrand(id: 'brb', nome: 'BRB - Banco de Brasília', assetPath: 'assets/banks/brb.svg'),
    BankBrand(id: 'banco-arbi', nome: 'Banco Arbi', assetPath: 'assets/banks/banco-arbi.svg'),
    BankBrand(id: 'banco-bmg', nome: 'Banco BMG', assetPath: 'assets/banks/banco-bmg.svg'),
    BankBrand(id: 'banco-bmp', nome: 'Banco BMP', whiteAssetPath: 'assets/banks/white/banco-bmp.svg', whiteBackground: Color(0xFF1B2440)),
    BankBrand(id: 'banco-bs2', nome: 'Banco BS2', assetPath: 'assets/banks/banco-bs2.svg'),
    BankBrand(id: 'btg-pactual', nome: 'BTG Pactual', assetPath: 'assets/banks/btg-pactual.svg'),
    BankBrand(id: 'c6-bank', nome: 'C6 Bank', assetPath: 'assets/banks/c6-bank.svg'),
    BankBrand(id: 'banco-industrial', nome: 'Banco Industrial do Brasil', assetPath: 'assets/banks/banco-industrial.svg', tileAssetPath: 'assets/banks/tile/banco-industrial.svg'),
    BankBrand(id: 'banco-inter', nome: 'Banco Inter', assetPath: 'assets/banks/banco-inter.svg'),
    BankBrand(id: 'banco-mercantil', nome: 'Banco Mercantil do Brasil', assetPath: 'assets/banks/banco-mercantil.svg'),
    BankBrand(id: 'banco-original', nome: 'Banco Original', assetPath: 'assets/banks/banco-original.svg'),
    BankBrand(id: 'banco-pan', nome: 'Banco Pan', assetPath: 'assets/banks/banco-pan.svg'),
    BankBrand(id: 'banco-paulista', nome: 'Banco Paulista', assetPath: 'assets/banks/banco-paulista.svg'),
    BankBrand(id: 'banco-pine', nome: 'Banco Pine', assetPath: 'assets/banks/banco-pine.svg'),
    BankBrand(id: 'banco-rendimento', nome: 'Banco Rendimento', assetPath: 'assets/banks/banco-rendimento.svg'),
    BankBrand(id: 'banco-safra', nome: 'Banco Safra', assetPath: 'assets/banks/banco-safra.svg'),
    BankBrand(id: 'santander', nome: 'Santander', assetPath: 'assets/banks/santander.svg', tileAssetPath: 'assets/banks/tile/santander.svg'),
    BankBrand(id: 'banco-sofisa', nome: 'Banco Sofisa', assetPath: 'assets/banks/banco-sofisa.svg'),
    BankBrand(id: 'banco-topazio', nome: 'Banco Topázio', assetPath: 'assets/banks/banco-topazio.svg'),
    BankBrand(id: 'tribanco', nome: 'Tribanco', assetPath: 'assets/banks/tribanco.svg'),
    BankBrand(id: 'banco-bv', nome: 'Banco BV', assetPath: 'assets/banks/banco-bv.svg'),
    BankBrand(id: 'banco-amazonia', nome: 'Banco da Amazônia', assetPath: 'assets/banks/banco-amazonia.svg'),
    BankBrand(id: 'banco-do-brasil', nome: 'Banco do Brasil', assetPath: 'assets/banks/banco-do-brasil.svg', tileAssetPath: 'assets/banks/tile/banco-do-brasil.svg'),
    BankBrand(id: 'banestes', nome: 'Banestes', assetPath: 'assets/banks/banestes.svg'),
    BankBrand(id: 'banpara', nome: 'Banpará', assetPath: 'assets/banks/banpara.svg'),
    BankBrand(id: 'banese', nome: 'Banese', assetPath: 'assets/banks/banese.svg'),
    BankBrand(id: 'banco-do-nordeste', nome: 'Banco do Nordeste', assetPath: 'assets/banks/banco-do-nordeste.svg'),
    BankBrand(id: 'bank-of-america', nome: 'Bank of America', assetPath: 'assets/banks/bank-of-america.svg'),
    BankBrand(id: 'banrisul', nome: 'Banrisul', assetPath: 'assets/banks/banrisul.svg'),
    BankBrand(id: 'bees-bank', nome: 'Bees Bank', assetPath: 'assets/banks/bees-bank.svg'),
    BankBrand(id: 'bradesco', nome: 'Bradesco', assetPath: 'assets/banks/bradesco.svg'),
    BankBrand(id: 'caixa', nome: 'Caixa Econômica Federal', assetPath: 'assets/banks/caixa.svg'),
    BankBrand(id: 'capitual', nome: 'Capitual', assetPath: 'assets/banks/capitual.svg'),
    BankBrand(id: 'conta-simples', nome: 'Conta Simples', assetPath: 'assets/banks/conta-simples.svg'),
    BankBrand(id: 'contbank', nome: 'Contbank', assetPath: 'assets/banks/contbank.svg'),
    BankBrand(id: 'cora', nome: 'Cora', assetPath: 'assets/banks/cora.svg', tileAssetPath: 'assets/banks/tile/cora.svg'),
    BankBrand(id: 'credisis', nome: 'Credisis', assetPath: 'assets/banks/credisis.svg'),
    BankBrand(id: 'cresol', nome: 'Cresol', assetPath: 'assets/banks/cresol.svg'),
    BankBrand(id: 'dock', nome: 'Dock', assetPath: 'assets/banks/dock.svg'),
    BankBrand(id: 'duepay', nome: 'DuePay', assetPath: 'assets/banks/duepay.svg'),
    BankBrand(id: 'efi', nome: 'Efí', assetPath: 'assets/banks/efi.svg'),
    BankBrand(id: 'grafeno', nome: 'Grafeno', assetPath: 'assets/banks/grafeno.svg'),
    BankBrand(id: 'infinitepay', nome: 'InfinitePay', assetPath: 'assets/banks/infinitepay.svg'),
    BankBrand(id: 'ip4y', nome: 'Ip4y', whiteAssetPath: 'assets/banks/white/ip4y.svg', whiteBackground: Color(0xFF0B2A33)),
    BankBrand(id: 'itau', nome: 'Itaú', assetPath: 'assets/banks/itau.svg', tileAssetPath: 'assets/banks/tile/itau.svg'),
    BankBrand(id: 'iugo', nome: 'Iugo', assetPath: 'assets/banks/iugo.svg'),
    BankBrand(id: 'lets-bank', nome: 'Lets Bank', assetPath: 'assets/banks/lets-bank.svg'),
    BankBrand(id: 'linker', nome: 'Linker', assetPath: 'assets/banks/linker.svg'),
    BankBrand(id: 'mufg', nome: 'MUFG', assetPath: 'assets/banks/mufg.svg'),
    BankBrand(id: 'magalupay', nome: 'MagaluPay', assetPath: 'assets/banks/magalupay.svg'),
    BankBrand(id: 'mercado-pago', nome: 'Mercado Pago', assetPath: 'assets/banks/mercado-pago.svg'),
    BankBrand(id: 'modobank', nome: 'ModoBank', assetPath: 'assets/banks/modobank.svg'),
    BankBrand(id: 'multiplo-bank', nome: 'Multiplo Bank', assetPath: 'assets/banks/multiplo-bank.svg'),
    BankBrand(id: 'neon', nome: 'Neon', assetPath: 'assets/banks/neon.svg'),
    BankBrand(id: 'nubank', nome: 'Nubank', assetPath: 'assets/banks/nubank.svg', tileAssetPath: 'assets/banks/tile/nubank.svg'),
    BankBrand(id: 'omie-cash', nome: 'Omie.Cash', assetPath: 'assets/banks/omie-cash.svg'),
    BankBrand(id: 'omni', nome: 'Omni', assetPath: 'assets/banks/omni.svg'),
    BankBrand(id: 'orionpay', nome: 'OrionPay', assetPath: 'assets/banks/orionpay.svg'),
    BankBrand(id: 'pagbank', nome: 'PagBank', assetPath: 'assets/banks/pagbank.svg'),
    BankBrand(id: 'picpay', nome: 'PicPay', assetPath: 'assets/banks/picpay.svg'),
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
    BankBrand(id: 'unicred', nome: 'Unicred', assetPath: 'assets/banks/unicred.svg'),
    BankBrand(id: 'uniprime', nome: 'Uniprime', assetPath: 'assets/banks/uniprime.svg'),
    BankBrand(id: 'xp-investimentos', nome: 'XP Investimentos', assetPath: 'assets/banks/xp-investimentos.svg'),

    // Só existem em branco: entram sobre um disco colorido.
    BankBrand(id: 'zemo-bank', nome: 'Zemo Bank', whiteAssetPath: 'assets/banks/white/zemo-bank.svg', whiteBackground: Color(0xFF0B3C6E)),
    BankBrand(id: 'uzzipay', nome: 'UzziPay', whiteAssetPath: 'assets/banks/white/uzzipay.svg', whiteBackground: Color(0xFF2F5C00)),
    BankBrand(id: 'ifood-pago', nome: 'iFood Pago', whiteAssetPath: 'assets/banks/white/ifood-pago.svg', whiteBackground: Color(0xFFEA1D2C)),
    BankBrand(id: 'paycash', nome: 'PayCash', whiteAssetPath: 'assets/banks/white/paycash.svg'),
    BankBrand(id: 'artta', nome: 'Artta', whiteAssetPath: 'assets/banks/white/artta.svg', whiteBackground: Color(0xFF3B5BDB)),
  ];

  // ── Sem logo: entram pelas iniciais ──────────────────────────────────────
  static const List<BankBrand> _semLogo = [
    BankBrand(id: 'agibank', nome: 'Agibank'),
    BankBrand(id: 'banco-daycoval', nome: 'Banco Daycoval'),
    BankBrand(id: 'agzero', nome: 'AgZero'),
    BankBrand(id: 'alelo', nome: 'Alelo'),
    BankBrand(id: 'alterbank', nome: 'Alterbank'),
    BankBrand(id: 'ame-digital', nome: 'Ame Digital'),
    BankBrand(id: 'auchan', nome: 'Auchan'),
    BankBrand(id: 'avenue', nome: 'Avenue'),
    BankBrand(id: 'banco-alfa', nome: 'Banco Alfa'),
    BankBrand(id: 'banco-bari', nome: 'Banco Bari'),
    BankBrand(id: 'banco-bbm', nome: 'Banco BBM'),
    BankBrand(id: 'banco-cruzeiro-do-sul', nome: 'Banco Cruzeiro do Sul'),
    BankBrand(id: 'citibank', nome: 'Citibank'),
    BankBrand(id: 'credicard', nome: 'Credicard'),
    BankBrand(id: 'digio', nome: 'Digio'),
    BankBrand(id: 'modalmais', nome: 'Modalmais'),
    BankBrand(id: 'next', nome: 'Next'),
    BankBrand(id: 'rico', nome: 'Rico'),
    BankBrand(id: 'ticket', nome: 'Ticket'),
    BankBrand(id: 'vr-beneficios', nome: 'Vr Benefícios'),
    BankBrand(id: 'will-bank', nome: 'Will Bank'),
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
