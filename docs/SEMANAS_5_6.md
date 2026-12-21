# Semanas 5-6 — Painéis, fechamento e plano de ações

Registro do que foi feito, e por quê. Não é plano: é o que ficou em pé.

## O que entrou

| # | Item | Onde |
|---|------|------|
| 3 | Máquina de estados do fechamento + bloqueio de edição (critério 9) | `eab6751` |
| 4 | Painel profissional: clientes, estados, pendências, agregados, anotações, próxima reunião | `d4974a0` |
| 5 | Fluxo de revisão: pedir complementação → revisar → aprovar (critério 10) | `d4974a0` |
| 6 | Recomendações com os 4 estados e decisão do cliente (critério 12) | `cbef499` |
| 7 | Reuniões: data, horário, observações, link externo | `cbef499` |

Os itens **1 e 2** (painel principal com os 5 blocos, comparação mensal) são
de outra sessão, que trabalha em `lib/view/monthly/`.

## As três regras que não são óbvias

### 1. Anotações privadas invertem a visibilidade do app inteiro

Em toda outra tabela, o cliente é dono e o profissional vinculado espia. Em
`professional_notes` é o contrário: o profissional é dono e **o cliente não
vê nada**. São as notas de quem atende — o que ainda não se diz na cara do
cliente.

Por isso nenhuma política de leitura menciona `client_id`. Um
`or auth.uid() = client_id` escrito ali por simetria, no automático, abriria
as anotações para a pessoa sobre quem elas falam. O teste `0009` existe
sobretudo para provar os zeros.

### 2. Quem propõe não é quem decide

Uma recomendação tem quatro estados: pendente, aceita, **dispensada**, feita.
Dispensada não é falha — recusar é resposta, e é justamente o que serve para
a próxima conversa.

O ponto da tabela não é guardar conselho, é guardar **quem decidiu**. O
gatilho recusa o profissional marcando "aceita" no lugar do cliente; sem
isso, a tabela viraria a lista de desejos de quem atende e o histórico
deixaria de dizer o que o cliente escolheu.

### 3. Nas reuniões o sentido se inverte de novo

Quem marca é o profissional, que tem a agenda. O cliente só escreve o que
quer tratar. A política de `update` precisa deixá-lo escrever, senão ele não
tem onde dizer isso; é o gatilho que impede o resto, porque deixar a política
solta permitiria mudar a data na agenda alheia — duas agendas discordando do
mesmo horário.

## Decisões de implementação

- **`client_overview` é `security_invoker`.** Junta saldo, mês, dívida,
  faturas, pendências, próxima reunião e recomendações sem resposta em uma
  consulta. Com dez clientes, cinco chamadas cada seriam cinquenta. Como é
  invoker, a RLS de cada tabela continua valendo, e **nenhuma consulta do
  repositório filtra por vínculo à mão**: consulta que se protege sozinha
  mente, porque basta esquecer um `where` para vazar e nada avisa.

- **O profissional não passa por onboarding nem diagnóstico.** Ele não lança
  dinheiro, revisa o de outros; o fluxo do cliente pediria a renda dele.

- **Os dois lados leem o mesmo estado com palavras diferentes.** "Esperando
  você" para o cliente, "Esperando resposta" para o profissional. É outra
  pessoa olhando.

- **"Meu plano" fica logo depois de "A confirmar" no perfil**, porque as duas
  esperam pelo cliente. Enterrado no fim da lista, uma recomendação ficaria
  sem resposta por não ter sido vista.

- **Aprovar avisa quando o mês tem pendente.** Aprovar assim libera um
  relatório que descreve um mês incompleto. E pedir complementação exige
  dizer o que falta, porque o cliente age a partir daquele texto.

## Migrações

| Arquivo | O quê |
|---|---|
| `0013_month_closures.sql` | Tabela, os 4 estados, tranca do mês |
| `0014_month_closure_transitions.sql` | Quem pode mover o quê |
| `0015_professional_notes.sql` | Anotações privadas (visibilidade invertida) |
| `0016_client_overview.sql` | A view do painel |
| `0017_recommendations.sql` | Recomendações e a decisão do cliente |
| `0018_meetings.sql` | Reuniões, e a próxima reunião na view |
| `0019_revoke_trigger_functions.sql` | Gatilhos fora da API pública |

## Testes sob RLS

Todos rodam com `set local role authenticated` — a service role ignora RLS e
passariam sem provar nada.

| Arquivo | Asserções |
|---|---|
| `0008_month_closure.sql` | 12 |
| `0009_professional_privacy.sql` | 8 |
| `0010_recommendations_meetings.sql` | 10 |

## O que ficou em aberto

- **Nada foi testado no celular** desde a tela de pendentes. Para abrir o
  painel profissional é preciso entrar com a conta `professional` — a do
  Carlos cai na home de cliente, que é o comportamento correto.
- As cinco funções de RLS (`is_my_client`, `owns_or_advises`, `app_role`,
  `active_plan`, `is_group_member`) seguem chamáveis por qualquer usuário
  logado. É escolha: as políticas rodam com o papel de quem consulta.
- Proteção contra senha vazada continua desligada no Supabase — é um botão
  no painel, decisão do dono do projeto.
- `LICENSE` ausente enquanto o `README.md` afirma MIT.
