import 'package:flutter/material.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/privacy_controller.dart';

/// O texto da política, dentro do app.
///
/// Estava faltando: a tela pedia aceite de um documento que não dava para
/// ler. Um aceite assim não é consentimento, é um botão.
///
/// O texto mora aqui, e não num link para um site, porque a família precisa
/// conseguir ler isto sem internet e porque um link que um dia quebra
/// transforma o consentimento registrado em referência a lugar nenhum. Ao
/// mudar qualquer parágrafo, mude `versaoDosTextos` junto: senão o registro
/// de consentimento aponta para algo que o cliente nunca leu.
class PoliticaPrivacidadeScreen extends StatelessWidget {
  const PoliticaPrivacidadeScreen({super.key});

  static const secoes = <(String, String)>[
    (
      'O que guardamos',
      'As movimentações que você registra, suas contas, cartões, dívidas e '
          'contas fixas, e o fechamento de cada mês. Seu nome e e-mail, para '
          'identificar a conta.'
    ),
    (
      'O que NÃO guardamos',
      'O áudio dos lançamentos por voz: o app recebe só o texto. Quem '
          'transforma a fala em texto é o serviço de voz do celular (em geral, '
          'o do Google), que pode enviar o áudio pela internet para isso. '
          'Sua senha, que fica com o provedor de login, não conosco. E este '
          'app não lê os seus SMS.'
    ),
    (
      'Dados de diagnóstico do piloto',
      'Enquanto o app está em teste, e só se você aceitar o termo de '
          'participação, registramos como ele se comporta: telas abertas, '
          'tempos, ações e se deram certo, erros, modelo do aparelho, versões '
          'e tipo de conexão. Nunca valores exatos, descrições, nomes, '
          'áudio, senha, e-mail ou localização. A base é o seu '
          'consentimento, e a finalidade é corrigir falhas. Ficam guardados '
          'por 90 dias, sob um código e não sob o seu nome; depois restam só '
          'totais. Quando você reporta um problema, vai também o que você '
          'escreveu e a imagem que anexou, depois de revisar.'
    ),
    (
      'Quem pode ver',
      'Você. E o profissional vinculado à sua conta, se você tiver autorizado '
          'o acompanhamento — e só os seus dados, nunca os de outra família. '
          'Os dados de diagnóstico são vistos só por quem desenvolve o app, e '
          'cada consulta fica registrada. '
          'O administrador do sistema gerencia contas e planos e NÃO enxerga '
          'detalhe financeiro de ninguém. Isso não é promessa de texto: é '
          'regra no banco de dados, verificada por teste automático.'
    ),
    (
      'Por quanto tempo',
      'Enquanto a conta existir. Quando você excluir a conta, os dados são '
          'apagados junto, sem cópia para recuperar. Os dados de diagnóstico '
          'duram 90 dias.'
    ),
    (
      'O que você pode fazer a qualquer momento',
      'Exportar tudo o que temos sobre você, em JSON e em planilha. Excluir a '
          'conta e os dados. Desligar qualquer aviso. Desligar o diagnóstico '
          'do piloto, ver, exportar e apagar o que ele enviou. Tudo em '
          'Privacidade e dados, sem precisar pedir a ninguém.'
    ),
    (
      'Registro das ações',
      'Ações sensíveis — aprovar um mês, exportar dados, aceitar um termo — '
          'ficam registradas com quem fez e quando. Pelo app, ninguém altera '
          'nem apaga esse registro: é o que permite conferir depois o que '
          'aconteceu. Ele é apagado junto quando você exclui a conta.'
    ),
    (
      'O que este app não é',
      'Não é consultoria de investimento e não vende produto financeiro. O '
          'relatório organiza os dados que você mesmo registrou; quando não '
          'tiver passado pela revisão de um profissional, ele diz isso em '
          'cima da primeira página.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Política de privacidade',
            style: TextStyle(
                color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          Text('Versão $versaoDosTextos',
              style: TextStyle(color: textMuted, fontSize: 12)),
          const SizedBox(height: 24),
          for (final (titulo, corpo) in secoes) ...[
            Text(titulo,
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(corpo,
                style: TextStyle(
                    color: textMuted, fontSize: 14, height: 1.55)),
            const SizedBox(height: 26),
          ],
        ],
      ),
    );
  }
}
