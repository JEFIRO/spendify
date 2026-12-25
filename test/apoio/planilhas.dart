// Extratos inventados, no formato de cada banco. Nenhum nome, número de conta ou
// valor aqui é de alguém.

import 'dart:convert';
import 'dart:typed_data';

import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelo_csv.dart';

LeituraCsv lerBytes(
  List<int> bytes, {
  FormatoCsv? ajuste,
  List<ModeloCsv> modelos = const [],
  String? forcado,
  String destino = 'conta-1',
  bool fatura = false,
  Map<String, String> historico = const {},
  List<String> categorias = const [],
}) {
  // As mesmas chaves que o controlador monta.
  final dela = {
    for (final c in categorias) _chave(c): c,
  };
  return lerPlanilha(PedidoCsv(
    bytes: Uint8List.fromList(bytes),
    hoje: DateTime(2026, 12, 31),
    ajuste: ajuste,
    modelos: modelos,
    forcado: forcado,
    destino: fatura ? 'k:$destino' : destino,
    historico: historico,
    categoriasDeDespesa: dela,
    categoriasDeReceita: dela,
  ));
}

String _chave(String c) =>
    chaveDoHistorico(c, despesa: true).split('|').last;

LeituraCsv lerTexto(
  String texto, {
  FormatoCsv? ajuste,
  List<ModeloCsv> modelos = const [],
  String? forcado,
  String destino = 'conta-1',
  bool fatura = false,
  Map<String, String> historico = const {},
  List<String> categorias = const [],
}) =>
    lerBytes(utf8.encode(texto),
        ajuste: ajuste,
        modelos: modelos,
        forcado: forcado,
        destino: destino,
        fatura: fatura,
        historico: historico,
        categorias: categorias);

String planilhaGrande(int linhas) {
  final b = StringBuffer('Data;Descrição;Valor\n');
  for (var i = 0; i < linhas; i++) {
    b.writeln('${'${i % 28 + 1}'.padLeft(2, '0')}/12/2026;Compra $i;'
        '-${i % 90 + 10},00');
  }
  return b.toString();
}

const nubankConta = 'Data,Valor,Identificador,Descrição\n'
    '01/11/2026,-26.04,6900a1f0-0000-4000-8000-000000000001,'
    'Transferência enviada pelo Pix - PESSOA FICTÍCIA\n'
    '03/11/2026,1500.00,6900a1f0-0000-4000-8000-000000000002,'
    'Transferência recebida pelo Pix - EMPRESA FICTÍCIA\n'
    '04/11/2026,200.00,6900a1f0-0000-4000-8000-000000000003,Resgate RDB\n'
    '05/11/2026,-350.10,6900a1f0-0000-4000-8000-000000000004,'
    'Pagamento de fatura\n'
    '06/11/2026,-12.50,6900a1f0-0000-4000-8000-000000000005,'
    'Compra no débito - PADARIA FICTÍCIA\n';

const nubankCartao = 'date,title,amount\n'
    '2026-11-02,Padaria Ficticia,25.90\n'
    '2026-11-03,Mercado Ficticio,80.00\n'
    '2026-11-04,Pagamento recebido,-500.00\n'
    '2026-11-05,Estorno de Padaria,-10.00\n'
    '2026-11-06,Cinema Ficticio,12.00\n';

const mercadoPago =
    'INITIAL_BALANCE;CREDITS;DEBITS;FINAL_BALANCE\n'
    '100,00;50,00;-30,00;120,00\n'
    '\n'
    'RELEASE_DATE;TRANSACTION_TYPE;REFERENCE_ID;TRANSACTION_NET_AMOUNT;'
    'PARTIAL_BALANCE\n'
    '01-11-2026;Transferência Pix recebida Fulano;1001;50,00;150,00\n'
    '13-11-2026;Pagamento com QR Pix Loja;1002;-30,00;120,00\n';

const inter = 'Extrato Conta Corrente\n'
    'Conta ;0000000\n'
    'Período ;01/11/2026 a 30/11/2026\n'
    'Saldo ;1.000,00\n'
    '\n'
    'Data Lançamento;Histórico;Descrição;Valor;Saldo\n'
    '05/11/2026;Pix enviado;Loja Ficticia;-1.050,75;949,25\n'
    '14/11/2026;Pix recebido;Pessoa Ficticia;2.000,00;2.949,25\n';

/// Latin-1, com linha de saldo no meio, total e rodapé.
const bradesco = 'Extrato de: Agência: 0000 Conta: 000000-0;;;;;\n'
    'Data;Histórico;Docto.;Crédito (R\$);Débito (R\$);Saldo (R\$)\n'
    '01/11/26;SALDO ANTERIOR;;;;1.000,00\n'
    '03/11/26;PIX RECEBIDO;123456;250,00;;1.250,00\n'
    '15/11/26;CONTA DE LUZ;123457;;-120,35;1.129,65\n'
    ';;Total;250,00;-120,35;1.129,65\n'
    'Os dados acima têm como base 30/11/26 às 10h00;;;;;\n';

const bancoDoBrasil =
    '"Data","Lançamento","Detalhes","N° documento","Valor","Tipo Lançamento"\n'
    '"30/10/2026","Saldo Anterior","","","1.000,00",""\n'
    '"03/11/2026","Pix - Enviado","03/11 10:00 LOJA FICTICIA","110301",'
    '"-45,90","Saída"\n'
    '"14/11/2026","Pix - Recebido","14/11 11:00 PESSOA FICTICIA","111401",'
    '"300,00","Entrada"\n'
    '"30/11/2026","S A L D O","","","1.254,10",""\n';

const caixa = '"Conta";"Data_Mov";"Nr_Doc";"Historico";"Valor";"Deb_Cred"\n'
    '"0000";"20261103";"000001";"PIX ENVIADO";"45.90";"D"\n'
    '"0000";"20261114";"000002";"CRED PIX";"300.00";"C"\n';

const c6Conta = 'EXTRATO DE CONTA CORRENTE C6 BANK\n'
    'Agência: 1 / Conta: 000000\n'
    'Data Lançamento,Data Contábil,Título,Descrição,Entrada(R\$),Saída(R\$),'
    'Saldo do Dia(R\$)\n'
    '03/11/2026,03/11/2026,Pix enviado,LOJA FICTICIA,0.00,45.90,954.10\n'
    '14/11/2026,14/11/2026,Pix recebido,PESSOA FICTICIA,300.00,0.00,1254.10\n';

const c6Cartao = 'Data de Compra;Nome no Cartão;Final do Cartão;Categoria;'
    'Descrição;Parcela;Valor (em US\$);Cotação (em R\$);Valor (em R\$)\n'
    '03/11/2026;PESSOA FICTICIA;1234;Restaurante;LANCHONETE FICTICIA;Única;'
    '0;0;45.90\n'
    '14/11/2026;PESSOA FICTICIA;1234;Vestuário;LOJA FICTICIA;1/3;0;0;100.00\n';

const santander = 'AGENCIA;CONTA;;;;\n'
    '0000;00000000;;;;\n'
    'Data;Descrição;Docto;Crédito (R\$);Débito (R\$);Saldo (R\$)\n'
    '03/11/2026;PIX ENVIADO LOJA FICTICIA;000000;;-45,90;954,10\n'
    '14/11/2026;PIX RECEBIDO;000001;300,00;;1.254,10\n';

const itauConta = 'Atualização:;30/11/2026 10:00:00;;;\n'
    'Nome:;PESSOA FICTICIA;;;\n'
    'data;lançamento;ag./origem;valor (R\$);saldos (R\$)\n'
    '31/10/2026;SALDO ANTERIOR;;;1000,00\n'
    '03/11/2026;PIX TRANSF LOJA;;-45,90;\n'
    '14/11/2026;TED RECEBIDA;;300,00;\n'
    '30/11/2026;SALDO TOTAL DISPONÍVEL DIA;;;1254,10\n';

const itauCartao = 'data,lançamento,valor\n'
    '2026-11-03,LOJA FICTICIA,45.9\n'
    '2026-11-14,MERCADO FICTICIO,120.35\n'
    '2026-11-20,PAGAMENTO EFETUADO,-500\n';
