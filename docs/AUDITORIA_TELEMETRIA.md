# Auditoria de uso e diagnóstico do piloto

O registro serve para reconstruir a sessão de quem participa do piloto: o que a
pessoa fez, quanto demorou, o que falhou e em qual aparelho e versão. As
consultas prontas estão em [ANALITICO.md](ANALITICO.md).

**Situação:** as migrações `0039_auditoria_do_piloto.sql` e
`0042_agendar_retencao_do_diagnostico.sql` estão em produção desde 23/12/2026.
Quem aceita o termo passa a enviar eventos. Sem o aceite, só sai do aparelho o
relato que a própria pessoa mandar.

## Como um dado percorre o caminho

1. O app chama `audited('acao', …)` ou `AuditLogger.registrar(…)`.
2. O `Redactor` descarta tudo o que não está na lista de permitidos.
3. O evento vai para o disco. Erro é gravado na hora, antes de qualquer envio;
   o resto, em grupos de 20 ou a cada 2 segundos.
4. Com o termo aceito, os lotes vão ao servidor a cada minuto, quando a rede
   volta e quando o app vai para segundo plano. Se falha, a espera dobra de 5
   segundos até 15 minutos.
5. O banco confere o aceite, aplica a **própria** lista de permitidos e troca a
   conta por um pseudônimo. O `id` do evento impede duplicação no reenvio.

Sem resposta ao termo, os passos 4 e 5 não acontecem: fica só o log local. Com o
termo recusado, nem o log local existe.

## Catálogo de eventos

Todo evento leva: `id`, `ts_utc`, `tz_offset`, `user_pseudo_id`, `session_id`,
`installation_id`, `app_version`, `build`, `event_type`, `severity`, `screen`,
`device_model`, `os_version` e `network_type`. Quando se aplica, leva também
`action`, `duration_ms`, `success`, `error_code` e `correlation_id`.

| `event_type` | Quando | Campos do `payload` |
| --- | --- | --- |
| `sessao_inicio` | O app abre, ou volta depois de 30 min no fundo | `inicio`, `idioma`, `tema`, `memoria_mb` |
| `sessao_fim` | Descoberto na abertura seguinte | — |
| `encerramento_anormal` | A sessão anterior acabou com o app em primeiro plano (`fatal`) | — |
| `tela` | O cliente sai de uma tela, ou o app vai para o fundo | `origem`, `primeiro_quadro_ms`, `conteudo_ms`, `completo_ms`, `requisicoes`, `retorno`, `interrompida`, `quadros`, `quadros_lentos`, `pior_quadro_ms`, `memoria_mb` |
| `acao` | Uma ação termina | `entidade_id`, `faixa_valor`, `otimista`, `rollback`, `desfazer` |
| `requisicao` | Uma chamada ao Supabase termina | `alvo`, `metodo`, `status`, `bytes`, `tentativa` |
| `erro` | Erro não tratado, ou falha de uma ação | `erro_tipo`, `mensagem`, `pilha`, `trilha`, `repeticoes` |
| `travamento` | Um quadro passa de 700 ms | `construcao_ms`, `desenho_ms` |
| `importacao` | Lê CSV, SMS ou áudio; grava ou cancela um CSV | `fonte`, `modelo` (`usuario`, `pronto` ou `generico`, nunca o banco), `motivo` e as contagens abaixo |
| `exportacao` | Gera um PDF | `tamanho_kb` |
| `permissao` | Uma permissão muda | `permissao`, `estado` |
| `sincronizacao` | O envio volta a funcionar depois de falhar | `falhas`, `fila` |
| `alerta` | Um aviso é mostrado ou agendado | `alerta`, `agendados` |
| `plano` | O plano é conhecido ou muda | `plano` |
| `relato` | O cliente envia um relato | `relato_id` |

- **Contagens das importações:** `linhas`, `linhas_com_erro`, `erros_data`,
  `erros_valor`, `recebidas`, `processadas`, `ignoradas_antigas`,
  `ignoradas_repetidas`, `ignoradas_nao_financeiras`, `sem_lancamento`.
- **`faixa_valor`:** `0-50`, `50-100`, `100-500`, `500-1000`, `1000-5000` ou
  `5000+`, calculada no aparelho.
- **`mensagem`:** só sobrevivem palavras de um vocabulário técnico fechado. O
  resto vira `▢`, e número vira `#`.
- **`pilha`:** só arquivo, linha e função do código do app.
- **`trilha`:** os últimos 50 passos, cada um com tipo, tela, ação, alvo,
  duração e resultado.
- **Telas, ações e alvos** vêm de listas fechadas em
  `lib/auditoria/nomes_do_app.dart`. Um teste falha quando o app ganha um nome
  que não está lá.
- **Erro repetido:** os iguais dentro de 10 segundos viram uma contagem.

### Transações e Extrato

A aba aberta, o tipo de filtro usado e o formato exportado vão no próprio nome da
ação (`aba_*`, `filtro_*`, `exportar_extrato_*`), nunca o que se buscou ou
filtrou. Uma efetivação feita no Extrato se reconhece por `tela = extrato`.

### Correlação

`audited` cria um `correlation_id` por toque. As requisições feitas dentro dele,
o erro e o resultado levam o mesmo id. Uma ação dentro de outra não abre uma
segunda.

## O que não é coletado

- Senhas, tokens, chaves, cookies e códigos de verificação.
- Valores exatos, saldos, limites, descrições e nomes de contas, cartões,
  categorias e tags.
- Texto de SMS, áudio, conteúdo de CSV, número de conta ou cartão e anexos.
- Nome, e-mail, telefone, localização, contatos, lista de apps, ID de
  publicidade, IMEI, serial e MAC.
- Capturas de tela automáticas.

O aparelho é identificado só por um `installation_id` sorteado pelo app. Não há
SDK de terceiros, e um teste falha se um deles entrar no `pubspec.yaml`.

**A exceção é o que o cliente escreve.** Em "Reportar problema" ele digita uma
descrição e pode anexar uma imagem. O app troca valores, e-mails e números por
marcadores e retira os metadados da imagem, mas não reconhece um nome próprio
dentro da frase. Por isso o envio só acontece depois da tela de revisão.

## Base legal, finalidade e direitos (LGPD)

- **Base:** consentimento (art. 7º, I), pedido em separado e opcional. Recusar
  não limita o app.
- **Finalidade:** encontrar e corrigir falhas e lentidão durante o piloto.
- **Registro do aceite:** tabela `consents`, tipo `piloto_diagnostico`, com
  usuário, versão do termo e hora. Versão nova do termo pergunta de novo.
- **Revogar:** Perfil > Privacidade e dados. A coleta para na hora e a fila é
  apagada, mesmo sem rede, junto com um relato que ainda não saiu. O que já foi
  enviado fica até a retenção ou até o cliente apagar.
- **Acesso e portabilidade:** "Meus dados de diagnóstico" > Exportar.
- **Exclusão:** "Apagar meus dados de diagnóstico". Excluir a conta faz o mesmo.
- **Relatos:** enviar um relato é um ato próprio do cliente e não depende do
  termo.

A escolha da base legal e os textos precisam do aval de quem responde pela
privacidade do produto.

## Retenção

`diagnostico.aplicar_retencao()` apaga eventos, relatos e imagens com mais de 90
dias. Antes, soma cada mês em `diagnostico.agregado_mensal`, só com grupos de
três pessoas ou mais. A migração 0042 liga a extensão `pg_cron` e a agenda para
todo dia às 06:17 UTC. Para conferir:

```sql
select jobname, schedule, active from cron.job where jobname = 'retencao-do-diagnostico';
```

## Armazenamento e acesso

| Quem | `audit_events` | Relatos | Schema `diagnostico` |
| --- | --- | --- | --- |
| Sem login | Nada | Nada | Nada |
| Cliente, pelo app | Insere os próprios, com o termo aceito; lê os próprios | Envia por função (até 20 por dia); lê os próprios | Nada |
| Painel (`service_role`) | Só por função, com nome e motivo | Só por função | Indicadores e funções |
| Dono do banco (`postgres`) | Lê; não altera nem apaga sem querer | Lê | Tudo |

- `evento_proprio_insere` e `evento_proprio_le` comparam `user_pseudo_id` com o
  pseudônimo da sessão. Não há política de alteração nem de exclusão.
- O gatilho `so_acrescenta` recusa alterar e apagar, até para o dono do banco.
  As duas exceções são a retenção e a exclusão pedida pelo cliente.
- Cada consulta sobre uma pessoa fica em `diagnostico.acessos`. O dono do banco
  consegue contornar isso lendo a tabela direto: é um limite do PostgreSQL.
- Evento `fatal` abre uma linha em `diagnostico.alertas_fatais`.

## Decisões e limites

- **Sem partição mensal.** O volume do piloto não justifica. A migração diz
  quando rever.
- **O envio não é comprimido.** A documentação do Supabase só mostra corpo
  comprimido em Edge Functions, não na API de dados que usamos. Os campos comuns
  vão uma vez por lote. O log local antigo é comprimido.
- **Sem tela de administrador no app.** A leitura geral nunca passa pelo app; o
  painel são as visões do banco.
- **Conflitos de sincronização não existem hoje:** o app não grava lançamento
  sem rede. A fila medida é a da própria auditoria.
- **SMS desligado no piloto** (`FeatureFlags.smsImport`). A contagem de SMS só
  volta a existir se a leitura for religada.
- **Uso de memória** é medido no início da sessão e ao sair de cada tela.
- **No iPhone** o modelo do aparelho sai como desconhecido.
- **Fila cheia:** acima de 5 MB sai o lote mais antigo, nunca um erro.
- **Queda do app:** até 2 segundos de eventos comuns podem se perder. Erros não.

## Desempenho

Medido em 23/12/2026 no SM-A115M, em modo profile, duas rodadas. Cada ação da
medição faz três pedidos à rede (simulada), o que gera quatro eventos.

| Medida | Limite | Resultado |
| --- | --- | --- |
| Custo extra por ação (p95) | 5 ms | 2,3 ms |
| CPU extra, com uma ação por segundo | 2 pontos | 0,3 a 1,7 ponto |
| Gravar um erro no disco, na hora (p95) | — | 5,6 ms |
| Ligar a auditoria na abertura do app | — | 55 a 60 ms |
| Tempos das telas antes e depois | sem piora | **não medido** |

A CPU é a fração de um núcleo gasta pelo processo, com uma animação na tela nas
duas situações. O erro é gravado de forma síncrona de propósito: o app pode
morrer na linha seguinte.

O tempo das telas sai do roteiro de `tool/perf`, contra a medição de base de
[PERFORMANCE.md](PERFORMANCE.md). O roteiro precisa aceitar o termo do piloto
depois do login.

## Testes

| O que prova | Onde |
| --- | --- |
| Nenhum dado sensível plantado sai | `test/redactor_test.dart` |
| Fila, reinício, reenvio sem duplicar, revogação, custo | `test/auditoria_registro_test.dart` |
| Termo, chave, "Meus dados" e "Reportar problema" | `test/diagnostico_telas_test.dart` |
| Listas em dia, app e banco com os mesmos campos, estes textos iguais aos do app | `test/auditoria_listas_test.dart` |
| RLS, aceite, exclusão, retenção e registro de acesso | `supabase/tests/0019_auditoria_do_piloto.sql` |

## Texto do termo de participação

Versão `2026-12-1`. Título: "Termo de participação no piloto".

**Para quê**

Este app está em teste. Com os dados de uso, conseguimos ver onde ele falha ou demora no seu aparelho e corrigir. Eles não servem para propaganda e não são vendidos.

**O que é coletado**

As telas que você abre e quanto tempo levam para carregar. As ações que você faz (por exemplo, "salvar despesa"), quanto demoram e se deram certo. Os erros do app. O modelo do aparelho, a versão do Android e a do app, o tipo de conexão e as permissões que você deu ou negou.

**O que nunca é coletado**

Valores exatos, saldos e limites: no máximo uma faixa, como "100 a 500". Descrições e nomes de contas, cartões e categorias. Texto de SMS, áudio e conteúdo de planilha. Senha, e-mail, telefone, seu nome, localização, contatos e capturas de tela.

**Por quanto tempo**

Noventa dias. Depois disso ficam só totais, sem ligação com você.

**Quem vê**

Só a equipe que desenvolve o app. Os dados ficam sob um código, e não sob o seu nome, e cada consulta a eles fica registrada.

**Como desligar**

Em Perfil, Privacidade e dados. A coleta para na hora, e o app continua funcionando igual. Lá você também vê, exporta e apaga o que já foi enviado.

## Texto da política de privacidade

Versão `2026-12-4`.

**O que guardamos**

As movimentações que você registra, suas contas, cartões, dívidas e contas fixas, e o fechamento de cada mês. Seu nome e e-mail, para identificar a conta.

**O que NÃO guardamos**

O áudio dos lançamentos por voz: o app recebe só o texto. Quem transforma a fala em texto é o serviço de voz do celular (em geral, o do Google), que pode enviar o áudio pela internet para isso. Sua senha, que fica com o provedor de login, não conosco. E este app não lê os seus SMS.

**Dados de diagnóstico do piloto**

Enquanto o app está em teste, e só se você aceitar o termo de participação, registramos como ele se comporta: telas abertas, tempos, ações e se deram certo, erros, modelo do aparelho, versões e tipo de conexão. Nunca valores exatos, descrições, nomes, áudio, senha, e-mail ou localização. A base é o seu consentimento, e a finalidade é corrigir falhas. Ficam guardados por 90 dias, sob um código e não sob o seu nome; depois restam só totais. Quando você reporta um problema, vai também o que você escreveu e a imagem que anexou, depois de revisar.

**Quem pode ver**

Você. E o profissional vinculado à sua conta, se você tiver autorizado o acompanhamento — e só os seus dados, nunca os de outra família. Os dados de diagnóstico são vistos só por quem desenvolve o app, e cada consulta fica registrada. O administrador do sistema gerencia contas e planos e NÃO enxerga detalhe financeiro de ninguém. Isso não é promessa de texto: é regra no banco de dados, verificada por teste automático.

**Por quanto tempo**

Enquanto a conta existir. Quando você excluir a conta, os dados são apagados junto, sem cópia para recuperar. Os dados de diagnóstico duram 90 dias.

**O que você pode fazer a qualquer momento**

Exportar tudo o que temos sobre você, em JSON e em planilha. Excluir a conta e os dados. Desligar qualquer aviso. Desligar o diagnóstico do piloto, ver, exportar e apagar o que ele enviou. Tudo em Privacidade e dados, sem precisar pedir a ninguém.

**Registro das ações**

Ações sensíveis — aprovar um mês, exportar dados, aceitar um termo — ficam registradas com quem fez e quando. Pelo app, ninguém altera nem apaga esse registro: é o que permite conferir depois o que aconteceu. Ele é apagado junto quando você exclui a conta.

**O que este app não é**

Não é consultoria de investimento e não vende produto financeiro. O relatório organiza os dados que você mesmo registrou; quando não tiver passado pela revisão de um profissional, ele diz isso em cima da primeira página.
