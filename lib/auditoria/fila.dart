// A fila de eventos, em disco.
//
// Um arquivo é um lote: a primeira linha é o contexto (sessão, aparelho,
// versão) e cada linha seguinte é um evento. O arquivo só some depois que o
// servidor confirma, então queda de rede, fechamento e reinício não perdem
// nada. Reenvio não duplica: o servidor deduplica pelo id do evento.
//
// Erros vão para arquivos próprios ("e-"), gravados na hora e nunca
// descartados. O resto ("n-") tem limite de tamanho e perde o mais antigo.

import 'dart:convert';
import 'dart:io';

class Lote {
  const Lote(this.arquivo, this.contexto, this.eventos);

  final File arquivo;
  final Map<String, Object?> contexto;
  final List<Map<String, Object?>> eventos;
}

class FilaEmDisco {
  FilaEmDisco(
    this.pasta, {
    this.eventosPorLote = 100,
    this.limiteDeBytes = 5 * 1024 * 1024,
  });

  final Directory pasta;
  final int eventosPorLote;

  /// Só dos lotes comuns. Os de erro não contam nem caem.
  final int limiteDeBytes;

  File? _comum;
  int _noComum = 0;
  Object? _sessaoDoComum;
  File? _deErro;
  int _noDeErro = 0;
  Object? _sessaoDoErro;
  int _ordem = 0;
  Future<void> _gravando = Future.value();

  File _novo(String prefixo) {
    // O nome ordena por chegada, inclusive entre aberturas do app.
    final quando = DateTime.now().microsecondsSinceEpoch;
    final n = (_ordem++).toString().padLeft(4, '0');
    return File('${pasta.path}/$prefixo-$quando-$n.jsonl');
  }

  /// Grava sem segurar quem chamou. As gravações acontecem na ordem.
  Future<void> gravar(Map<String, Object?> contexto, List<String> linhas) {
    if (linhas.isEmpty) return _gravando;
    return _gravando = _gravando.then((_) async {
      // Sessão nova, lote novo: o cabeçalho vale para o arquivo inteiro.
      if (_sessaoDoComum != contexto['sessao']) {
        _comum = null;
        _noComum = 0;
        _sessaoDoComum = contexto['sessao'];
      }
      final novo = _comum == null;
      final arquivo = _comum ??= _novo('n');
      _noComum += linhas.length;
      if (_noComum >= eventosPorLote) {
        _comum = null;
        _noComum = 0;
      }
      await pasta.create(recursive: true);
      await arquivo.writeAsString(
        [if (novo) jsonEncode(contexto), ...linhas, ''].join('\n'),
        mode: FileMode.append,
      );
      if (_comum == null) await _aparar();
    }).catchError((Object _) {
      // Disco cheio ou pasta apagada: auditar não derruba o app.
    });
  }

  /// Grava e só volta com o dado no disco. É o caminho dos erros: o app pode
  /// morrer na linha seguinte.
  void gravarJa(Map<String, Object?> contexto, String linha) {
    try {
      if (_sessaoDoErro != contexto['sessao']) _soltarErros();
      _sessaoDoErro = contexto['sessao'];
      final novo = _deErro == null;
      final arquivo = _deErro ??= _novo('e');
      pasta.createSync(recursive: true);
      arquivo.writeAsStringSync(
        [if (novo) jsonEncode(contexto), linha, ''].join('\n'),
        mode: FileMode.append,
        flush: true,
      );
      if (++_noDeErro >= 20) _soltarErros();
    } catch (_) {
      _soltarErros();
    }
  }

  void _soltarErros() {
    _deErro = null;
    _noDeErro = 0;
  }

  /// Encerra os lotes abertos. O próximo evento começa um arquivo novo.
  ///
  /// Entra na ordem das gravações: fechar no meio de uma mandaria e apagaria um
  /// arquivo que ainda está sendo escrito.
  Future<void> fechar() {
    _soltarErros();
    return _gravando = _gravando.then((_) {
      _comum = null;
      _noComum = 0;
    });
  }

  Future<List<File>> _arquivos() async {
    if (!await pasta.exists()) return [];
    return [
      await for (final f in pasta.list())
        if (f is File && f.path.endsWith('.jsonl')) f,
    ];
  }

  static String _nome(File f) => f.uri.pathSegments.last;

  /// Os lotes prontos para enviar: erros primeiro, depois por ordem de chegada.
  ///
  /// Também entra na ordem das gravações: um lote pela metade não está pronto.
  Future<List<File>> prontos() {
    final lista = _gravando.then((_) async {
      final todos = await _arquivos();
      // Depois de listar: um erro pode ter aberto o seu lote nesse meio-tempo.
      final abertos = {_comum?.path, _deErro?.path};
      return todos
          .where((f) =>
              !abertos.any((a) => a != null && a.endsWith(_nome(f))))
          .toList()
        ..sort((a, b) => _nome(a).compareTo(_nome(b)));
    });
    _gravando = lista.then<void>((_) {}, onError: (Object _) {});
    return lista;
  }

  /// Lê um lote. Linha cortada no meio por uma queda é pulada; sem contexto o
  /// lote não serve e volta nulo.
  Future<Lote?> ler(File arquivo) async {
    final linhas = <Map<String, Object?>>[];
    final bytes = await arquivo.readAsBytes();
    for (final l in utf8.decode(bytes, allowMalformed: true).split('\n')) {
      if (l.isEmpty) continue;
      try {
        linhas.add((jsonDecode(l) as Map).cast<String, Object?>());
      } catch (_) {
        if (linhas.isEmpty) return null;
      }
    }
    if (linhas.isEmpty || !linhas.first.containsKey('sessao')) return null;
    return Lote(arquivo, linhas.first, linhas.sublist(1));
  }

  Future<void> apagar(File f) async {
    try {
      await f.delete();
    } on FileSystemException {
      // Já saiu.
    }
  }

  /// O servidor recusou o conteúdo: sai da frente dos outros, mas fica no
  /// aparelho para exame.
  Future<void> isolar(File f) async {
    try {
      await f.rename('${f.path}.recusado');
    } on FileSystemException {
      await apagar(f);
    }
  }

  /// Esvazia tudo, inclusive o que estava sendo gravado.
  Future<void> esvaziar() async {
    await fechar();
    for (var vez = 1;; vez++) {
      try {
        if (await pasta.exists()) await pasta.delete(recursive: true);
        return;
      } on FileSystemException {
        // Um envio que ainda não parou está com um dos lotes na mão.
        if (vez == 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
  }

  Future<int> bytes() async {
    var total = 0;
    for (final f in await _arquivos()) {
      total += await f.length();
    }
    return total;
  }

  Future<void> _aparar() async {
    final comuns = (await _arquivos())
        .where((f) => _nome(f).startsWith('n-'))
        .toList()
      ..sort((a, b) => _nome(a).compareTo(_nome(b)));
    final tamanhos = [for (final f in comuns) await f.length()];
    var total = tamanhos.fold(0, (a, b) => a + b);
    for (var i = 0; total > limiteDeBytes && i < comuns.length - 1; i++) {
      await apagar(comuns[i]);
      total -= tamanhos[i];
    }
  }
}

/// O log que fica só no aparelho, para o cliente exportar se quiser.
///
/// Quatro pedaços de até 512 kB: o atual em texto e os três anteriores
/// comprimidos.
class LogLocal {
  LogLocal(this.pasta, {this.tamanhoDoPedaco = 512 * 1024});

  final Directory pasta;
  final int tamanhoDoPedaco;
  Future<void> _gravando = Future.value();

  File get _atual => File('${pasta.path}/atual.log');
  File _antigo(int n) => File('${pasta.path}/antigo-$n.log.gz');

  Future<void> terminar() => _gravando;

  Future<void> gravar(List<String> linhas) {
    if (linhas.isEmpty) return _gravando;
    return _gravando = _gravando.then((_) async {
      await pasta.create(recursive: true);
      await _atual.writeAsString('${linhas.join('\n')}\n',
          mode: FileMode.append);
      if (await _atual.length() > tamanhoDoPedaco) await _girar();
    }).catchError((Object _) {});
  }

  Future<void> _girar() async {
    if (await _antigo(3).exists()) await _antigo(3).delete();
    for (var n = 2; n > 0; n--) {
      if (await _antigo(n).exists()) {
        await _antigo(n).rename(_antigo(n + 1).path);
      }
    }
    await _atual
        .openRead()
        .transform(gzip.encoder)
        .pipe(_antigo(1).openWrite());
    await _atual.delete();
  }

  /// Tudo o que o log tem, do mais antigo ao mais novo.
  Future<String> ler() async {
    await _gravando;
    final partes = <String>[];
    for (var n = 3; n > 0; n--) {
      if (await _antigo(n).exists()) {
        partes.add(utf8.decode(gzip.decode(await _antigo(n).readAsBytes()),
            allowMalformed: true));
      }
    }
    if (await _atual.exists()) partes.add(await _atual.readAsString());
    return partes.join();
  }

  Future<void> esvaziar() async {
    await _gravando;
    if (await pasta.exists()) await pasta.delete(recursive: true);
  }
}
