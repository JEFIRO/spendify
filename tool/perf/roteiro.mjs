// O inventário de telas e fluxos e o roteiro que os mede.
//
// Cada passo é um objeto que integration_test/roteiro_test.dart sabe executar.
// `antes` é preparo e não entra na conta; `gesto` é o toque medido; um passo sem
// `etapa` só prepara. Todo item percorre a mesma lista: abrir a frio, voltar,
// abrir a quente, abrir contando rebuilds, trocar de mês, ação principal,
// rolagem de 5 s, folhas e diálogos.

const linhas = `
1|Abrir o app com sessão (vinheta e sincronização inicial)|lib/controller/splash/splash_controller.dart|ícone do app
2|Primeira abertura: vinheta e boas-vindas|lib/view/landing|ícone do app, sem sessão
3|Entrar|lib/view/auth/login_screen.dart|Boas-vindas › Começar
4|Criar conta|lib/view/auth/register_screen.dart|nenhum caminho hoje
5|Esqueci a senha|lib/view/auth/forgot_password_screen.dart|nenhum caminho hoje
6|Primeiros passos (onboarding)|lib/view/onboarding/onboarding_screen.dart|primeiro acesso
7|Diagnóstico|lib/view/diagnosis/diagnosis_screen.dart|depois dos primeiros passos
8|Política de privacidade|lib/view/profile/politica_privacidade.dart|Privacidade e dados › Ler a política
9|Menu lateral|lib/widgets/app_drawer.dart|Início › menu
10|Leque do botão +|lib/widgets/bottom_navigation.dart|Início › +
11|Início (Visão geral, contas, cartões, economia, últimas despesas, categorias)|lib/view/home/home_screen.dart|raiz do app
12|Seletor de mês|lib/view/monthly/month_picker_sheet.dart|Início › nome do mês
13|Folha de transações|lib/view/home/components/transactions_sheet.dart|Início › Economia mensal
14|Tendência da categoria|lib/view/home/components/category_trend_sheet.dart|Início › Despesas por categoria
15|Tags da categoria|lib/view/home/components/category_trend_sheet.dart|Início › Despesas por categoria
16|Editar categoria|lib/view/home/components/category_trend_sheet.dart|Início › Despesas por categoria › ⋮
17|Resumo mensal (rota /monthly)|lib/view/monthly/monthly_screen.dart|nenhum caminho hoje
18|Receitas|lib/view/wallet/entry_list_screen.dart|menu
19|Despesas|lib/view/wallet/entry_list_screen.dart|menu
20|Fluxo: efetivar no próprio mês|lib/view/wallet/settle_action.dart|Despesas › ícone de status
21|Fluxo: voltar para pendente|lib/view/wallet/settle_action.dart|Despesas › ícone de status
22|Fluxo: efetivar vencida de outro mês (diálogo)|lib/view/wallet/settle_action.dart|Despesas › ícone de status
23|Fluxo: efetivar conta fixa de outro mês (diálogo)|lib/view/wallet/settle_action.dart|Despesas › ícone de status
24|Fluxo: desfazer a efetivação|lib/view/wallet/settle_action.dart|SnackBar › Desfazer
25|Detalhes do lançamento|lib/view/wallet/entry_detail_screen.dart|Despesas › item
26|Menu do lançamento e alterar valor|lib/view/wallet/entry_menu.dart|Despesas › ⋮
27|Fluxo: duplicar|lib/view/wallet/entry_menu.dart|Despesas › ⋮ › Duplicar
28|Fluxo: pagamento parcial|lib/view/wallet/entry_menu.dart|Despesas › ⋮ › Pagamento parcial
29|Fluxo: transformar em reembolso|lib/view/wallet/entry_menu.dart|Despesas › ⋮ › Reembolso
30|Fluxo: excluir lançamento|lib/view/wallet/entry_menu.dart|Despesas › ⋮ › Excluir
31|Nova despesa|lib/view/wallet/new_entry_screen.dart|+ › Despesa
32|Nova receita|lib/view/wallet/new_entry_screen.dart|+ › Receita
33|Folhas do formulário (repetição, calculadora, categoria, conta, tags, data)|lib/view/wallet/new_entry_sheets.dart|Nova despesa
34|Editar lançamento|lib/view/wallet/new_entry_screen.dart|Despesas › ⋮ › Editar
35|Lançamento rápido e entrada por áudio|lib/view/wallet/add_transaction_screen.dart|Detalhes da transação › editar
36|Editar transação (tela antiga)|lib/view/wallet/edit_transaction_screen.dart|nenhum caminho hoje
37|Todos os lançamentos|lib/view/wallet/all_transaction_screen.dart|Relatórios › Ver os lançamentos
38|Detalhes da transação|lib/view/wallet/transaction_details_screen.dart|Todos os lançamentos › item
39|Importar SMS|lib/view/wallet/sms_import_screen.dart|nenhum caminho hoje
40|Folha antiga de lançamento (CommonBottomSheet)|lib/widgets/common_bottom_sheet.dart|nenhum caminho hoje
41|Contas|lib/view/accounts/accounts_screen.dart|menu
42|Detalhes da conta|lib/view/accounts/account_detail_screen.dart|Contas › conta
43|Formulário da conta|lib/view/accounts/account_form_screen.dart|Contas › +
44|Escolher imagem da conta|lib/view/accounts/image_picker_screen.dart|Formulário da conta › imagem
45|Detalhamento das contas|lib/view/accounts/accounts_breakdown_sheet.dart|Contas › detalhamento
46|Evolução do saldo da conta|lib/view/accounts/account_chart_sheet.dart|Detalhes da conta › gráfico
47|Movimentações da conta|lib/view/accounts/account_entries_sheet.dart|Contas › movimentações
48|Ações da conta e transferir|lib/view/accounts/account_actions_sheet.dart|Detalhes da conta › +
49|Diálogos da conta (ajustar saldo, arquivar, excluir, ordem)|lib/view/accounts/accounts_dialogs.dart|Contas › ⋮
50|Transferência entre contas|lib/view/finance/accounts_screen.dart|+ › Transferência
51|Cartões e faturas|lib/view/finance/cards_screen.dart|menu
52|Detalhes do cartão|lib/view/cards/card_detail_screen.dart|Cartões › cartão
53|Formulário do cartão|lib/view/cards/card_form_screen.dart|Cartões › +
54|Fluxo: pagar fatura|lib/view/cards/pay_invoice_sheet.dart|Cartões › Pagar
55|Detalhamento da fatura|lib/view/cards/invoice_breakdown_sheet.dart|Detalhes do cartão › Detalhamento
56|Diálogos do cartão (ordem, arquivados, arquivar, excluir, dia, conta)|lib/view/cards/cards_dialogs.dart|Cartões › ⋮
57|A confirmar|lib/view/finance/pending_screen.dart|menu
58|Contas fixas|lib/view/finance/recurrences_screen.dart|menu
59|Dívidas|lib/view/finance/debts_screen.dart|menu
60|Fluxo: importar planilha|lib/view/finance/csv_import_screen.dart|menu
61|Fechamento do mês|lib/view/finance/closure_screen.dart|menu
62|Relatório do mês e exportar PDF|lib/view/finance/report_screen.dart|menu
63|Meu plano|lib/view/finance/my_advice_screen.dart|menu
64|Relatórios|lib/view/wallet/statistics_screen.dart|menu
65|Metas: orçamento por categoria|lib/view/goals/goals_screen.dart|menu
66|Metas: poupança|lib/view/goals/goals_screen.dart|Metas › Poupança
67|Perfil|lib/view/profile/profile_screen.dart|menu
68|Editar preferências|lib/view/profile/edit_profile_screen.dart|Perfil
69|Avisos|lib/view/profile/notification_prefs_screen.dart|Perfil
70|Privacidade e dados|lib/view/profile/privacy_screen.dart|Perfil
71|Ajuda e suporte|lib/view/profile/support_screen.dart|Perfil
72|Dividir conta: grupos|lib/view/splits/splits_screen.dart|+ › Dividir conta
73|Dividir conta: grupo|lib/view/splits/group_detail_screen.dart|Grupos › grupo
74|Dividir conta: nova despesa|lib/view/splits/add_split_screen.dart|Grupo › Nova despesa
75|Profissional: meus clientes|lib/view/professional/professional_home.dart|raiz do profissional
76|Profissional: cliente|lib/view/professional/client_detail_screen.dart|Meus clientes › cliente
77|Profissional: relatório do cliente|lib/view/finance/report_screen.dart|Cliente › Relatório do mês
78|Profissional: plano de ações|lib/view/professional/advice_screen.dart|Cliente › Plano de ações
79|Nova categoria, ícone e cor|lib/view/shared|Nova despesa › Categoria › +
`;

export const inventario = linhas.trim().split('\n').map((l) => {
  const [id, nome, arquivo, como] = l.split('|');
  return { id: Number(id), nome, arquivo, como };
});

// ── vocabulário ─────────────────────────────────────────────────────────────

const t = (texto, extra) => ({ toque: { texto, ...extra } });
const tc = (contem, extra) => ({ toque: { contem, ...extra } });
const d = (dica, extra) => ({ toque: { dica, ...extra } });
const icone = (codigo, extra) => ({ toque: { icone: codigo, ...extra } });
const tipo = (nome, extra) => ({ toque: { tipo: nome, ...extra } });
const role = (g) => ({ ...g, trazer: true });
const menu = (destino) => ({ menu: destino });
const voltar = { voltar: true };
const inicio = { inicio: true };
const campo = (n) => ({ tipo: 'TextField', n });
const digitar = (texto, n = 0) => ({ digitar: texto, em: campo(n) });
/** O aviso de "salvo" cobre o botão + por uns segundos: quem o usa depois de
 *  salvar espera ele sair. */
const espera = (ms) => ({ esperar: ms });
/** Esvazia o cache do app: sem isto, a abertura a frio só seria fria uma vez. */
const FRIO = { frio: true };

const SETA_MATERIAL = [icone(0xe15e), icone(0xe15f)];
const SETA_PHOSPHOR = [icone(0xe138), icone(0xe13a)];
const SETA_COM_DICA = [d('Mês anterior'), d('Próximo mês')];

/** Prepara sem medir. */
const so = (...antes) => ({ antes });
/** O último grupo da gaveta nasce fora da tela: antes de tocar, rola até ele. */
const EMBAIXO = ['Importar planilha', 'Fechamento do mês', 'Relatório do mês', 'Meu plano'];

/** Um passo medido. Pelo menu lateral, a gaveta abre no preparo: o que se mede
 *  é a tela, do toque no item em diante. */
const p = (item, etapa, gesto, extra = {}) => {
  if (!gesto.menu) return { item, etapa, gesto, ...extra };
  const alvo = { texto: gesto.menu, dentro: { tipo: 'Drawer' } };
  return {
    item, etapa, gesto: { toque: { ...alvo, n: -1 } }, ...extra,
    antes: [
      ...(extra.antes ?? []),
      d('Abrir menu'),
      ...(EMBAIXO.includes(gesto.menu) ? [{ arrastar: { tipo: 'Drawer' }, dy: -600 }] : []),
      { rolarAte: alvo },
    ],
  };
};

/** Abre a frio, volta, abre a quente, volta e abre contando rebuilds. `deNovo`
 *  é o que falta refazer do caminho depois de voltar. */
const abrir = (item, gesto, caminho = [inicio], { deNovo = [], ...extra } = {}) => [
  p(item, 'abrir a frio', gesto, { antes: [...caminho, FRIO], ...extra }),
  p(item, 'voltar', voltar),
  p(item, 'abrir a quente', gesto, { antes: deNovo, ...extra }),
  so(voltar),
  p(item, 'abrir contando rebuilds', gesto, { antes: deNovo, builds: true, ...extra }),
];

/** Pelo "+": o leque fecha ao escolher, e é preciso abri-lo de novo. */
const MAIS = tipo('FloatingActionButton');
const peloMais = (item, gesto) => abrir(item, gesto, [inicio, MAIS], { deNovo: [inicio, MAIS] });

/** Os três pontos da barra. O corpo vem antes dela na árvore, e os três pontos de
 *  cada cartão começam com o mesmo texto. */
const DA_BARRA = d('Mais opções', { n: -1 });

/** Folha ou diálogo: abre e fecha. */
const folha = (item, nome, gesto, extra = {}) => [
  p(item, `abrir ${nome}`, gesto, extra),
  p(item, `fechar ${nome}`, voltar),
];

const mes = (item, [ant, prox] = SETA_COM_DICA) => [
  p(item, 'mês anterior', ant),
  p(item, 'voltar ao mês', prox),
  p(item, 'trocar de mês contando rebuilds', ant, { builds: true }),
  so(prox),
];

const rolagem = (item, extra = {}) => ({ item, etapa: 'rolagem 5 s', rolar: true, limite: 20, ...extra });

const reordenar = (item) => [
  p(item, 'arrastar para reordenar', {
    arrastar: { tipo: 'ReorderableDragStartListener', n: 0 }, dy: 130,
  }),
  p(item, 'salvar a ordem', t('Salvar ordem')),
];

const daLinha = (texto, dica) => role(d(dica, { junto: { texto } }));
const EFETIVAR = 'Marcar a despesa como efetivada';
const PENDENTE = 'Voltar a despesa para pendente';
const OPCOES = 'Opções desta despesa';

/** O segundo toque, no diálogo de confirmação, enquanto ele existir. */
const confirmacao = (item, alvo, extra = {}) => p(item, 'confirmar no diálogo', alvo, {
  se: { tipo: 'Dialog' }, ...extra,
});
const VOLTAR_A_PENDENTE = t('Voltar para pendente');

const CLIENTE = 'perf@local.test';

export const grupos = {
  // ── sem sessão ────────────────────────────────────────────────────────────
  entrada: {
    login: null,
    passos: [
      p(2, 'abrir', { app: true }, { ate: { texto: 'Começar' }, limite: 25 }),
      // Sem volta: entrar ocupa o lugar das boas-vindas, e só se abre uma vez.
      p(3, 'abrir a frio', t('Começar'), { antes: [FRIO] }),
      so(digitar(CLIENTE, 0), digitar('local', 1)),
      p(3, 'entrar', t('Entrar'), { ate: { dica: 'Abrir menu' }, limite: 40 }),
      ...abrir(4, { tela: 'cadastro' }),
      ...abrir(5, { tela: 'esqueci' }),
      so(digitar(CLIENTE)),
      p(5, 'enviar link', t('Enviar link')),
      ...abrir(8, { tela: 'politica' }),
      rolagem(8),
    ],
  },

  onboarding: {
    login: 'novo@local.test',
    passos: [
      p(6, 'abrir', { app: true }, { ate: { texto: 'Continuar' }, limite: 25 }),
      p(6, 'escolher ocupação', t('Autônomo')),
      p(6, 'avançar para o limite', t('Continuar')),
      // Hoje os valores sugeridos não aparecem: ver "Achados" no relatório.
      p(6, 'escolher o limite', tc('10,000'), { se: { contem: '10,000' } }),
      p(6, 'avançar para as categorias', t('Continuar')),
      p(6, 'marcar categoria', t('Mercado')),
      rolagem(6),
      p(6, 'concluir', t('Concluir'), { limite: 25 }),
    ],
  },

  diagnostico: {
    login: 'diagnostico@local.test',
    passos: [
      p(7, 'abrir', { app: true }, { ate: { texto: 'Continuar' }, limite: 25 }),
      p(7, 'escolher renda variável', t('Variável')),
      p(7, 'escolher renda fixa', t('Fixa')),
      so(digitar('5000')),
      p(7, 'avançar para contas', t('Continuar')),
      p(7, 'abrir folha de conta', t('Adicionar conta')),
      so(digitar('Nubank', 0), digitar('1200', 1)),
      p(7, 'adicionar conta', t('Adicionar')),
      p(7, 'avançar para cartões', t('Continuar')),
      ...folha(7, 'folha de cartão', t('Adicionar cartão')),
      so(t('Continuar')),
      ...folha(7, 'folha de dívida', t('Adicionar dívida')),
      so(t('Continuar')),
      ...folha(7, 'folha de recorrência', t('Adicionar recorrência')),
      so(t('Continuar')),
      p(7, 'concluir', t('Concluir diagnóstico'), { ate: { dica: 'Abrir menu' }, limite: 40 }),
    ],
  },

  // ── cliente ───────────────────────────────────────────────────────────────
  inicio: {
    login: CLIENTE,
    passos: [
      p(1, 'abrir', { app: true }, { ate: { dica: 'Abrir menu' }, limite: 40 }),
      // O tempo de olhar o Início antes de tocar nele.
      so(espera(4000)),
      ...mes(11),
      p(11, 'mês anterior sem cache', d('Mês anterior'), { antes: [FRIO] }),
      p(11, 'voltar ao mês sem cache', d('Próximo mês'), { antes: [FRIO] }),
      p(11, '5 toques rápidos para trás', {
        varios: Array(5).fill({ ...d('Mês anterior'), pausa: 120 }),
      }, { limite: 25 }),
      p(11, '5 toques rápidos para a frente', {
        varios: Array(5).fill({ ...d('Próximo mês'), pausa: 120 }),
      }, { limite: 25 }),
      rolagem(11),
      rolagem(11, { etapa: 'rolagem com trace', trace: true, limite: 40 }),
      ...abrir(9, d('Abrir menu')),
      rolagem(9),
      so(voltar),
      p(10, 'abrir', MAIS),
      p(10, 'fechar', MAIS),
      ...abrir(12, d('Mês selecionado')),
      p(12, 'escolher outubro', t('Outubro')),
      so(d('Próximo mês'), d('Próximo mês')),
      ...abrir(13, role(d('Receitas consideradas')), [inicio]),
      rolagem(13),
      ...abrir(14, role(d('Tendência de')), [inicio]),
      ...abrir(15, role(d('Tags de')), [inicio]),
      p(16, 'abrir', t('Editar categoria'), {
        antes: [inicio, role(d('Tendência de')), voltar,
          d('Mais opções', { dentro: { tipo: '_LinhaDaCategoria', n: 0 } })],
      }),
      p(16, 'fechar', voltar),
      ...abrir(17, { tela: 'mensal' }),
      ...mes(17),
      rolagem(17),
    ],
  },

  // A sessão e o que o app guardou no aparelho ficam do grupo anterior.
  lancamentos: {
    login: CLIENTE,
    manter: true,
    passos: [
      p(1, 'abrir de novo', { app: true }, { ate: { dica: 'Abrir menu' }, limite: 40 }),
      ...abrir(18, menu('Receitas')),
      ...mes(18),
      rolagem(18),
      ...abrir(19, menu('Despesas')),
      ...mes(19),
      p(19, 'buscar', digitar('mercado'), { antes: [d('Buscar')] }),
      p(19, 'fechar a busca', d('Fechar busca')),
      p(19, 'filtrar por categoria', tipo('_ChipDeFiltro', { n: 0 })),
      p(19, 'limpar o filtro', t('Limpar')),
      rolagem(19),
      rolagem(19, { etapa: 'rolagem com trace', trace: true, limite: 40 }),
      ...folha(19, 'opções da lista', d('Mais opções')),

      p(20, 'efetivar', daLinha('Loja de roupas', EFETIVAR)),
      p(24, 'desfazer (mesmo mês)', t('Desfazer')),
      p(20, 'efetivar contando rebuilds', daLinha('Loja de roupas', EFETIVAR), { builds: true }),
      p(21, 'voltar para pendente', daLinha('Loja de roupas', PENDENTE)),
      confirmacao(21, VOLTAR_A_PENDENTE),
      p(20, 'toque duplo rápido', {
        varios: Array(2).fill({ ...daLinha('Loja de roupas', EFETIVAR), pausa: 60 }),
      }),

      p(22, 'abrir o diálogo', daLinha('Dentista', EFETIVAR)),
      p(22, 'contabilizar no vencimento', t('Contabilizar no vencimento')),
      p(24, 'desfazer (vencimento)', t('Desfazer')),
      p(23, 'abrir o diálogo', daLinha('Academia', EFETIVAR)),
      p(23, 'contabilizar no mês atual', tc('Contabilizar em')),
      p(24, 'desfazer (fixa)', t('Desfazer')),

      so({ arrastar: { tipo: 'RefreshIndicator' }, dy: 6000 }),
      ...abrir(25, role(t('Consulta médica')), []),
      rolagem(25),
      p(25, 'efetivar pelo detalhe', role(tipo('Switch'))),
      p(25, 'voltar a pendente pelo detalhe', role(tipo('Switch'))),
      confirmacao(25, VOLTAR_A_PENDENTE),
      so(voltar),
      ...folha(26, 'menu', daLinha('Consulta médica', OPCOES)),
      p(26, 'abrir alterar valor', t('Alterar valor'), { antes: [daLinha('Consulta médica', OPCOES)] }),
      so(t('Limpar'), t('9'), t('9')),
      p(26, 'salvar o valor', t('Usar valor')),
      p(27, 'abrir', t('Duplicar'), { antes: [daLinha('Consulta médica', OPCOES)] }),
      p(27, 'duplicar para hoje', t('Hoje')),
      p(28, 'abrir', t('Pagamento parcial'), { antes: [daLinha('Pedido de comida', OPCOES)] }),
      so(t('1'), t('0')),
      p(28, 'confirmar', t('Usar valor')),
      p(29, 'abrir', t('Transformar em reembolso'), { antes: [daLinha('Material de escritório', OPCOES)] }),
      confirmacao(29, tipo('FilledButton')),
      p(30, 'abrir', t('Excluir'), { antes: [daLinha('Loja de roupas', OPCOES)] }),
      p(30, 'confirmar', tipo('FilledButton')),
    ],
  },

  formularios: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...peloMais(31, t('Despesa')),
      ...folha(33, 'repetição', role(t('Repetição'))),
      ...folha(33, 'calculadora', role(d('Calculadora'))),
      ...folha(33, 'categorias', role(tipo('CampoDeCategoria'))),
      ...folha(33, 'subcategorias', role(tipo('CampoDeSubcategoria'))),
      ...folha(33, 'conta ou cartão', role(t('Conta ou cartão'))),
      ...folha(33, 'tags', role(t('Tags'))),
      ...folha(33, 'data de vencimento', role(t('Data vencimento'))),
      ...abrir(79, role(d('Nova categoria')), []),
      so(voltar),
      p(31, 'dividir em categorias', role(t('Multicategorias'))),
      p(31, 'juntar de novo', role(t('Multicategorias'))),
      rolagem(31),
      so({ digitar: ['4', '2', '9', '0'], em: { tipo: 'TextField', dentro: { tipo: '_CampoDeValor' } } }),
      p(31, 'salvar despesa', t('Salvar')),
      ...peloMais(32, t('Receita')),
      so({ digitar: ['1', '5', '0', '0'], em: { tipo: 'TextField', dentro: { tipo: '_CampoDeValor' } } }),
      p(32, 'salvar receita', t('Salvar')),
      p(34, 'abrir', t('Editar'), { antes: [menu('Despesas'), daLinha('Consulta médica', OPCOES)] }),
      so({ digitar: ['5'], em: { tipo: 'TextField', dentro: { tipo: '_CampoDeValor' } } }),
      p(34, 'salvar', t('Salvar')),
      ...abrir(35, { tela: 'lancamento_rapido' }),
      p(35, 'ditar', d('Ditar')),
      p(35, 'interpretar a fala', t('Pronto')),
      ...abrir(36, { tela: 'editar_antiga' }),
      ...abrir(40, { tela: 'folha_comum' }),
      ...abrir(39, { tela: 'sms' }),
      rolagem(39),
    ],
  },

  contas: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...abrir(41, menu('Contas')),
      ...mes(41),
      rolagem(41),
      p(41, 'buscar', digitar('nu'), { antes: [d('Buscar conta')] }),
      so(d('Fechar busca')),
      ...folha(45, 'detalhamento', d('Detalhamento das contas')),
      ...folha(47, 'movimentações', d('Movimentações da conta no mês')),
      ...folha(49, 'menu da conta', d('Mais opções da conta')),
      p(49, 'abrir configurar ordem', t('Configurar ordem'), { antes: [DA_BARRA] }),
      ...reordenar(49),
      ...abrir(42, role(t('Nubank')), []),
      ...mes(42),
      rolagem(42),
      ...folha(46, 'gráfico', d('Evolução do saldo no mês')),
      ...folha(48, 'ações da conta', d('Nova movimentação nesta conta')),
      p(48, 'abrir transferir', t('Transferir'), { antes: [d('Nova movimentação nesta conta')] }),
      so(voltar),
      p(49, 'abrir ajustar saldo', t('Ajustar saldo'), { antes: [DA_BARRA] }),
      so(voltar),
      p(43, 'abrir para editar', d('Editar conta')),
      rolagem(43),
      so(digitar('Nubank principal')),
      p(43, 'salvar', t('Salvar')),
      ...abrir(43, d('Nova conta'), [inicio, menu('Contas'), espera(4500)]),
      ...abrir(44, d('Escolher a imagem da conta'), []),
      rolagem(44),
      ...peloMais(50, t('Transferência')),
    ],
  },

  cartoes: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...abrir(51, menu('Cartões e faturas')),
      rolagem(51),
      p(51, 'buscar', digitar('inter'), { antes: [d('Buscar cartão')] }),
      so(d('Fechar busca')),
      p(56, 'abrir configurar ordem', t('Configurar ordem'), { antes: [DA_BARRA] }),
      ...reordenar(56),
      p(56, 'abrir arquivados', t('Arquivados'), { antes: [DA_BARRA] }),
      so(voltar),
      ...abrir(52, role(t('Nubank Ultravioleta')), []),
      rolagem(52),
      ...folha(55, 'detalhamento', role(t('Detalhamento'))),
      p(54, 'abrir', role(t('Pagar fatura'))),
      p(54, 'confirmar pagamento', t('Confirmar pagamento')),
      p(54, 'desfazer', t('Desfazer')),
      p(53, 'abrir para editar', d('Editar cartão')),
      rolagem(53),
      p(56, 'abrir dia de fechamento', role(t('Dia de fechamento'))),
      so(voltar),
      p(53, 'salvar', t('Salvar')),
      ...abrir(53, d('Novo cartão'), [inicio, menu('Cartões e faturas'), espera(4500)]),
    ],
  },

  financas: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...abrir(57, menu('A confirmar')),
      rolagem(57),
      p(57, 'confirmar uma', t('Confirmar')),
      p(57, 'abrir ajustar', t('Ajustar')),
      so(voltar),
      p(57, 'abrir descartar', t('Descartar')),
      p(57, 'descartar', t('Descartar', { n: -1 })),
      // O aviso de "Descartada" cobre o botão por uns segundos.
      p(57, 'confirmar todas', tc('Confirmar todas'), { antes: [espera(4500)], limite: 40 }),
      confirmacao(57, t('Confirmar', { n: -1 }), { limite: 40 }),
      ...abrir(58, menu('Contas fixas')),
      rolagem(58),
      ...folha(58, 'nova conta fixa', t('Nova conta fixa')),
      p(58, 'abrir opções', t('Opções')),
      p(58, 'lançar neste mês', t('Lançar neste mês')),
      ...abrir(59, menu('Dívidas')),
      rolagem(59),
      ...folha(59, 'nova dívida', t('Nova dívida')),
      p(59, 'abrir pagar parcela', t('Pagar parcela')),
      so(voltar),
      ...abrir(60, menu('Importar planilha')),
      p(60, 'escolher arquivo', t('Escolher arquivo')),
      rolagem(60),
      p(60, 'enviar para conferir', tc('para conferir'), { limite: 40 }),
      ...abrir(61, menu('Fechamento do mês')),
      ...mes(61, SETA_MATERIAL),
      rolagem(61),
      ...abrir(63, menu('Meu plano')),
      rolagem(63),
      p(63, 'abrir "Topo"', t('Topo')),
      so(voltar),
    ],
  },

  relatorios: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...abrir(64, menu('Relatórios')),
      ...mes(64, SETA_PHOSPHOR),
      rolagem(64),
      rolagem(64, { etapa: 'rolagem com trace', trace: true, limite: 40 }),
      ...abrir(37, role(tc('Ver os ')), []),
      p(37, 'buscar', digitar('mercado')),
      p(37, 'limpar a busca', digitar('')),
      rolagem(37),
      ...abrir(38, tipo('TransactionListItem', { n: 1 }), []),
      ...abrir(62, menu('Relatório do mês')),
      // Só os meses aprovados têm relatório, e o último é de quatro meses atrás.
      so(...Array(4).fill(SETA_MATERIAL[0]), espera(1500)),
      ...mes(62, SETA_MATERIAL),
      p(62, 'exportar PDF', d('Exportar em PDF'), { limite: 40 }),
      rolagem(62),
      ...abrir(65, menu('Metas')),
      rolagem(65),
      ...folha(65, 'definir limite', d('Adicionar limite')),
      p(66, 'abrir', t('Poupança')),
      rolagem(66),
      ...folha(66, 'nova meta', d('Nova meta de poupança')),
      ...folha(66, 'guardar dinheiro', role(t('Guardar dinheiro'))),
    ],
  },

  perfil: {
    login: CLIENTE,
    passos: [
      so({ app: true }, espera(6000)),
      ...abrir(67, menu('Perfil')),
      rolagem(67),
      ...abrir(68, role(t('Editar preferências')), []),
      rolagem(68),
      p(68, 'salvar', t('Salvar')),
      ...abrir(69, role(t('Avisos')), [inicio, menu('Perfil')]),
      p(69, 'ligar ou desligar um aviso', tipo('Switch')),
      rolagem(69),
      ...abrir(70, role(t('Privacidade e dados')), [inicio, menu('Perfil')]),
      p(70, 'exportar meus dados', role(t('Exportar meus dados')), { limite: 40 }),
      ...folha(70, 'excluir conta', role(t('Excluir conta e dados'))),
      ...abrir(71, role(t('Ajuda e suporte')), [inicio, menu('Perfil')]),
      so(digitar('Dúvida', 0), digitar('Uma mensagem de teste do roteiro', 1)),
      p(71, 'enviar', role(t('Enviar'))),
      ...peloMais(72, t('Dividir conta')),
      ...folha(72, 'novo grupo', t('Novo')),
      ...abrir(73, t('Casa'), []),
      rolagem(73),
      ...abrir(74, t('Nova despesa'), []),
      so(digitar('Pizza', 0), digitar('80', 1)),
      p(74, 'salvar', role(tipo('ElevatedButton'))),
    ],
  },

  profissional: {
    login: 'pro@local.test',
    passos: [
      p(75, 'abrir', { app: true }, { ate: { contem: 'cliente' }, limite: 40 }),
      rolagem(75),
      ...abrir(76, tc('Cliente', { n: 1 })),
      rolagem(76),
      ...abrir(77, role(t('Relatório do mês')), []),
      ...mes(77, SETA_MATERIAL),
      rolagem(77),
      so(voltar),
      ...abrir(78, role(t('Plano de ações')), []),
      ...folha(78, 'recomendar', t('Recomendar')),
    ],
  },

  // ── cenários de rede ──────────────────────────────────────────────────────
  // O caminho do dia a dia em rede ruim. `redeDepois` troca a rede no gateway
  // assim que o passo termina.
  rede_3g: {
    login: CLIENTE,
    rede: '3g',
    passos: [
      p(1, 'abrir (3G)', { app: true }, { ate: { dica: 'Abrir menu' }, limite: 60 }),
      p(11, 'mês anterior (3G)', d('Mês anterior'), { limite: 40 }),
      p(11, 'voltar ao mês (3G)', d('Próximo mês'), { limite: 40 }),
      p(19, 'abrir (3G)', menu('Despesas'), { limite: 40 }),
      p(20, 'efetivar (3G)', daLinha('Loja de roupas', EFETIVAR), { limite: 40 }),
      p(24, 'desfazer (3G)', t('Desfazer'), { limite: 40 }),
    ],
  },

  sem_rede: {
    login: CLIENTE,
    passos: [
      p(19, 'abrir, última vez com rede', menu('Despesas'), {
        antes: [{ app: true }, espera(8000)], redeDepois: 'offline',
      }),
      p(20, 'efetivar (sem rede)', daLinha('Loja de roupas', EFETIVAR), { limite: 30 }),
      p(19, 'mês anterior (sem rede)', d('Mês anterior'), { limite: 30 }),
      p(19, 'voltar ao mês (sem rede)', d('Próximo mês'), { limite: 30 }),
      p(11, 'voltar ao Início (sem rede)', voltar, { limite: 30 }),
      p(41, 'abrir (sem rede)', menu('Contas'), { limite: 30, redeDepois: 'boa' }),
      p(11, 'voltar ao Início (a rede voltou)', voltar, { limite: 30 }),
      p(19, 'abrir (a rede voltou)', menu('Despesas'), { limite: 30 }),
      p(20, 'efetivar (a rede voltou)', daLinha('Loja de roupas', EFETIVAR), { limite: 30 }),
    ],
  },
};
