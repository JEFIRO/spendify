import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/main.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';

/// O texto do termo. Mudou um parágrafo, muda `versaoDoTermo` junto: é ela que
/// fica no registro do aceite. A cópia de docs/AUDITORIA_TELEMETRIA.md é
/// conferida por teste.
const textoDoTermo = <(String, String)>[
  (
    'Para quê',
    'Este app está em teste. Com os dados de uso, conseguimos ver onde ele '
        'falha ou demora no seu aparelho e corrigir. Eles não servem para '
        'propaganda e não são vendidos.'
  ),
  (
    'O que é coletado',
    'As telas que você abre e quanto tempo levam para carregar. As ações que '
        'você faz (por exemplo, "salvar despesa"), quanto demoram e se deram '
        'certo. Os erros do app. O modelo do aparelho, a versão do Android e a '
        'do app, o tipo de conexão e as permissões que você deu ou negou.'
  ),
  (
    'O que nunca é coletado',
    'Valores exatos, saldos e limites: no máximo uma faixa, como "100 a 500". '
        'Descrições e nomes de contas, cartões e categorias. Texto de SMS, '
        'áudio e conteúdo de planilha. Senha, e-mail, telefone, seu nome, '
        'localização, contatos e capturas de tela.'
  ),
  (
    'Por quanto tempo',
    'Noventa dias. Depois disso ficam só totais, sem ligação com você.'
  ),
  (
    'Quem vê',
    'Só a equipe que desenvolve o app. Os dados ficam sob um código, e não sob '
        'o seu nome, e cada consulta a eles fica registrada.'
  ),
  (
    'Como desligar',
    'Em Perfil, Privacidade e dados. A coleta para na hora, e o app continua '
        'funcionando igual. Lá você também vê, exporta e apaga o que já foi '
        'enviado.'
  ),
];

var _aberto = false;

/// Mostra o termo a quem ainda não respondeu a esta versão, e só volta depois
/// da resposta. Fechar sem responder deixa a pergunta para a próxima abertura.
Future<void> pedirTermoSePreciso() async {
  if (!AuditLogger.iniciado || _aberto) return;
  AuditLogger.encerrarAcao();
  await AuditLogger.trocarConta(supabaseC.auth.currentUser?.id);
  final c = AuditLogger.consentimento;
  if (c == null) return;
  await c.procurarNoServidor();
  if (c.estado != Participacao.semResposta) return;
  _aberto = true;
  try {
    await Get.to<void>(() => const TermoDoPilotoScreen());
  } finally {
    _aberto = false;
  }
}

class TermoDoPilotoScreen extends StatefulWidget {
  const TermoDoPilotoScreen({super.key});

  @override
  State<TermoDoPilotoScreen> createState() => _TermoDoPilotoScreenState();
}

class _TermoDoPilotoScreenState extends State<TermoDoPilotoScreen> {
  bool _respondendo = false;

  Future<void> _responder(Future<void> Function() resposta) async {
    if (_respondendo) return;
    setState(() => _respondendo = true);
    await resposta();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cores.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                    AppDimens.spaceXXXL, AppDimens.spaceXL, AppDimens.spaceXL),
                children: [
                  Text('Termo de participação no piloto',
                      style: AppTypography.heading1(cores.onSurface)),
                  const SizedBox(height: AppDimens.spaceSM),
                  Text('Participar é opcional. Versão $versaoDoTermo.',
                      style: AppTypography.body(cores.onSurfaceVariant)),
                  const SizedBox(height: AppDimens.spaceXXL),
                  for (final (titulo, corpo) in textoDoTermo) ...[
                    Text(titulo,
                        style: AppTypography.bodySemiBold(cores.onSurface)),
                    const SizedBox(height: AppDimens.spaceXS),
                    Text(corpo,
                        style: AppTypography.body(cores.onSurfaceVariant)),
                    const SizedBox(height: AppDimens.spaceXL),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () =>
                          Get.to(() => const PoliticaPrivacidadeScreen()),
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      child: const Text('Ler a política de privacidade'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                  AppDimens.spaceMD, AppDimens.spaceXL, AppDimens.spaceLG),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: _respondendo
                        ? null
                        : () => _responder(AuditLogger.aceitarTermo),
                    style: FilledButton.styleFrom(
                        minimumSize:
                            const Size.fromHeight(AppDimens.buttonHeight)),
                    child: const Text('Aceitar e participar'),
                  ),
                  const SizedBox(height: AppDimens.spaceSM),
                  TextButton(
                    onPressed: _respondendo
                        ? null
                        : () => _responder(AuditLogger.recusarTermo),
                    style: TextButton.styleFrom(
                        minimumSize:
                            const Size.fromHeight(AppDimens.buttonHeight)),
                    child: const Text('Agora não'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
