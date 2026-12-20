# Spendify → Sistema de Gestão Financeira Pessoal

Gap analysis entre o PRD v0.1 (piloto Brasil, 2 meses) e o código atual do Spendify (Flutter + GetX + Supabase, MIT).

---

## 1. O que o esqueleto já entrega

| Área | Estado | Onde |
|---|---|---|
| Auth (e-mail, Google, Apple) + forgot password | Pronto | `lib/view/auth/`, `lib/controller/auth_controller/` |
| Onboarding (moeda, ocupação, orçamento, categorias) | Base reaproveitável p/ diagnóstico | `lib/view/onboarding/`, `lib/controller/onboarding/` |
| CRUD de movimentações + paginação + filtros | Pronto (modelo raso) | `lib/controller/wallet_controller/`, `lib/view/wallet/` |
| Registro por voz (speech-to-text + parser de campos) | Pronto em inglês/Índia | `lib/services/voice_parser_service.dart` |
| Importação com prévia + dedupe por hash | Pronto, mas via SMS | `lib/services/sms_parser_service.dart`, `sms_import_screen.dart` |
| Limites de gasto por categoria (semanal/mensal) | Pronto | `lib/model/spending_goal_model.dart`, `goals_screen.dart` |
| Painel principal + gráficos mensais (Syncfusion) | Pronto | `home_screen.dart`, `statistics_screen.dart` |
| Notificações locais (orçamento, metas, digest) | Infra pronta | `lib/services/notification_service.dart` |
| Tema claro/escuro, conectividade, widget de home | Pronto | `lib/config/`, `lib/services/` |

**Arquitetura:** GetX (controller por feature), Supabase direto do app (sem camada de repositório), 12 tabelas: `users`, `user_profiles`, `transactions`, `spending_goals`, `savings_goals`, `groups`, `group_members`, `splits`, `split_shares`, `settlements`, `sms_imported_hashes`, `support_messages`.

---

## 2. Funcionalidades que faltam

### 2.1 Bloqueadores de arquitetura (fazer primeiro)

**a) Modelo financeiro raso.** `TransactionModel` tem 6 campos (`user_id, amount, description, type, category, date`) — sem `id`. O PRD exige por movimentação: **conta ou cartão, forma de pagamento, origem (manual/csv/áudio), situação de confirmação, parcelamento**. Toda regra financeira do PRD depende disso.

**b) Saldo desnormalizado.** O saldo é mantido em `users` e atualizado a cada insert (`updateBalance`). Com contas, cartões, faturas e transferências isso quebra. Precisa virar saldo derivado do ledger (view/função no Postgres), com saldo inicial por conta.

**c) Sem perfis nem vínculo.** O app é mono-usuário cliente. O PRD exige **cliente / profissional / administrador**, vínculo cliente–profissional e RLS que impeça profissional de ver cliente não vinculado e admin de ver detalhe financeiro.

### 2.2 Entidades inexistentes

| Faltando | Detalhe do PRD |
|---|---|
| **Contas bancárias** | Nome, saldo inicial, visão consolidada |
| **Cartões de crédito** | Nome, limite opcional, fechamento, vencimento |
| **Faturas** | Valor acumulado, parcelas futuras, próximos vencimentos |
| **Transferências** | Entre contas próprias, **não** alteram receita/despesa total |
| **Pagamento de fatura** | Tratado como transferência, **sem duplicar** a despesa |
| **Compras parceladas** | R$ 1.200 em 6x → gera 6 compromissos de R$ 200 nos meses correspondentes |
| **Recorrências** | Cadastro único, repetição mensal, cliente confirma/ajusta cada ocorrência |
| **Dívidas** | Saldo informado, parcelas, vencimentos, evolução mês a mês |
| **Fechamento mensal** | Máquina de 6 estados: Aberto → Aguardando revisão → (Complementação necessária) → Em revisão → Aprovado → Relatório liberado. Edições bloqueadas a partir do estado 2 |
| **Recomendações** | Título, explicação, categoria/dívida, valor atual, valor sugerido, impacto, prazo; estados proposta/aceita/recusada/concluída |
| **Reuniões** | Data, horário, observações, link externo |
| **Relatório mensal** | 8 blocos obrigatórios, liberado só após aprovação profissional |
| **Planos e assinatura** | Gratuito / App completo / Gestão; gating por plano; bloquear cobrança duplicada em gestão ativa; liberação manual no piloto |
| **Auditoria** | Registro das ações importantes |

### 2.3 Funcionalidades a construir

| Faltando | Observação |
|---|---|
| **Importação CSV** | Selecionar conta/cartão → upload → **mapear colunas** → prévia + corrigir categorias → dedupe → confirmar. O dedupe e a tela de prévia do SMS import são reaproveitáveis; o mapeamento de colunas é novo. Risco nº 1 do PRD |
| **Limite de 1 CSV/mês no plano grátis** | Contador por mês, importação *concluída* |
| **Painel profissional** | Lista de clientes vinculados + estado do fechamento, pendências, receitas/despesas/margem/cartões/dívidas, gastos por categoria, comparação mensal, histórico de relatórios, anotações privadas, próxima reunião |
| **Exportação PDF + dados** | Bloqueada no plano gratuito. Nenhuma dependência de PDF no `pubspec.yaml` |
| **Diagnóstico financeiro inicial** | Renda fixa/variável, contas e saldos, cartões, dívidas, recorrências, objetivos. O onboarding atual cobre ~20% |
| **Alertas do PRD** | Vencimento de contas e faturas, fechamento de fatura, encerramento do mês, pedido de complementação, reunião e liberação do relatório. Infra existe; faltam estes gatilhos |
| **Exclusão de conta e dados / export LGPD** | Procedimento obrigatório |

### 2.4 Localização (o app é indiano)

- `NumberFormat('#,##0', 'en_IN')` e `₹` espalhados por ~15 arquivos.
- `speech_to_text` com `localeId: 'en_IN'` → `pt_BR`.
- `voice_parser_service.dart` e `sms_parser_service.dart`: palavras-chave e comerciantes indianos (zomato, swiggy, dmart, UPI, dhaba). Precisam ser reescritos para PT-BR.
- Categorias e textos de UI em inglês → PT-BR, com a linguagem "educativa, acolhedora e não punitiva" do PRD.

### 2.5 O que o Spendify tem e o PRD **não** pede

**Decisão: nada é cortado.** Tudo permanece ativo e funcional. Mas cada item precisa de um ajuste para conviver com o modelo financeiro novo:

| Funcionalidade | Mantida como | Ajuste necessário |
|---|---|---|
| **Group splits** (grupos, convites, rateio, acertos — 5 tabelas, ~3 telas) | Feature extra do app completo | A despesa do rateio precisa apontar para uma conta/cartão e entrar no ledger sem distorcer a margem mensal. Definir se o valor lançado é o total pago ou só a cota do cliente |
| **Metas de poupança** | Feature extra | Contribuição para meta é **transferência**, não despesa — mesma regra do pagamento de fatura. Caso contrário infla a despesa do mês |
| **Importação por SMS** | Terceira fonte de importação, ao lado de CSV e áudio | `source = 'sms'` nas movimentações; parser precisa ser reescrito para bancos brasileiros (hoje é UPI/Índia). Decidir se conta no limite mensal do plano gratuito |
| **Insights automáticos** (`insights_service.dart`) | Leitura descritiva | O PRD coloca "recomendações automáticas de cortes" fora do escopo e reserva recomendação ao profissional. Manter como observação factual ("você gastou 30% mais em Mercado"), **nunca** como conselho, e separar visualmente das recomendações do profissional |
| **Widget de home** | Feature extra | Ler o saldo derivado novo, não o campo desnormalizado em `users` |

Consequência no cronograma: isso adiciona trabalho de integração nas Semanas 3-4 e 5-6 (ledger + regras de transferência para splits e metas) e amplia a superfície de testes. O PRD já aponta "escopo excessivo para um desenvolvedor em dois meses" como risco; mantendo tudo, a mitigação deixa de ser corte de escopo e passa a ser **piloto controlado e prazo**. Se a Semana 6 chegar com o painel profissional incompleto, o candidato natural a adiar (não remover) é o rateio em grupo.

---

## 3. Plano de implementação (8 semanas)

Alinhado ao cronograma do PRD. Premissa: 1 desenvolvedor.

### Fase 0 — Preparação (2-3 dias)
1. Fork/rename do projeto, `applicationId`, assets, licença MIT preservada (`LICENSE` + aviso de atribuição).
2. Feature flags criadas, **todas ligadas** — servem para adiar uma feature se o prazo apertar, não para cortar agora.
3. Localização base: `pt_BR`, `BRL`, `R$`; criar `lib/config/formatters.dart` e substituir todos os `en_IN`.
4. Categorias e textos em PT-BR.
5. Introduzir camada de repositório (`lib/data/`) entre controllers e Supabase — sem ela, as regras de fatura/parcela ficam espalhadas pela UI.

### Semanas 1-2 — Fundação: perfis, permissões e modelo financeiro
1. **Migrations SQL versionadas** (`supabase/migrations/`) — hoje não existe nenhuma; o schema está implícito no código.
2. Tabelas: `profiles` (role: client/professional/admin), `client_professional_links`, `plans`, `subscriptions`.
3. **RLS** por perfil e vínculo + testes de privacidade (profissional não vê cliente não vinculado; admin não vê detalhe financeiro).
4. Tabelas financeiras: `accounts`, `cards`, `card_invoices`, `debts`, `recurrences`, `installment_purchases`.
5. **Reescrever `transactions`**: `id`, `account_id`, `card_id`, `payment_method`, `source` (manual/csv/audio), `confirmation_status`, `installment_purchase_id`, `installment_number`, `transfer_group_id`.
6. Saldo derivado: view/função Postgres; remover `updateBalance`.
7. Fluxo de **diagnóstico inicial** (wizard multi-etapa sobre o onboarding atual).

**Pronto quando:** critérios 1, 6 e 15 do PRD passam.

### Semanas 3-4 — Registro e regras financeiras
1. Movimentação manual com todos os campos novos (conta/cartão, forma de pagamento, parcelamento).
2. **Parcelamento**: gerar N compromissos futuros na confirmação (critério 7).
3. **Cartões e faturas**: acumulado, fechamento, vencimento, despesa contabilizada na data da compra.
4. **Pagamento de fatura como transferência** — sem duplicar despesa (critério 8). Risco nº 4 do PRD; cobrir com testes.
5. **Transferências entre contas** neutras no total de receitas/despesas.
6. **Recorrências**: geração mensal + confirmação/ajuste por ocorrência.
7. **Áudio PT-BR**: `localeId: 'pt_BR'`, parser reescrito, tela de confirmação obrigatória com todos os campos editáveis, nenhum arquivo de áudio persistido (documentar — `speech_to_text` já transcreve em streaming) (critério 3).
8. **Importação CSV**: upload, mapeamento de colunas, prévia editável, dedupe por hash (reaproveitar de `sms_imported_hashes`), confirmação (critério 4) + limite de 1/mês no grátis (critério 5).
9. **SMS import mantido**: parser reescrito para bancos brasileiros, `source = 'sms'`, mesma tela de prévia e dedupe.
10. **Metas de poupança mantidas**: contribuição passa a ser transferência conta → meta, neutra na despesa do mês.

**Pronto quando:** critérios 2, 3, 4, 5, 7 e 8 passam, e as contribuições de meta não aparecem como despesa.

### Semanas 5-6 — Painéis, fechamento e plano de ações
1. Painel principal com os 5 blocos do PRD: resumo/margem, cartões, dívidas, categorias, histórico.
2. Histórico: comparação mensal de receitas, despesas, margem e dívidas (Syncfusion já está no projeto).
3. **Máquina de estados do fechamento mensal** + bloqueio de edição por estado (critério 9).
4. **Painel profissional** (rota e shell separados por role): clientes vinculados, estados, pendências, agregados financeiros, anotações privadas, próxima reunião.
5. Fluxo profissional: pedir complementação → revisar → aprovar (critério 10).
6. **Recomendações** com os 4 estados e decisão do cliente (critério 12).
7. **Reuniões**: data, horário, observações, link externo.

**Pronto quando:** critérios 9, 10 e 12 passam.

### Semana 7 — Relatório, planos, notificações e privacidade
1. **Relatório mensal** com os 8 blocos; liberado só após aprovação (critério 11).
2. **Exportação PDF** + export de dados; bloqueada no plano gratuito (critério 13). Avaliar `pdf` + `printing`.
3. Resumo exportável no plano sem gestão — rotulado como **não revisado profissionalmente**.
4. **Planos e gating**: gestão ativa libera app completo sem cobrança adicional (critério 14); liberação/retirada manual de acesso no piloto.
5. Alertas configuráveis do PRD + tela de preferências de notificação.
6. **Auditoria** das ações importantes; exclusão de conta e dados; textos de consentimento e privacidade.

**Pronto quando:** critérios 11, 13 e 14 passam + testes de privacidade.

### Semana 8 — Correções e piloto
1. Rodar os 15 critérios de aceitação de ponta a ponta.
2. Testes das regras de risco: duplicidade fatura/compra, variedade de CSVs, correções de áudio.
3. Onboarding das 5-10 famílias; instrumentar as métricas do piloto (adoção, qualidade dos dados, tempo de revisão, retenção).

---

## 4. Riscos do reaproveitamento

| Risco | Mitigação |
|---|---|
| O modelo de dados atual não suporta o PRD; migrar depois de construir telas custa retrabalho | Fazer a Fase 0 + Semanas 1-2 **antes** de qualquer tela nova |
| Supabase chamado direto da UI em todo o app | Camada de repositório na Fase 0 |
| Sem migrations versionadas | Criar `supabase/migrations/` já na Semana 1 |
| Sem testes (`test/` praticamente vazio) | Testes unitários obrigatórios para fatura, parcelas e transferências |
| Escopo excessivo p/ 1 dev em 2 meses (risco citado no PRD) — agravado por manter splits, metas, SMS, insights e widget | Piloto controlado com acesso manual; feature flags prontas para adiar (não remover) a feature menos crítica se a Semana 6 atrasar; splits é o primeiro candidato |
| Splits e contribuições de meta inflando a despesa do mês | Tratar contribuição de meta e cota de terceiros como transferência, com a mesma regra do pagamento de fatura; testes unitários junto com os de fatura |
| Insights automáticos confundidos com recomendação profissional | Separar visualmente; insights ficam descritivos, sem sugerir cortes |
| App inteiro em inglês/INR | Localizar na Fase 0, antes de novas telas |

---

## 5. Esforço estimado

| Bloco | Peso |
|---|---|
| Reaproveitado do Spendify | ~35% (auth, CRUD base, gráficos, notificações, tema, voz como estrutura, splits, metas, SMS, insights e widget mantidos) |
| Novo | ~65% (modelo financeiro, cartões/faturas/parcelas/recorrências/dívidas, CSV, fechamento, painel profissional, recomendações, relatório, planos, RLS, localização) |
| Integração das features mantidas ao ledger novo | Trabalho extra nas Semanas 3-4 e 5-6; sem ele, splits e metas distorcem a margem mensal |
