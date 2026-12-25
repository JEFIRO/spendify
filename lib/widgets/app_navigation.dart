// Os destinos da gaveta e a regra de pilha que os sustenta.
//
// O Início é a única raiz. Todo destino é empilhado por cima dele, nunca no
// lugar dele: voltar de qualquer tela leva ao Início, e só no Início o voltar
// do sistema sai do app. Antes, trocar de destino era trocar o índice de uma
// pilha indexada — a tela nova nascia sem histórico e o voltar fechava o app.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/finance/cards_screen.dart';
import 'package:spendify/view/finance/closure_screen.dart';
import 'package:spendify/view/finance/csv_import_screen.dart';
import 'package:spendify/view/finance/debts_screen.dart';
import 'package:spendify/view/finance/modelos_csv_screen.dart';
import 'package:spendify/view/finance/my_advice_screen.dart';
import 'package:spendify/view/finance/pending_screen.dart';
import 'package:spendify/view/finance/recurrences_screen.dart';
import 'package:spendify/view/finance/report_screen.dart';
import 'package:spendify/view/goals/goals_screen.dart';
import 'package:spendify/view/profile/profile_screen.dart';
import 'package:spendify/view/wallet/statistics_screen.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';

/// Um lugar para onde a gaveta leva. O ícone e o rótulo moram aqui para que
/// gaveta, pilha e testes falem do mesmo destino e não de três listas soltas.
enum DestinoApp {
  inicio(PhosphorIconsLight.house, 'Início'),
  relatorios(PhosphorIconsLight.chartBar, 'Relatórios'),
  metas(PhosphorIconsLight.wallet, 'Metas'),
  perfil(PhosphorIconsLight.user, 'Perfil'),
  receitas(PhosphorIconsLight.trendUp, 'Receitas'),
  despesas(PhosphorIconsLight.trendDown, 'Despesas'),
  transferencias(PhosphorIconsLight.arrowsLeftRight, 'Transferências'),
  extrato(PhosphorIconsLight.receipt, 'Extrato'),
  aConfirmar(PhosphorIconsLight.clockCountdown, 'A confirmar'),
  contasFixas(PhosphorIconsLight.arrowsClockwise, 'Contas fixas'),
  contas(PhosphorIconsLight.bank, 'Contas'),
  cartoes(PhosphorIconsLight.creditCard, 'Cartões e faturas'),
  dividas(PhosphorIconsLight.handCoins, 'Dívidas'),
  importarPlanilha(PhosphorIconsLight.fileCsv, 'Importar planilha'),
  modelosDePlanilha(PhosphorIconsLight.stack, 'Modelos de planilha'),
  fechamento(PhosphorIconsLight.sealCheck, 'Fechamento do mês'),
  relatorioDoMes(PhosphorIconsLight.fileText, 'Relatório do mês'),
  meuPlano(PhosphorIconsLight.handshake, 'Meu plano');

  const DestinoApp(this.icone, this.rotulo);

  final PhosphorIconData icone;
  final String rotulo;

  /// As quatro abas de Transações. São uma tela só: ir de uma a outra troca de
  /// aba, e a barra dela já tem o botão da gaveta.
  bool get ehAba => switch (this) {
        despesas || receitas || transferencias || extrato => true,
        _ => false,
      };
}

/// Um bloco da gaveta: um rótulo pequeno e os destinos que ele junta.
class GrupoDeDestinos {
  final String rotulo;
  final List<DestinoApp> destinos;

  const GrupoDeDestinos(this.rotulo, this.destinos);
}

/// A gaveta inteira, na ordem em que aparece.
const List<GrupoDeDestinos> gruposDaGaveta = [
  GrupoDeDestinos('Principal', [
    DestinoApp.inicio,
    DestinoApp.relatorios,
    DestinoApp.metas,
    DestinoApp.perfil,
  ]),
  GrupoDeDestinos('Lançamentos', [
    DestinoApp.despesas,
    DestinoApp.receitas,
    DestinoApp.transferencias,
    DestinoApp.extrato,
    DestinoApp.aConfirmar,
    DestinoApp.contasFixas,
  ]),
  GrupoDeDestinos('Minhas finanças', [
    DestinoApp.contas,
    DestinoApp.cartoes,
    DestinoApp.dividas,
  ]),
  GrupoDeDestinos('Ferramentas', [
    DestinoApp.importarPlanilha,
    DestinoApp.modelosDePlanilha,
    DestinoApp.fechamento,
    DestinoApp.relatorioDoMes,
    DestinoApp.meuPlano,
  ]),
];

/// Qual destino está por cima do Início agora. `null` é o próprio Início.
///
/// A gaveta lê isto para marcar o item da tela aberta; a pilha escreve.
final ValueNotifier<DestinoApp?> destinoAtual = ValueNotifier<DestinoApp?>(null);

/// Como trocar a aba de Transações quando ela já está aberta. A tela registra
/// ao nascer.
void Function(DestinoApp)? aoPedirAba;

/// Como voltar ao Início quando ele não está mais na pilha.
///
/// A casca registra isto ao nascer. É a rede de segurança do `PopScope`: sem
/// ela, um destino sozinho na pilha fecharia o app ao receber o voltar.
void Function()? aoPedirOInicio;

/// Como montar a gaveta do app. A casca registra; o destino empilhado usa,
/// para que a gaveta continue ao alcance de dentro de qualquer tela. Fica
/// como função para esta camada não depender da gaveta.
Widget Function()? construtorDaGaveta;

/// A tela de cada destino. Separada da pilha para que o teste empilhe telas
/// de mentira sem precisar de Supabase nem dos controladores.
Widget telaDoDestino(DestinoApp destino) {
  switch (destino) {
    case DestinoApp.inicio:
      // O Início nunca é empilhado: ele é a raiz.
      return const SizedBox.shrink();
    case DestinoApp.relatorios:
      return const StatisticsScreen();
    case DestinoApp.metas:
      return const GoalsScreen();
    case DestinoApp.perfil:
      return const ProfileScreen();
    case DestinoApp.despesas:
    case DestinoApp.receitas:
    case DestinoApp.transferencias:
    case DestinoApp.extrato:
      return TransacoesScreen(aba: destino);
    case DestinoApp.aConfirmar:
      return const PendingScreen();
    case DestinoApp.contasFixas:
      return const RecurrencesScreen();
    case DestinoApp.contas:
      return const ContasScreen();
    case DestinoApp.cartoes:
      return const CardsScreen();
    case DestinoApp.dividas:
      return const DebtsScreen();
    case DestinoApp.importarPlanilha:
      return const CsvImportScreen();
    case DestinoApp.modelosDePlanilha:
      return const ModelosCsvScreen();
    case DestinoApp.fechamento:
      return const ClosureScreen();
    case DestinoApp.relatorioDoMes:
      return const ReportScreen();
    case DestinoApp.meuPlano:
      return const MyAdviceScreen();
  }
}

/// A rota do destino aberto. É por ela, e não pelo nome, que se sabe quem saiu:
/// Transações muda de destino sem mudar de rota.
Route<void>? _rotaAtual;

/// Abre um destino mantendo o Início por baixo.
///
/// Do Início, empilha. De um destino para outro, troca no lugar: a pilha fica
/// sempre em duas rotas e o voltar continua caindo no Início. Escolher o
/// Início não empilha nada — volta para a raiz.
Future<void> abrirDestino(
  BuildContext context,
  DestinoApp destino, {
  Widget Function(DestinoApp) construir = telaDoDestino,
}) {
  final nav = Navigator.of(context);

  if (destino == DestinoApp.inicio) {
    destinoAtual.value = null;
    nav.popUntil((rota) => rota.isFirst);
    return Future<void>.value();
  }

  final anterior = destinoAtual.value;
  destinoAtual.value = destino;
  if (destino.ehAba && (anterior?.ehAba ?? false) && aoPedirAba != null) {
    aoPedirAba!(destino);
    return Future<void>.value();
  }

  final rota = MaterialPageRoute<void>(
    settings: RouteSettings(name: destino.name),
    builder: (_) => DestinoHospedado(
      destino: destino,
      gaveta: construtorDaGaveta?.call(),
      child: construir(destino),
    ),
  );

  _rotaAtual = rota;
  final aberta = anterior == null ? nav.push(rota) : nav.pushReplacement(rota);

  // Quando a tela sai da pilha, o destino deixa de ser o atual — a não ser
  // que outro já tenha tomado o lugar dela por troca.
  return aberta.whenComplete(() {
    if (identical(_rotaAtual, rota)) destinoAtual.value = null;
  });
}

/// O toque num item da gaveta: fecha a gaveta e abre o destino.
///
/// A gaveta fecha primeiro para a troca de tela acontecer com ela já saindo,
/// e não por baixo dela. Escolher a tela em que já se está só fecha.
void aoTocarNoDestino(
  BuildContext context,
  DestinoApp destino, {
  Widget Function(DestinoApp) construir = telaDoDestino,
}) {
  Navigator.of(context).pop();
  if (destino == (destinoAtual.value ?? DestinoApp.inicio)) return;
  abrirDestino(context, destino, construir: construir);
}

/// A casca de um destino: a gaveta continua ao alcance e o voltar nunca
/// fecha o app por engano.
class DestinoHospedado extends StatefulWidget {
  final DestinoApp destino;
  final Widget child;

  /// A gaveta do app. Fica fora do construtor padrão para o teste poder
  /// hospedar um destino sem montar a gaveta inteira.
  final Widget? gaveta;

  const DestinoHospedado({
    super.key,
    required this.destino,
    required this.child,
    this.gaveta,
  });

  @override
  State<DestinoHospedado> createState() => _DestinoHospedadoState();
}

class _DestinoHospedadoState extends State<DestinoHospedado> {
  final GlobalKey<ScaffoldState> _casca = GlobalKey<ScaffoldState>();

  void _aoVoltar(bool saiu, Object? _) {
    if (saiu) return;

    // Com a gaveta aberta, o voltar só a fecha: é o que o Android faz em
    // qualquer app, e `canPop: false` intercepta até isso.
    final casca = _casca.currentState;
    if (casca != null && casca.isDrawerOpen) {
      Navigator.of(context).pop();
      return;
    }

    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }

    // Último caso: este destino ficou sozinho na pilha. Voltar devolve o
    // Início em vez de fechar o app.
    aoPedirOInicio?.call();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _aoVoltar,
      // Transações é o próprio Scaffold, com a gaveta: com um segundo por fora,
      // os avisos sairiam por cima da barra de abas e do "+".
      child: widget.destino.ehAba ? widget.child : Scaffold(
        key: _casca,
        backgroundColor: Colors.transparent,
        drawer: widget.gaveta,
        resizeToAvoidBottomInset: false,
        body: widget.gaveta == null
            ? widget.child
            : Stack(
                children: [
                  widget.child,
                  // Na navegação por gestos o arrasto da borda pertence ao
                  // sistema: de dentro de um destino a gaveta não teria como
                  // ser aberta, e trocar de destino viraria voltar ao Início
                  // antes. O botão fica à esquerda porque a direita é de quem
                  // a tela quiser pôr lá.
                  Positioned(
                    left: AppDimens.spaceLG,
                    bottom: AppDimens.spaceLG,
                    child: SafeArea(child: _BotaoDaGaveta(casca: _casca)),
                  ),
                ],
              ),
      ),
    );
  }
}

/// O jeito de chamar a gaveta de dentro de um destino empilhado.
class _BotaoDaGaveta extends StatelessWidget {
  final GlobalKey<ScaffoldState> casca;

  const _BotaoDaGaveta({required this.casca});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    return Material(
      color: cores.surface,
      shape: CircleBorder(side: BorderSide(color: cores.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          casca.currentState?.openDrawer();
        },
        child: Tooltip(
          message: 'Abrir o menu',
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: PhosphorIcon(
                PhosphorIconsLight.list,
                size: AppDimens.iconLG,
                color: cores.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
