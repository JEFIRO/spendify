// BUG-26: quem se cadastrava por e-mail via o erro cru do Supabase, em inglês.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/erro_de_email.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('e-mail que o Supabase não atende: diz o que fazer', () {
    final texto = erroDeEmail(AuthApiException(
        'Email address "a@b.com" cannot be used as it is not authorized',
        statusCode: '400',
        code: 'email_address_not_authorized'));
    expect(texto, contains('Continuar com Google'));
    expect(texto, isNot(contains('authorized')));
  });

  test('conta que já existe e limite de envio, em português', () {
    expect(erroDeEmail(AuthException('x', code: 'user_already_exists')),
        'Já existe uma conta com este e-mail.');
    expect(
        erroDeEmail(
            AuthException('x', code: 'over_email_send_rate_limit')),
        contains('mais tarde'));
  });

  test('erro de rede não mostra o texto técnico', () {
    expect(erroDeEmail(Exception('SocketException: ...')),
        'Tente de novo em instantes.');
  });
}
