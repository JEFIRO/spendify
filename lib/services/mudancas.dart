// As mudanças que a tela já mostra e o que o servidor sabe delas.
//
// Uma lista só para o app inteiro. Quem mostra lançamentos guarda o que leu do
// banco e, a cada mudança, refaz a conta por cima (model/wallet/mudanca.dart).
// Por isso Início, Contas, Cartões e a lista contam a mesma história, e uma
// falha de rede devolve todos ao mesmo lugar.
//
// Quem está na frente muda no quadro do toque. Refazer as telas de trás junto
// atrasava esse quadro: elas vêm nos seguintes, uma por quadro.

import 'dart:async';

import 'package:get/get.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/um_por_quadro.dart';

class Mudancas {
  Mudancas();

  static final instancia = Mudancas();

  /// Verdadeiro dentro da gravação de uma ação que já está na tela. O cache usa
  /// isto para não reler com pressa o que o cliente já está vendo certo.
  static bool get aTelaJaMostra => Zone.current[Mudancas] == true;

  static Future<T> gravando<T>(Future<T> Function() gravar) =>
      runZoned(gravar, zoneValues: const {Mudancas: true});

  /// Cresce a cada mudança. Quem se refaz com ela usa [aoMudar].
  int get versao => _versao;
  var _versao = 0;

  final _abertas = <void Function()>[];
  final _permanentes = <void Function()>[];

  /// Chama [refazer] a cada mudança. [telaAberta] é para quem só existe enquanto
  /// a sua tela está aberta: a última a abrir é a que o cliente vê, e é a
  /// primeira a mudar.
  Worker aoMudar(void Function() refazer, {bool telaAberta = false}) {
    final lista = telaAberta ? _abertas : _permanentes;
    lista.add(refazer);
    return Worker(() async {
      lista.remove(refazer);
      UmPorQuadro.sair(refazer);
    }, 'aoMudar');
  }

  /// A aba que veio para a frente é a que o cliente vê: passa a mudar primeiro.
  void aFrente(void Function() refazer) {
    if (_abertas.remove(refazer)) _abertas.add(refazer);
  }

  void _mudou({bool todas = false}) {
    _versao++;
    final quem = {..._abertas.reversed, ..._permanentes};
    // Sem tela aberta por cima, o que está à vista é das permanentes.
    final jaMostra = todas || _abertas.isEmpty ? quem.length : 1;
    quem.skip(jaMostra).forEach(UmPorQuadro.entrar);
    for (final refazer in quem.take(jaMostra)) {
      UmPorQuadro.sair(refazer);
      refazer();
    }
  }

  final _lista = <Mudanca>[];
  final _idNoServidor = <String, String>{};
  final _chave = <String, String>{};
  var _relogio = 0;

  /// Relógio lógico: ordena leituras e confirmações sem depender da hora.
  int agora() => ++_relogio;

  /// O que uma leitura feita em [lidoEm] ainda não traz: o que está no ar e o
  /// que foi confirmado depois dela.
  List<Mudanca> depoisDe(int lidoEm) => [
        for (final m in _lista)
          if (m.noAr || m.confirmadaEm! > lidoEm) m,
      ];

  void aplicar(Mudanca m) {
    m.confirmadaEm = null;
    if (!_lista.contains(m)) _lista.add(m);
    _mudou();
  }

  /// [comoFicaram] é a resposta do servidor, quando ela diz mais que a
  /// previsão: o id que ele criou, a fatura em que a compra caiu.
  void confirmar(Mudanca m, [List<Linha?>? comoFicaram]) {
    m.confirmadaEm = agora();
    if (comoFicaram != null) {
      for (var i = 0; i < comoFicaram.length; i++) {
        final previsto = m.linhas[i].depois?['id'];
        final gravado = comoFicaram[i]?['id'];
        if (previsto is String && gravado is String) {
          _trocarId(previsto, gravado);
        }
      }
      m.linhas = [
        for (var i = 0; i < m.linhas.length; i++)
          LinhaMudada(antes: m.linhas[i].antes, depois: comoFicaram[i]),
      ];
      _mudou();
    }
    // Uma leitura tão antiga não está mais em tela nenhuma.
    while (_lista.length > 200 && !_lista.first.noAr) {
      _lista.removeAt(0);
    }
  }

  void descartar(Mudanca m) {
    if (_lista.remove(m)) _mudou();
  }

  /// A linha que nasceu aqui como [local] ganhou outro id no banco. As mudanças
  /// que já falavam dela (um "Desfazer" à espera) passam a falar da nova.
  void _trocarId(String local, String doServidor) {
    if (local == doServidor) return;
    _idNoServidor[local] = doServidor;
    _chave[doServidor] = chaveDe(local);
    Linha? com(Linha? l) => l?['id'] == local ? {...l!, 'id': doServidor} : l;
    for (final m in _lista) {
      m.linhas = [
        for (final l in m.linhas)
          LinhaMudada(antes: com(l.antes), depois: com(l.depois)),
      ];
    }
  }

  /// O id que o banco conhece.
  String idNoServidor(String id) => _idNoServidor[id] ?? id;

  /// Uma chave que não muda quando o id muda: sem ela a lista animaria a saída
  /// e a entrada da mesma linha.
  String chaveDe(String id) => _chave[id] ?? id;

  /// Ao sair da conta: nada de um cliente pode aparecer para o próximo.
  void limpar() {
    _lista.clear();
    _idNoServidor.clear();
    _chave.clear();
    _mudou(todas: true);
  }
}

/// Faz a leitura e diz de quando ela é, no relógio das mudanças.
///
/// Vinda do cache, ela é de antes do pedido: sem saber disso, o que o cliente fez
/// nesse meio-tempo sumiria da tela.
Future<(T, int)> datado<T>(Future<T> Function() ler) async {
  final idade = IdadeDaLeitura(Mudancas.instancia.agora());
  final dados = await runZoned(() async => await ler(),
      zoneValues: {IdadeDaLeitura: idade});
  return (dados, idade.em);
}

/// A idade da leitura que está correndo. Várias consultas numa leitura só valem
/// pela mais velha.
class IdadeDaLeitura {
  IdadeDaLeitura(this.em);

  int em;

  static IdadeDaLeitura? get aqui =>
      Zone.current[IdadeDaLeitura] as IdadeDaLeitura?;

  void vale(int lidaEm) {
    if (lidaEm < em) em = lidaEm;
  }
}
