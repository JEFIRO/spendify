import 'package:supabase_flutter/supabase_flutter.dart';

/// O que dizer quando o cadastro ou a troca de senha não consegue mandar o
/// e-mail.
///
/// Sem um servidor de e-mail próprio, o Supabase só escreve para a equipe do
/// projeto. A pessoa via o erro cru, em inglês, e não tinha o que fazer.
String erroDeEmail(Object erro) {
  if (erro is! AuthException) return 'Tente de novo em instantes.';
  return switch (erro.code) {
    'email_address_not_authorized' =>
      'Não conseguimos mandar e-mail para este endereço. Use "Continuar com Google".',
    'over_email_send_rate_limit' =>
      'Muitos e-mails em pouco tempo. Tente de novo mais tarde ou use "Continuar com Google".',
    'user_already_exists' || 'email_exists' =>
      'Já existe uma conta com este e-mail.',
    'weak_password' => 'Escolha uma senha mais forte.',
    'email_address_invalid' || 'validation_failed' => 'Confira o e-mail.',
    _ => erro.message,
  };
}
