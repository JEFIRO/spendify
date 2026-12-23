// A letra do teste é um quadrado, bem mais larga que a de verdade, e acusaria
// estouro onde não há. Sem rede, a Roboto responde pela fonte do app.

import 'dart:io';

import 'package:flutter/services.dart';

Future<void> carregarLetraDeVerdade() async {
  final arquivo = File('${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  final bytes = ByteData.sublistView(arquivo.readAsBytesSync());
  for (final familia in [
    'Roboto',
    for (final peso in ['regular', '300', '500', '600', '700', '800'])
      'PlusJakartaSans_$peso',
  ]) {
    await (FontLoader(familia)..addFont(Future.value(bytes))).load();
  }
}
