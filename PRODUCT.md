# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

**Usuário primário: o cliente — uma família brasileira sob acompanhamento financeiro.**
Registra movimentações no celular ao longo do mês (manualmente, por áudio ou por
importação de CSV do banco), confirma lançamentos recorrentes e parcelas,
e no fim do mês envia o fechamento para revisão. Entre um fechamento e outro,
consulta saldo, faturas, dívidas e as recomendações que o profissional propôs.
O piloto atende de 5 a 10 famílias.

**Usuário secundário: o profissional de finanças.** Acompanha vários clientes
vinculados pelo painel: estado do fechamento de cada um, pendências, receitas,
despesas, margem, cartões e dívidas. Pede complementação, revisa, aprova, escreve
recomendações, mantém anotações privadas e marca reuniões. Trabalha em sessões mais
longas e densas de informação que o cliente.

**Usuário terciário: o administrador.** Gerencia usuários, vínculos e liberação de
planos no piloto. Por decisão de privacidade, **não enxerga detalhe financeiro de
ninguém** — verificado por teste de RLS.

## Product Purpose

Levar uma família de "não sei para onde foi o dinheiro" para um retrato mensal
confiável do próprio dinheiro, revisado por um profissional. O app recolhe e
organiza os lançamentos; o profissional revisa, aprova e recomenda; o cliente
decide. Sucesso no piloto se mede por: adoção, qualidade dos dados registrados,
tempo que o profissional gasta revisando um mês, e retenção.

## Positioning

A combinação de **ledger próprio + revisão profissional obrigatória** é o
mecanismo. Um app de finanças pessoais comum entrega números automáticos e
conselhos gerados por regra; aqui o relatório mensal só é liberado depois que um
profissional humano aprovou o fechamento, e as recomendações têm autor, estado
(proposta / aceita / recusada / concluída) e impacto declarado. O app nunca
aconselha por conta própria — insights automáticos ficam descritivos ("você gastou
30% mais em Mercado"), nunca prescritivos, e separados visualmente das
recomendações do profissional.

## Operating Context

- **Cliente:** celular, lançamentos curtos e frequentes ao longo do mês, muitas
  vezes logo depois da compra. O momento mais crítico é o **fechamento mensal**,
  quando revisa tudo e envia para o profissional. Importa extratos em CSV do banco
  e recebe alertas de vencimento de contas, fechamento de fatura, encerramento do
  mês, pedido de complementação, reunião e liberação do relatório.
- **Profissional:** sessões de revisão sobre vários clientes, comparando meses e
  rastreando pendências. Alterna entre visão de carteira e detalhe de um cliente.
- **Ritual central:** o ciclo mensal. Máquina de 6 estados — Aberto → Aguardando
  revisão → (Complementação necessária) → Em revisão → Aprovado → Relatório
  liberado. A partir do estado 2 o cliente não pode mais editar o mês. Esse
  bloqueio precisa ser legível na interface, não uma surpresa.
- **Reuniões** entre cliente e profissional, com data, horário, observações e link
  externo.

## Capabilities and Constraints

**Pronto (banco e regras, Semanas 1-2):** papéis cliente/profissional/administrador
em `users.role`, vínculo cliente–profissional, planos e assinatura, RLS por perfil
testada; `accounts`, `cards`, `card_invoices`, `debts`, `recurrences`,
`installment_purchases`; `transactions` reescrita com conta/cartão, forma de
pagamento, origem (manual/csv/áudio/sms), situação de confirmação, parcelamento e
transferência; saldo derivado por views (`users.balance` removido); wizard de
diagnóstico inicial em seis passos; parser de voz em pt-BR.

**Pronto (herdado do Spendify, mantido):** autenticação (e-mail, Google, Apple),
CRUD de movimentações com paginação e filtros, limites de gasto por categoria,
metas de poupança, rateio em grupo, gráficos mensais (fl_chart), notificações
locais, tema claro/escuro, widget de home. A importação por SMS está desligada: o
código existe, mas o app não pede a permissão nem mostra a tela.

**Pronto (Semanas 3-8):** telas de conta, cartão, fatura, dívida e recorrência;
importação CSV com detecção do banco, modelos e desfazer; painel profissional; máquina de estados do
fechamento; recomendações; reuniões; relatório mensal de 8 blocos; exportação PDF;
gating por plano; auditoria; exclusão de conta e export LGPD.

**Pronto (Transações):** Despesas, Receitas, Transferências e Extrato mensal na
mesma tela, em abas; extrato com saldo por dia e exportação em PDF e CSV
(`docs/EXTRATO_MENSAL.md`).

**Regras financeiras que a interface não pode contrariar** (já provadas por teste):
- Compra no cartão é despesa **na data da compra**, entra na fatura e não mexe em
  saldo de conta. O dinheiro só sai quando a fatura é paga.
- **Pagamento de fatura é transferência**, não despesa — a despesa já foi contada
  na compra. Mostrar as duas como despesa seria contar duas vezes.
- **Contribuição para meta de poupança é transferência.** Guardar dinheiro não é
  gastar.
- **Transferência entre contas é neutra** no total de receitas e despesas, e tem
  duas pernas (saída e entrada) com o mesmo grupo.
- **Parcelamento gera N compromissos** nos meses correspondentes; o resto dos
  centavos vai na primeira parcela para a soma fechar com o total.
- Lançamento **pendente** não entra no resumo do mês.

**Restrições técnicas:** Flutter + GetX, Supabase (migrations versionadas em
`supabase/migrations/`), camada de repositório em `lib/data/` entre controllers e
Supabase. Feature flags em `lib/config/feature_flags.dart`, todas ligadas menos a de
SMS (`smsImport`) — existem para **adiar** uma funcionalidade se o prazo apertar,
não para cortar; rateio em grupo é o primeiro candidato a adiar. Nenhum arquivo de
áudio é persistido: a transcrição acontece em streaming.

**Terminologia (pt-BR, moeda BRL, `R$`):** movimentação, conta, cartão, fatura,
dívida, recorrência, parcela, transferência, fechamento, complementação,
recomendação, margem. "Margem" é o que sobra no mês — não "economia", não "lucro".

**Decisões em aberto:**
- Confirmação da licença. O `LICENSE` (MIT) foi escrito a partir do que o README
  original declara, porque o arquivo nunca existiu no upstream. Falta o autor original
  (Ankit180898) confirmar por escrito, antes de uso comercial.
- No rateio em grupo, se o valor lançado é o total pago ou só a cota do cliente.
- Se a importação por SMS, quando for religada, conta no limite de 1 importação/mês do
  plano gratuito.

## Brand Commitments

**Nenhum compromisso visual vinculante.** A paleta violeta atual (`#8552FF`) e o
tema claro/escuro vêm do projeto Spendify original e podem ser substituídos — são
evidência do estado atual, não restrição. Não há identidade definida pelo cliente.

**Voz, essa sim, é compromisso:** educativa, acolhedora e **não punitiva**. O
produto mostra à família onde o dinheiro foi sem culpar ninguém por isso. Nenhum
texto que repreenda, alarme desnecessariamente ou trate um gasto como erro moral.

## Evidence on Hand

- `docs/PLANO_MVP.md` — gap analysis entre o PRD v0.1 e o código, plano de 8
  semanas, riscos, esforço estimado.
- `docs/SEMANAS_1_2.md` — o que foi entregue na fundação, decisões de modelagem com
  justificativa, resultado dos testes de privacidade.
- `supabase/migrations/` — schema real, versionado.
- `supabase/tests/0003_write_rules.sql` — 15 testes provando a neutralidade de
  transferência, pagamento de fatura e contribuição para meta.
- `test/installment_split_test.dart` — 8 testes do rateio de parcelas, incluindo
  130 combinações de valor e número de parcelas.
- Aplicativo em execução: diagnóstico inicial verificado em aparelho real.

**Ausências, a não inventar:** o PRD v0.1 em si não está no repositório (só o gap
analysis). Não há usuários reais ainda, nem depoimentos, métricas de uso, preços
publicados, benchmarks ou material de marca. As 5-10 famílias do piloto ainda não
foram integradas.

## Product Principles

1. **O ledger é a fonte da verdade.** Nenhum número exibido pode ser mantido à mão
   em paralelo ao ledger. Saldo é derivado, sempre.
2. **Nunca conte o mesmo dinheiro duas vezes.** Transferência, pagamento de fatura e
   contribuição para meta não são despesa. Se a interface sugerir o contrário, a
   interface está errada.
3. **A recomendação tem autor humano.** O app descreve; o profissional recomenda.
   Insight automático e recomendação profissional jamais se parecem na tela.
4. **Registrar precisa ser barato; confirmar precisa ser consciente.** Lançar é
   rápido e tolerante a erro, mas todo lançamento vindo de áudio, CSV ou SMS passa
   por uma confirmação editável antes de entrar no mês.
5. **Sem julgamento.** A linguagem explica o que aconteceu com o dinheiro. Nunca
   repreende quem gastou.
6. **Privacidade por vínculo.** Profissional só vê cliente vinculado que
   autorizou o acompanhamento; administrador
   não vê detalhe financeiro de ninguém. Vale para o banco e para a interface.

## Accessibility & Inclusion

Nenhum padrão formal foi estabelecido ainda — fica como decisão em aberto. O que já
é exigência do produto: tema claro **e** escuro funcionando de verdade (os dois
existem, mas o claro ainda tem falhas e está fora do piloto), valores monetários
legíveis em pt-BR com `R$`, e a opção de ocultar o saldo na tela principal, para
quem usa o app em público.
