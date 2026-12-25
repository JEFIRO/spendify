// Os formatos de extrato que o app já conhece.
//
// Um modelo pronto casa quando o cabeçalho tem todos os títulos dele. Se o banco
// mudar o arquivo, ele deixa de casar e a planilha cai na detecção genérica: o
// pior caso é perder o nome do banco, não ler errado.
//
// Mudou um modelo, some 1 em `versao`.

import 'package:spendify/model/csv/cabecalho_csv.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/texto_csv.dart';

class ModeloPronto {
  final String id;
  final String nome;

  /// O id no `BankCatalog`, para o desenho do banco.
  final String bancoId;
  final int versao;

  /// É fatura de cartão, e não extrato de conta.
  final bool cartao;

  /// Os títulos, já normalizados, que identificam o arquivo e o que cada um é.
  final Map<String, CampoCsv> titulos;

  /// Quantas colunas o arquivo tem. Só onde os títulos sozinhos serviriam para
  /// qualquer planilha.
  final int? colunas;

  const ModeloPronto({
    required this.id,
    required this.nome,
    required this.bancoId,
    required this.titulos,
    this.versao = 1,
    this.cartao = false,
    this.colunas,
  });

  bool casa(List<String> cabecalho) {
    if (colunas != null && cabecalho.length != colunas) return false;
    final tem = {for (final t in cabecalho) normalizar(t)};
    return titulos.keys.every(tem.contains);
  }

  FormatoCsv formatoPara(List<String> cabecalho) => FormatoCsv(
      colunas: colunasDosTitulos(cabecalho,
          (t) => titulos[normalizar(t)] ?? campoDoTitulo(t)));

  /// O formato com os títulos na ordem do banco, para mostrar e duplicar.
  FormatoCsv get formato => formatoPara(titulos.keys.toList());
}

/// Do mais específico para o mais geral: vale o primeiro que casar.
const modelosProntos = <ModeloPronto>[
  ModeloPronto(
    id: 'nubank_conta',
    nome: 'Nubank, conta corrente',
    bancoId: 'nubank',
    titulos: {
      'data': CampoCsv.data,
      'valor': CampoCsv.valor,
      'identificador': CampoCsv.identificador,
      'descricao': CampoCsv.descricao,
    },
    colunas: 4,
  ),
  ModeloPronto(
    id: 'nubank_cartao',
    nome: 'Nubank, cartão',
    bancoId: 'nubank',
    cartao: true,
    titulos: {
      'date': CampoCsv.data,
      'title': CampoCsv.descricao,
      'amount': CampoCsv.valor,
    },
  ),
  ModeloPronto(
    id: 'mercado_pago',
    nome: 'Mercado Pago, conta',
    bancoId: 'mercado-pago',
    titulos: {
      'release date': CampoCsv.data,
      'transaction type': CampoCsv.descricao,
      'reference id': CampoCsv.identificador,
      'transaction net amount': CampoCsv.valor,
      'partial balance': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'inter_conta',
    nome: 'Inter, conta corrente',
    bancoId: 'banco-inter',
    titulos: {
      'data lancamento': CampoCsv.data,
      'historico': CampoCsv.descricao,
      'descricao': CampoCsv.descricao,
      'valor': CampoCsv.valor,
      'saldo': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'bradesco_conta',
    nome: 'Bradesco, conta corrente',
    bancoId: 'bradesco',
    titulos: {
      'data': CampoCsv.data,
      'historico': CampoCsv.descricao,
      'docto': CampoCsv.identificador,
      'credito r': CampoCsv.credito,
      'debito r': CampoCsv.debito,
      'saldo r': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'bb_conta',
    nome: 'Banco do Brasil, conta corrente',
    bancoId: 'banco-do-brasil',
    titulos: {
      'data': CampoCsv.data,
      'lancamento': CampoCsv.descricao,
      'detalhes': CampoCsv.descricao,
      'n documento': CampoCsv.identificador,
      'valor': CampoCsv.valor,
      'tipo lancamento': CampoCsv.tipo,
    },
  ),
  ModeloPronto(
    id: 'bb_conta_antigo',
    nome: 'Banco do Brasil, conta corrente (antigo)',
    bancoId: 'banco-do-brasil',
    titulos: {
      'data': CampoCsv.data,
      'dependencia origem': CampoCsv.ignorar,
      'historico': CampoCsv.descricao,
      'data do balancete': CampoCsv.ignorar,
      'numero do documento': CampoCsv.identificador,
      'valor': CampoCsv.valor,
    },
  ),
  ModeloPronto(
    id: 'caixa_conta',
    nome: 'Caixa, conta',
    bancoId: 'caixa',
    titulos: {
      'conta': CampoCsv.ignorar,
      'data mov': CampoCsv.data,
      'nr doc': CampoCsv.identificador,
      'historico': CampoCsv.descricao,
      'valor': CampoCsv.valor,
      'deb cred': CampoCsv.tipo,
    },
  ),
  ModeloPronto(
    id: 'c6_conta',
    nome: 'C6 Bank, conta corrente',
    bancoId: 'c6-bank',
    titulos: {
      'data lancamento': CampoCsv.data,
      'data contabil': CampoCsv.ignorar,
      'titulo': CampoCsv.descricao,
      'descricao': CampoCsv.descricao,
      'entrada r': CampoCsv.credito,
      'saida r': CampoCsv.debito,
      'saldo do dia r': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'c6_cartao',
    nome: 'C6 Bank, cartão',
    bancoId: 'c6-bank',
    cartao: true,
    titulos: {
      'data de compra': CampoCsv.data,
      'final do cartao': CampoCsv.cartao,
      'categoria': CampoCsv.categoria,
      'descricao': CampoCsv.descricao,
      'parcela': CampoCsv.observacoes,
      'valor em r': CampoCsv.valor,
    },
  ),
  ModeloPronto(
    id: 'santander_conta',
    nome: 'Santander, conta corrente',
    bancoId: 'santander',
    titulos: {
      'data': CampoCsv.data,
      'descricao': CampoCsv.descricao,
      'docto': CampoCsv.identificador,
      'credito r': CampoCsv.credito,
      'debito r': CampoCsv.debito,
      'saldo r': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'itau_conta',
    nome: 'Itaú, conta corrente',
    bancoId: 'itau',
    titulos: {
      'data': CampoCsv.data,
      'lancamento': CampoCsv.descricao,
      'ag origem': CampoCsv.ignorar,
      'valor r': CampoCsv.valor,
      'saldos r': CampoCsv.ignorar,
    },
  ),
  ModeloPronto(
    id: 'itau_cartao',
    nome: 'Itaú, cartão',
    bancoId: 'itau',
    cartao: true,
    titulos: {
      'data': CampoCsv.data,
      'lancamento': CampoCsv.descricao,
      'valor': CampoCsv.valor,
    },
    colunas: 3,
  ),
];

ModeloPronto? modeloPronto(String? id) =>
    modelosProntos.where((m) => m.id == id).firstOrNull;
