# Consultas do diagnóstico do piloto

Tudo aqui mora no schema `diagnostico`, criado pela migração
`0039_auditoria_do_piloto.sql`. Ele **não** é exposto pela API: as consultas
rodam no SQL Editor do Supabase (papel `postgres`) ou por um painel com a
`service_role`. O app não tem acesso, nem numa conta de administrador.

## Regras

- **Indicadores** (visões) não mostram pessoas e não pedem justificativa.
- **Consultas sobre alguém** (funções) exigem quem consulta e o motivo, e cada
  uma grava uma linha em `diagnostico.acessos`. Leia sempre por elas. O dono do
  banco consegue abrir a tabela `audit_events` direto, e isso o PostgreSQL não
  registra: é uma regra de trabalho, não uma trava.

## Triagem do dia

```sql
select * from diagnostico.painel_do_dia order by dia desc limit 14;
select * from diagnostico.fatais_abertos order by ts_utc desc;
```

Marcar um fatal como visto:

```sql
update diagnostico.alertas_fatais set visto_em = now(), visto_por = 'Seu nome'
where evento_id = '…';
```

Para receber um aviso, crie um Database Webhook do Supabase em `INSERT` na
tabela `diagnostico.alertas_fatais`. Ele não vem ligado.

## Investigar uma pessoa ou sessão

```sql
-- De quem pediu ajuda e informou o e-mail
select diagnostico.pseudonimo_de('email@exemplo.com', 'Seu nome', 'pediu ajuda pelo suporte');

-- Tudo o que houve numa sessão, em ordem
select * from diagnostico.session_timeline('id-da-sessao', 'Seu nome', 'investigar o erro X');

-- Tudo o que houve com uma pessoa num período
select * from diagnostico.user_timeline('pseudonimo', now() - interval '2 days', now(),
                                        'Seu nome', 'investigar o erro X');
```

Um toque, as requisições que ele gerou e o resultado têm o mesmo
`correlation_id`:

```sql
select ts_utc, event_type, action, payload->>'alvo' alvo, payload->>'tentativa' tentativa,
       duration_ms, success, error_code, payload->>'rollback' voltou_atras
from diagnostico.session_timeline('id-da-sessao', 'Seu nome', 'investigar o erro X')
where correlation_id = 'id-da-correlacao' order by ts_utc;
```

## Tempo por tela

```sql
select * from diagnostico.tempo_por_tela
where device_model like '%SM-A115M%' and aberturas >= 5
order by completo_p95 desc;
```

`conteudo_*` é o tempo até o primeiro conteúdo útil; `completo_*`, até a última
requisição da tela terminar e a tela ficar 300 ms sem pedir outra. Voltar para
uma tela já montada não conta.

## Erros, ações lentas e falhas por fluxo

```sql
select * from diagnostico.erros where ultimo > now() - interval '7 days' order by pessoas desc, vezes desc;
select * from diagnostico.acoes_lentas where vezes >= 5 order by p95 desc limit 20;
select * from diagnostico.falha_por_fluxo
where fluxo in ('efetivar','salvar','importar_csv','importar_sms','ler_csv','ler_sms','ler_audio')
order by pct_falha desc;
```

`ler_*` é a leitura do arquivo, das mensagens ou da fala. `importar_*` é a
gravação do que foi lido.

## Funil, regressões, bugs e quem sofre mais

```sql
select * from diagnostico.funil_do_primeiro_uso;
select * from diagnostico.regressoes order by pct_mais_lento desc nulls last;
select * from diagnostico.bugs_reportados(now() - interval '7 days', 'Seu nome', 'triagem da semana');
select * from diagnostico.usuarios_com_mais_falhas(7, 'Seu nome', 'triagem da semana');
```

O funil só enxerga quem aceitou o termo. `regressoes` compara cada versão com a
anterior e só mostra o item que piorou mais de 20% no p95, ou mais de 5 pontos
na taxa de falha, com ao menos 20 medidas em cada versão.

A imagem de um relato, se houver:

```sql
select encode(imagem, 'base64') from public.bug_report_anexos where relato_id = '…';
```

## Histórico depois dos 90 dias

```sql
select * from diagnostico.agregado_mensal order by mes desc, event_type, item;
```

Só entram grupos com três pessoas ou mais. Num piloto pequeno, muita coisa vai
ficar de fora: é o preço de o total não apontar ninguém.

## Quem consultou o quê

```sql
select em, quem, papel, consulta, motivo, pseudo_id from diagnostico.acessos order by em desc;
```
