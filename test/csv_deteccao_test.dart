// A planilha de cada banco lida sem perguntar nada, e o que nunca pode virar
// despesa ou receita.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/csv/formato_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';
import 'package:spendify/model/csv/modelos_prontos.dart';
import 'package:spendify/model/csv/natureza_csv.dart';
import 'package:spendify/services/csv_import_service.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';

import 'apoio/planilhas.dart';

void main() {
  group('valor e data de cada banco', () {
    test('o D e o C do fim, e o sinal depois do número', () {
      expect(CsvImportService.parseValor('45,90 D'), -45.90);
      expect(CsvImportService.parseValor('45,90 C'), 45.90);
      expect(CsvImportService.parseValor('45,90-'), -45.90);
      expect(CsvImportService.parseValor('+45,90'), 45.90);
      expect(CsvImportService.parseValor('\u221245,90'), -45.90);
      expect(CsvImportService.parseValor('1e5'), isNull);
      expect(CsvImportService.parseValor('NaN'), isNull);
    });

    test('o formato escolhido decide os três dígitos', () {
      expect(CsvImportService.parseValor('1.500', FormatoDeNumero.americano),
          1.5);
      expect(CsvImportService.parseValor('1.500', FormatoDeNumero.brasileiro),
          1500);
    });

    test('data sem barra, com hora e com o mês por extenso', () {
      final dia = DateTime(2026, 11, 3);
      for (final s in [
        '20261103',
        '03/11/2026 14:32',
        '2026-11-03T14:32:10Z',
        '03 nov 2026',
        '03/nov/26',
        '03-11-26',
      ]) {
        expect(CsvImportService.parseData(s), dia, reason: s);
      }
    });

    test('mês primeiro só quando o arquivo prova', () {
      const cabeca = 'Date,Description,Amount\n';
      final eua = lerTexto('${cabeca}11/03/2026,A,-1.00\n11/25/2026,B,-1.00\n');
      expect(eua.linhas.first.data, DateTime(2026, 11, 3));
      final duvida = lerTexto('${cabeca}11/03/2026,A,-1.00\n');
      expect(duvida.linhas.first.data, DateTime(2026, 3, 11));
    });
  });

  group('assinatura', () {
    final bancos = <String, (String, List<(double, String)>)>{
      'mercado_pago': (
        mercadoPago,
        [
          (50, 'Transferência Pix recebida Fulano'),
          (-30, 'Pagamento com QR Pix Loja'),
        ]
      ),
      'inter_conta': (
        inter,
        [
          (-1050.75, 'Pix enviado - Loja Ficticia'),
          (2000, 'Pix recebido - Pessoa Ficticia'),
        ]
      ),
      'bradesco_conta': (
        bradesco,
        [(250, 'PIX RECEBIDO'), (-120.35, 'CONTA DE LUZ')]
      ),
      'bb_conta': (
        bancoDoBrasil,
        [
          (-45.90, 'Pix - Enviado - 03/11 10:00 LOJA FICTICIA'),
          (300, 'Pix - Recebido - 14/11 11:00 PESSOA FICTICIA'),
        ]
      ),
      'caixa_conta': (caixa, [(-45.90, 'PIX ENVIADO'), (300, 'CRED PIX')]),
      'c6_conta': (
        c6Conta,
        [
          (-45.90, 'Pix enviado - LOJA FICTICIA'),
          (300, 'Pix recebido - PESSOA FICTICIA'),
        ]
      ),
      'santander_conta': (
        santander,
        [(-45.90, 'PIX ENVIADO LOJA FICTICIA'), (300, 'PIX RECEBIDO')]
      ),
      'itau_conta': (
        itauConta,
        [(-45.90, 'PIX TRANSF LOJA'), (300, 'TED RECEBIDA')]
      ),
    };

    for (final MapEntry(key: id, value: (texto, esperado)) in bancos.entries) {
      test(modeloPronto(id)!.nome, () {
        final r = lerBytes(latin1.encode(texto));
        expect(r.modeloId, id);
        expect(r.origem, OrigemDoModelo.pronto);
        expect(r.linhas.map((l) => (l.valor, l.descricao)), esperado);
        for (final l in r.linhas) {
          expect((l.data.year, l.data.month), (2026, 11));
        }
        expect(r.ignoradas.map((i) => i.motivo),
            everyElement(anyOf(MotivoCsv.saldo, MotivoCsv.data)));
      });
    }

    test('Nubank, conta corrente', () {
      final r = lerTexto(nubankConta);
      expect(r.modeloId, 'nubank_conta');
      expect(r.linhas.map((l) => (l.valor, l.natureza)), [
        (-26.04, NaturezaCsv.despesa),
        (1500, NaturezaCsv.receita),
        (200, NaturezaCsv.transferencia),
        (-350.10, NaturezaCsv.transferencia),
        (-12.50, NaturezaCsv.despesa),
      ]);
      expect(r.linhas.where((l) => l.pagamentoDeFatura), hasLength(1));
    });

    test('faturas: compra sai, estorno entra, pagamento fica de fora', () {
      final nu = lerTexto(nubankCartao, fatura: true);
      expect(nu.modeloId, 'nubank_cartao');
      expect(nu.linhas.map((l) => l.valor), [-25.90, -80, 10, -12]);
      expect(nu.ignoradas.single.motivo, MotivoCsv.fatura);

      final itau = lerTexto(itauCartao, fatura: true);
      expect(itau.modeloId, 'itau_cartao');
      expect(itau.linhas.map((l) => l.valor), [-45.9, -120.35]);

      final c6 = lerTexto(c6Cartao, fatura: true);
      expect(c6.modeloId, 'c6_cartao');
      expect(c6.linhas.map((l) => l.valor), [-45.9, -100]);
    });

    test('todo modelo pronto lê o próprio cabeçalho e tem banco no catálogo',
        () {
      expect({for (final m in modelosProntos) m.id},
          hasLength(modelosProntos.length));
      for (final m in modelosProntos) {
        expect(m.casa(m.titulos.keys.toList()), isTrue, reason: m.id);
        expect(m.formato.completo, isTrue, reason: m.id);
        expect(BankCatalog.porId(m.bancoId), isNotNull, reason: m.bancoId);
      }
    });
  });

  group('sem modelo', () {
    test('sem cabeçalho, pelo que há nas células', () {
      final r = lerTexto('05/10/2026;001234;Mercado Dia;-152,40;800,00\n'
          '07/10/2026;001235;Salário;3.500,00;4.300,00\n');
      expect(r.cabecalho, isNull);
      expect(r.linhas.map((l) => (l.valor, l.descricao)),
          [(-152.40, 'Mercado Dia'), (3500, 'Salário')]);
    });

    test('débito e crédito em colunas separadas', () {
      final r = lerTexto('Data;Descrição;Débito;Crédito\n'
          '05/10/2026;Mercado;152,40;\n'
          '07/10/2026;Salário;;3.500,00\n'
          '08/10/2026;Água;60,00\n');
      expect(r.linhas.map((l) => l.valor), [-152.40, 3500, -60]);
    });

    test('sinais invertidos', () {
      final r = lerTexto(
          'Data;Descrição;Valor\n05/10/2026;Mercado;152,40\n',
          ajuste: const FormatoCsv(inverterSinais: true));
      expect(r.linhas.single.valor, -152.40);
      expect(r.linhas.single.natureza, NaturezaCsv.despesa);
    });

    test('avisa quando nada saiu da conta', () {
      final r = lerTexto('Data;Descrição;Valor\n'
          '${[for (var i = 1; i < 7; i++) '0$i/10/2026;Compra $i;10,00'].join('\n')}');
      expect(r.tudoPositivo, isTrue);
    });

    test('pular linhas, ignorar textos e trocar o separador', () {
      final r = lerTexto(
        'Data,Valor\nlixo\nDia|O quê|Quanto\n'
        '05/10/2026|Mercado|-10,00\n06/10/2026|Tarifa zero|-1,00\n',
        ajuste: const FormatoCsv(
          separador: '|',
          linhasAPular: 2,
          ignorarSeContem: ['tarifa ZERO'],
        ),
      );
      expect(r.cabecalho, ['Dia', 'O quê', 'Quanto']);
      expect(r.linhas.single.descricao, 'Mercado');
      expect(r.ignoradas.single.motivo, MotivoCsv.texto);
    });

    test('arquivo sem tabela não trava nem inventa', () {
      for (final t in ['', '\n\n', 'só um texto', ';;;\n;;;', '"']) {
        final r = lerTexto(t);
        expect(r.linhas, isEmpty, reason: t);
      }
    });

    test('valor muito acima do resto e data no futuro são apontados', () {
      final r = lerTexto('Data;Descrição;Valor\n'
          '${[for (var i = 0; i < 12; i++) '05/10/2026;Compra $i;-20,00'].join('\n')}\n'
          '06/10/2026;Digitado errado;-50.000,00\n'
          '01/02/2027;Parcela;-20,00\n');
      expect(
          r.linhas.where((l) => l.suspeita != null).map((l) => l.suspeita),
          [SuspeitaCsv.valorAlto, SuspeitaCsv.dataFutura]);
    });
  });

  group('o que é cada linha', () {
    NaturezaCsv de(String texto, String valor) =>
        lerTexto('Data;Descrição;Valor\n05/10/2026;$texto;$valor\n')
            .linhas
            .single
            .natureza;

    test('dinheiro entre contas da mesma pessoa é transferência', () {
      for (final t in [
        'Resgate RDB',
        'Aplicação RDB',
        'APLICACAO CDB',
        'Pix entre contas',
        'TED mesma titularidade',
        'Transferência para poupança',
        'Dinheiro guardado',
      ]) {
        expect(de(t, '-100,00'), NaturezaCsv.transferencia, reason: t);
        expect(de(t, '100,00'), NaturezaCsv.transferencia, reason: t);
      }
    });

    test('pagamento de fatura de cartão é transferência, nunca despesa', () {
      for (final t in [
        'Pagamento de fatura',
        'PAGTO FATURA CARTAO',
        'Pagamento fatura Nubank',
        'PGTO CARTAO DE CREDITO',
        'DEB AUT CARTAO CRED',
      ]) {
        expect(de(t, '-500,00'), NaturezaCsv.transferencia, reason: t);
      }
    });

    test('o que só parece transferência continua despesa ou receita', () {
      for (final t in [
        'Pagamento fatura CEMIG',
        'Fatura de energia',
        'Transferência enviada pelo Pix - Fulano',
        'Compra no cartão de crédito',
        'Aplicação de película',
        'Resgate de guincho',
      ]) {
        expect(de(t, '-50,00'), NaturezaCsv.despesa, reason: t);
      }
      expect(de('Rendimento da poupança', '3,00'), NaturezaCsv.receita);
    });

    test('recusado, falhou, estornado ou não efetuado nunca vira despesa', () {
      for (final t in [
        'Pagamento recusado',
        'Pix não efetuado',
        'Transferência falhou',
        'Compra estornada',
        'Pix não foi realizado',
        'Boleto não autorizado',
      ]) {
        final r = lerTexto('Data;Descrição;Valor\n05/10/2026;$t;-50,00\n');
        expect(r.linhas, isEmpty, reason: t);
        expect(r.ignoradas.single.motivo, MotivoCsv.naoAconteceu, reason: t);
      }
      // O dinheiro que voltou é entrada de verdade.
      expect(de('Pix estornado', '50,00'), NaturezaCsv.receita);
    });
  });

  group('categoria', () {
    const texto = 'Data;Descrição;Valor;Categoria\n'
        '05/10/2026;IFOOD *LOJA;-10,00;\n'
        '05/10/2026;Banca da Ana;-10,00;\n'
        '05/10/2026;Qualquer;-10,00;lazer\n'
        '05/10/2026;Sem pista;-10,00;Inexistente\n';

    test('histórico da pessoa, coluna do arquivo e nome do lugar', () {
      final r = lerTexto(texto, categorias: [
        'Alimentação', 'Lazer', 'Mercado', 'Outros', //
      ], historico: {
        chaveDoHistorico('banca da ana', despesa: true): 'Mercado',
      });
      expect(r.linhas.map((l) => l.categoria),
          ['Alimentação', 'Mercado', 'Lazer', 'Outros']);
    });

    test('a regra do modelo manda, e só vale categoria que existe', () {
      final r = lerTexto(texto,
          categorias: ['Lazer', 'Outros'],
          ajuste: const FormatoCsv(regras: [
            RegraDeCategoria('ifood', 'Lazer'),
            RegraDeCategoria('banca', 'Não tenho esta'),
          ]));
      expect(r.linhas.map((l) => l.categoria),
          ['Lazer', 'Outros', 'Lazer', 'Outros']);
    });
  });

  group('identidade da linha', () {
    LinhaCsv uma(String desc, {String destino = 'c1', String id = '1'}) =>
        lerTexto('Data;Descrição;Valor;Identificador\n'
                '05/10/2026;$desc;-10,00;$id\n',
                destino: destino)
            .linhas
            .single;

    test('maiúsculas, espaços e acentos não mudam a marca', () {
      expect(uma('PADARIA  SAO JOSE').hash, uma('Padaria São José').hash);
    });

    test('conta e identificador mudam', () {
      expect(uma('A').hash, isNot(uma('A', destino: 'c2').hash));
      expect(uma('A').hash, isNot(uma('A', id: '2').hash));
      // A antiga não conhecia nenhum dos dois.
      expect(uma('A').hashAntiga, uma('A', destino: 'c2', id: '2').hashAntiga);
    });

    test('linhas iguais no mesmo arquivo são movimentações diferentes', () {
      const t = 'Data;Descrição;Valor\n'
          '05/10/2026;Passagem;-5,00\n05/10/2026;Passagem;-5,00\n';
      final a = lerTexto(t).linhas, b = lerTexto(t).linhas;
      expect(a[0].hash, isNot(a[1].hash));
      expect(a.map((l) => l.hash), b.map((l) => l.hash));
    });
  });
}
