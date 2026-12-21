---
name: Gestão Financeira Pessoal (nome a definir)
description: Ledger de família revisado por profissional — um caderno de contador, em pt-BR.
colors:
  violet-signal: "#8552FF"
  violet-soft: "#AA88FF"
  mint-income: "#00C896"
  coral-expense: "#FF5370"
  amber-warning: "#FFB300"
  charcoal-bg: "#111110"
  charcoal-surface: "#1C1B1A"
  charcoal-card: "#242320"
  charcoal-elevated: "#2E2D2A"
  charcoal-border: "#383633"
  warm-white: "#F5F4F2"
  warm-grey: "#908E88"
  warm-grey-dim: "#525048"
  paper-bg: "#F6F5F3"
  paper-surface: "#FFFFFF"
  paper-border: "#E8E6E2"
  ink: "#1A1916"
  ink-soft: "#6B6960"
  ink-dim: "#9A9890"
typography:
  hero:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "48px"
    fontWeight: 700
    lineHeight: 1.1
    letterSpacing: "-1.5px"
  display:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "32px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-1px"
  heading1:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "-0.5px"
  heading2:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "-0.3px"
  heading3:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 600
    lineHeight: 1.4
  bodyLarge:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 500
    lineHeight: 1.5
  body:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.5
  bodySemiBold:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: 1.5
  caption:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.4
  captionSemiBold:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.4
    letterSpacing: "0.2px"
  label:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.8px"
  button:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    letterSpacing: "0.2px"
  amountHero:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "48px"
    fontWeight: 700
    lineHeight: 1.1
    letterSpacing: "-1.5px"
    fontFeature: "tnum"
  amountDisplay:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "32px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-1px"
    fontFeature: "tnum"
  amountLarge:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "-0.5px"
    fontFeature: "tnum"
  amountMedium:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    letterSpacing: "-0.5px"
    fontFeature: "tnum"
  amountSmall:
    fontFamily: "Plus Jakarta Sans, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    fontFeature: "tnum"
rounded:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
  xxxl: "28px"
  circle: "999px"
spacing:
  xxs: "2px"
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
  xxxl: "32px"
  huge: "48px"
components:
  button-primary:
    backgroundColor: "{colors.violet-signal}"
    textColor: "#FFFFFF"
    typography: "{typography.button}"
    rounded: "{rounded.md}"
    padding: "12px 16px"
    height: "52px"
  button-primary-disabled:
    backgroundColor: "rgba(133, 82, 255, 0.35)"
    textColor: "#FFFFFF"
    typography: "{typography.button}"
    rounded: "{rounded.md}"
    height: "52px"
  button-outlined:
    backgroundColor: "transparent"
    textColor: "{colors.violet-signal}"
    typography: "{typography.button}"
    rounded: "{rounded.md}"
    height: "52px"
  input:
    backgroundColor: "{colors.charcoal-surface}"
    textColor: "{colors.warm-white}"
    typography: "{typography.body}"
    rounded: "{rounded.md}"
    padding: "12px 16px"
    height: "56px"
  chip:
    backgroundColor: "{colors.charcoal-card}"
    textColor: "{colors.warm-white}"
    typography: "{typography.body}"
    rounded: "{rounded.md}"
    padding: "4px 12px"
  chip-selected:
    backgroundColor: "{colors.violet-signal}"
    textColor: "#FFFFFF"
    typography: "{typography.body}"
    rounded: "{rounded.md}"
    padding: "4px 12px"
  card:
    backgroundColor: "{colors.charcoal-card}"
    textColor: "{colors.warm-white}"
    rounded: "{rounded.xl}"
    padding: "20px"
  balance-card:
    backgroundColor: "linear-gradient(135deg, #2A2730, #1A1820)"
    textColor: "#FFFFFF"
    typography: "{typography.amountDisplay}"
    rounded: "{rounded.xxl}"
    padding: "24px"
  nav-bar:
    backgroundColor: "{colors.charcoal-surface}"
    textColor: "{colors.warm-grey-dim}"
    typography: "{typography.label}"
    height: "68px"
  dialog:
    backgroundColor: "{colors.charcoal-elevated}"
    textColor: "{colors.warm-white}"
    typography: "{typography.body}"
    rounded: "{rounded.xxl}"
  fab:
    backgroundColor: "{colors.violet-signal}"
    textColor: "#FFFFFF"
    rounded: "{rounded.lg}"
---

# Design System: Gestão Financeira Pessoal

## Overview

**Creative North Star: "O Caderno do Contador"**

Isto é ferramenta de ofício, não vitrine. Um caderno de contador é feito para
quem volta a ele todo dia: colunas que não se mexem, números que se alinham,
hierarquia que não pede interpretação. O produto é denso de propósito — uma
família registra dezenas de movimentações por mês e um profissional revisa
dezenas de famílias. Nada aqui deve pedir que o olho trabalhe duas vezes para
achar o mesmo valor no mesmo lugar.

A consequência formal é precisão: algarismo tabular em todo valor monetário,
pesos fortes reservados a número e título, ornamento quase ausente, superfícies
que se distinguem por tom e não por sombra. O charcoal quente (sem nenhum traço
de azul) e o off-white de papel existem para que a tela se pareça mais com papel
sob luz morna do que com um painel de banco. A cor é informação: violeta é ação,
mint é entrada, coral é saída, âmbar é atenção. Fora desses quatro papéis, a
interface é cinza quente e fica quieta.

**Precisão é da forma, não do tom.** O caderno é rigoroso; a voz, não. A
linguagem do produto é acolhedora e nunca punitiva (ver PRODUCT.md), e isso não
conflita com o rigor visual: o rigor é o que torna o número confiável, e a voz é
o que torna o número suportável. Um gasto alto aparece com exatidão e sem
alarme — a interface informa, não repreende.

**Rejeições confirmadas:** nada de sombra colorida ou glow como linguagem geral
(era herança do projeto original e está marcado para sair); nada de azul
corporativo de fintech; nada de ilustração decorativa ocupando espaço que um
número deveria ocupar; nenhum tratamento visual que faça insight automático se
parecer com recomendação profissional.

**Key Characteristics:**
- Algarismo tabular obrigatório em valor monetário — nenhuma coluna de números dança
- Charcoal quente e papel morno; zero tinta azul no neutro
- Plano com camadas tonais: `elevation: 0` em todo componente Material
- Cor como semântica (violeta ação, mint entrada, coral saída, âmbar atenção), nunca como enfeite
- Grade de 4pt sem exceção
- Plus Jakarta Sans em toda a interface, com tracking negativo nos tamanhos grandes
- Ícones Phosphor Light, traço fino e uniforme (32 arquivos já usam)

## Colors

Charcoal quente e papel morno de fundo; quatro cores com trabalho semântico a fazer e mais nenhuma.

### Primary

- **Violeta Sinal** (#8552FF): ação e seleção. Botão primário, estado ativo da navegação, borda de foco, cursor, chip selecionado, barra de progresso, FAB. É a única cor que significa "toque aqui".
- **Violeta Brando** (#AA88FF): secundária do `ColorScheme`, para realce de apoio onde o violeta cheio pesaria.
- **Violeta Véu** (rgba 0x268552FF ≈ 15%): fundo de pílula e selo sobre superfície escura.

### Secondary

- **Mint Entrada** (#00C896): receita, saldo positivo, seta de entrada, progresso de meta atingida. Nunca usado como "sucesso" genérico de interface.
- **Coral Saída** (#FF5370): despesa, seta de saída, erro de validação e borda de erro. Acumula dois papéis — gasto e erro —, o que é tolerável porque nunca aparecem no mesmo componente.
- **Âmbar Atenção** (#FFB300): limite de gasto se aproximando, vencimento próximo, pendência. Avisa; não condena.

### Neutral

- **Charcoal Fundo** (#111110): fundo do app no tema escuro. Quase preto, quente.
- **Charcoal Superfície** (#1C1B1A): barra de navegação, campo de entrada.
- **Charcoal Card** (#242320): cartão, chip, lista — visível contra a superfície sem precisar de borda.
- **Charcoal Elevado** (#2E2D2A): folha inferior, diálogo, snackbar.
- **Charcoal Borda** (#383633): divisor e contorno de 1px.
- **Branco Morno** (#F5F4F2) / **Cinza Morno** (#908E88) / **Cinza Apagado** (#525048): texto primário, secundário e terciário no escuro.
- **Papel** (#F6F5F3) / **Papel Puro** (#FFFFFF) / **Papel Borda** (#E8E6E2): fundo, superfície e contorno no tema claro.
- **Tinta** (#1A1916) / **Tinta Branda** (#6B6960) / **Tinta Apagada** (#9A9890): texto primário, secundário e terciário no claro.

### Named Rules

**A Regra dos Quatro Papéis.** Violeta, mint, coral e âmbar têm significado fixo:
ação, entrada, saída, atenção. Nenhuma delas aparece por estética. Se uma tela
precisa de uma quinta cor, ela precisa é de hierarquia.

**A Regra do Neutro Morno.** Nenhum cinza do produto tem componente azul. Se um
valor neutro novo parecer frio ao lado de #242320, ele está errado.

**A Regra da Categoria Derivada.** Cor de categoria não é escolhida à mão: vem de
`AppColor.categoryColor()`, por correspondência de nome com recuo para uma paleta
de 8. Categoria nova entra no mapa, não numa constante solta.

## Typography

**Família única: Plus Jakarta Sans** (via `google_fonts`), com `system-ui` de
recuo. Grotesca geométrica de contraste baixo, legível em 10px de rótulo e firme
em 48px de saldo. O comentário no código diz "DM Sans" — é resíduo; a família
real, em todos os 17 estilos, é Plus Jakarta Sans.

**Algarismos tabulares** (`FontFeature.tabularFigures()`) nos cinco estilos de
valor. É o detalhe que faz o caderno funcionar: sem ele, cada dígito tem largura
própria e uma coluna de reais treme a cada atualização.

### Hierarchy

- **hero** (700, 48px, 1.1, −1.5px): número de abertura de tela inteira. Raro.
- **display** (700, 32px, 1.2, −1px): saldo total no card herói, título de seção maior.
- **heading1** (700, 24px, 1.3, −0.5px): título de tela.
- **heading2** (600, 20px, 1.3, −0.3px): título de app bar, de diálogo e de bloco.
- **heading3** (600, 18px, 1.4): subtítulo e cabeçalho de card.
- **bodyLarge** (500, 16px, 1.5): texto de destaque, rótulo de botão de texto.
- **body** (400, 14px, 1.5): corpo padrão, dica de campo, conteúdo de diálogo.
- **bodySemiBold** (600, 14px, 1.5): item de lista que precisa de peso sem subir de tamanho.
- **caption** (400, 12px, 1.4) e **captionSemiBold** (600, 12px, 1.4, +0.2px): rótulo de campo, metadado, data.
- **label** (600, 10px, 1.3, +0.8px): rótulo de navegação e micro-rótulo em caixa alta.
- **button** (600, 16px, +0.2px): rótulo de botão preenchido e contornado.
- **amountHero / amountDisplay / amountLarge / amountMedium / amountSmall** (700/700/700/700/600 em 48/32/24/20/16px, tabular): toda quantia em reais.

### Named Rules

**A Regra do Algarismo Tabular.** Valor monetário usa um dos quatro estilos
`amount*`. Escrever `R$` com `body` ou `heading` é erro, mesmo que o tamanho
coincida — o que muda não é o tamanho, é a largura do dígito.

**A Regra do Tracking Negativo.** Acima de 20px o tracking é negativo (−0.3 a
−1.5px). Título grande com tracking neutro parece solto e desmente o rigor.

## Layout

Grade de **4pt** sem exceção, exposta em `AppDimens` como nove degraus: 2, 4, 8,
12, 16, 20, 24, 32, 48px. Nenhum valor de espaçamento deve existir fora dessa
escala.

- **Padding de página:** 16px horizontal (`pagePadding`), sem padding vertical imposto — cada tela define o seu ritmo.
- **Padding de card:** 20px em todos os lados (`cardPadding`).
- **Padding de campo:** 16px horizontal, 12px vertical (`inputPadding`).
- **Alturas fixas:** selo de ícone 40px, botão 52px, campo 56px, barra de navegação 68px, item de categoria 76px.
- **Ícones:** 14 / 16 / 20 / 24 / 28 / 32 / 48px. Phosphor Light é o traço padrão.
- **Densidade:** alta e uniforme. Entre blocos irmãos, 16px; entre seções, 24px; respiro de topo de tela, 32px.
- **Breakpoints:** não existem. O produto é `adaptive` (iOS e Android nativos) e hoje assume layout de celular em retrato; tablet e paisagem ainda não foram tratados, e isso é lacuna conhecida, não decisão.

## Elevation & Depth

**O sistema é plano com camadas tonais.** Todo componente Material é declarado
com `elevation: 0` — app bar, card, botão, diálogo, FAB, navegação, chip. A
profundidade vem da escala de tom (#111110 → #1C1B1A → #242320 → #2E2D2A) e de
bordas de 1px em #383633, nunca de sombra projetada.

### Shadow Vocabulary

- `cardLight` — `0 4px 20px rgba(0,0,0,0.06)` + `0 1px 6px rgba(0,0,0,0.03)`: única sombra legítima do tema claro, onde não há escala tonal para separar branco de branco.
- `cardDark` — `0 6px 24px rgba(0,0,0,0.35)`: separação de card no escuro quando o tom sozinho não basta. Use com parcimônia; o tom quase sempre basta.
- `primary` / `primaryStrong` — `0 8px 24px rgba(133,82,255,0.25)` / `0 10px 32px rgba(133,82,255,0.45)`: **herança a remover.**
- `income` / `expense` — `0 4px 16px` em mint/coral a 30%: **herança a remover.**

### Named Rules

**A Regra do Zero.** `elevation` é 0. Se um componente precisa se destacar, ele
sobe um degrau de tom ou ganha uma borda — não uma sombra.

**A Regra do Fim do Glow.** Sombra colorida não é mais linguagem do produto.
`AppShadows.primary`, `primaryStrong`, `income` e `expense` estão marcadas para
sair. Das quatro, só `primaryStrong` ainda é consumida, e num único ponto: o card
de saldo (`user_info_card.dart:28`). As outras três já estão órfãs. Nenhuma tela
nova deve consumi-las.

## Shapes

Retângulo de canto arredondado é a única forma. O raio cresce com a superfície,
não com a importância:

- **4 / 8px** (`radiusXS`, `radiusSM`): selo, micro-pílula, botão de texto.
- **12px** (`radiusMD`): a medida de trabalho — botão, campo, chip, snackbar, item de lista, FAB interno.
- **16px** (`radiusLG`): FAB, agrupamento médio.
- **20px** (`radiusXL`): card. O raio mais frequente numa tela cheia.
- **24px** (`radiusXXL`): diálogo, card herói, folha inferior.
- **28px** (`radiusXXXL`): reservado; pouco usado.
- **999px** (`radiusCircle`): avatar e chip de alternância totalmente redondos.

Bordas são sempre de 1px (divisor, contorno de card e de campo), exceto o foco de
campo (2px em violeta) e o botão contornado (1.5px em violeta). Nenhum recorte,
nenhuma máscara, nenhuma forma orgânica.

### Named Rules

**A Regra do Raio por Tamanho.** Card 20px, diálogo e folha 24px, controle 12px.
Um raio escolhido por gosto quebra o parentesco entre telas.

## Components

**Botão primário** — a ação que fecha a tela, e só uma por tela. Violeta cheio,
largura total, 52px de altura, raio 12px, rótulo `button` em branco, `elevation:
0` e `shadowColor` transparente. Desabilitado é o mesmo violeta a 35%, sem troca
de forma. Não existe estado hover; o pressionado é o ripple padrão do Material.

**Botão contornado** — alternativa de mesmo peso informacional e menor
compromisso. Contorno violeta de 1.5px, texto violeta, fundo transparente, mesma
altura e mesmo raio do primário, para que os dois empilhem alinhados.

**Botão de texto** — ação terciária. Texto violeta em `bodyLarge`, raio 8px, sem
contorno.

**Campo de entrada** — preenchido, não contornado em branco. Fundo na superfície
(`#1C1B1A` no escuro, branco no claro), contorno 1px na borda neutra, raio 12px,
56px de altura, padding 16/12. No foco, o contorno vira violeta de 2px; no erro,
coral de 1px. Rótulo em `caption` cinza; rótulo flutuante em `caption` violeta;
dica em `body` no texto terciário.

**Chip** — filtro e seleção de categoria. Fundo de card, contorno 1px, raio 12px,
padding 12/4, rótulo em `body`. Selecionado troca o fundo por violeta cheio — a
cor é o único sinal de estado, sem mudança de forma nem de peso.

**Card** — a unidade de leitura do produto. Fundo de card um degrau acima da
superfície, raio 20px, padding 20px, `elevation: 0`, margem zero (o espaçamento
é do layout, não do card).

**Navegação inferior** — cinco posições: Início, Relatórios, o **+** central,
Metas e Perfil. 68px de altura sobre a superfície, borda superior de 1px, rótulos
em `label` de 10px, ícones Phosphor Light de 24px. Ativo é violeta; inativo é
texto terciário. Fixa, nunca some ao rolar.

**Card de saldo (componente de assinatura)** — o herói da tela inicial. Gradiente
charcoal-arroxeado (`#2A2730` → `#1A1820`) em 135°, raio 24px, padding 24px.
Dentro: rótulo "Saldo total" em `captionSemiBold` a 65% de branco, a quantia em
`amountDisplay`, e dois ladrilhos de receita e despesa separados por um divisor
vertical de 1px a 15% de branco, cada um com ícone de seta Phosphor em mint ou
coral. O chip de visibilidade oculta a quantia por `••••••` com transição de
300ms — necessário para quem abre o app em público. **Hoje carrega
`AppShadows.primaryStrong`; essa sombra sai pela Regra do Fim do Glow.**

**Discador radial do + (componente de assinatura)** — o atalho de lançamento.
Toque no + central abre um arco de quatro ações — Despesa, Dividir conta,
Receita, Transferência, nessa ordem — sobre um scrim de 60% no escuro / 40% no
claro com desfoque de 4px. As
pétalas entram em sequência escalonada com `easeOutBack`; o scrim aparece em
200ms. É o único lugar do produto onde o movimento é expressivo, e se justifica
porque é a ação mais repetida do cliente.

**Diálogo e folha inferior** — fundo elevado, raio 24px (a folha só nos cantos de
cima), título em `heading2`, corpo em `body` no texto secundário, `elevation: 0`.
Formulário em folha é o padrão do produto para criar conta, cartão e lançamento.

**Estado vazio** — emoji grande (38px), 12px de respiro e uma frase em `body`
cinza, centrada. Explica o que falta, nunca culpa quem não preencheu.

## Do's and Don'ts

### Do:

- **Do** usar `AppDimens` e `AppTypography` como fonte única de espaçamento, raio, tamanho de fonte e estilo de texto. Valor numérico cru em widget é desvio.
- **Do** formatar toda quantia com um estilo `amount*` e algarismo tabular, e com `Fmt`/`formatters.dart` em pt-BR (`R$`, vírgula decimal, ponto de milhar).
- **Do** declarar `elevation: 0` e obter profundidade pela escala de tom (#111110 → #1C1B1A → #242320 → #2E2D2A) e por bordas de 1px em #383633.
- **Do** manter violeta para ação, mint para entrada, coral para saída e âmbar para atenção — e nada mais nessas cores.
- **Do** usar ícones Phosphor Light, nos tamanhos 14/16/20/24/28/32/48px.
- **Do** entregar tema claro e escuro juntos: toda cor nova nasce com par em `AppColor`, nunca só no escuro.
- **Do** oferecer ocultar valores onde uma quantia aparece em destaque, como o chip de visibilidade do card de saldo faz.
- **Do** separar visualmente insight automático de recomendação profissional, por forma e não só por rótulo.

### Don't:

- **Don't** inventar valor fora da escala. `finance_widgets.dart` hoje usa raio 14 e 22, fonte 19 e padding 22, com `TextStyle` cru no lugar de `AppTypography` — **isso é dívida técnica registrada, não precedente.** A escala é lei; essas telas é que precisam voltar para ela.
- **Don't** usar `AppShadows.primary`, `primaryStrong`, `income` ou `expense`. Sombra colorida saiu da linguagem.
- **Don't** introduzir neutro com componente azul. O cinza do produto é quente.
- **Don't** usar mint como "sucesso" genérico nem coral como "perigo" genérico fora do par receita/despesa e do erro de campo.
- **Don't** escrever quantia com `body`, `heading*` ou `TextStyle` solto, mesmo quando o tamanho coincide — sem algarismo tabular a coluna treme.
- **Don't** misturar famílias: Plus Jakarta Sans é a única. Referências a "DM Sans" no código são resíduo.
- **Don't** colocar sombra ou borda para destacar um componente que um degrau de tom já resolveria.
- **Don't** deixar a navegação inferior sumir ao rolar, nem reordenar suas cinco posições.
