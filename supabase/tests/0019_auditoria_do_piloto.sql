-- Auditoria do piloto: ninguém lê o que é de outro, nada entra sem o termo,
-- nada sensível passa da segunda barreira, e apagar apaga mesmo.
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-0000000a9001','a@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a9002','b@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-0000000a9003','c@exemplo.com','00000000-0000-0000-0000-000000000000','authenticated','authenticated');

create temp table r(etapa text, ok boolean, obtido text);
grant all on r to anon, authenticated, service_role;
create function pg_temp.lote(p_n int, p_dados jsonb default '{}', p_tipo text default 'acao', p_sev text default 'info')
returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object(
    'id', ('00000000-0000-4000-8000-' || lpad(p_n::text, 12, '0')),
    'ts', now(), 'tipo', p_tipo, 'sev', p_sev, 'tela', 'home', 'acao', 'efetivar', 'ms', 120,
    'ok', true, 'rede', 'wifi', 'p', p_dados)) $$;
create function pg_temp.ctx() returns jsonb language sql as $$
  select '{"sessao":"11111111-1111-4111-8111-111111111111","instalacao":"22222222-2222-4222-8222-222222222222",
           "versao":"1.0.0","build":"1","modelo":"SM-A115M","sistema":"Android 12","fuso":-180}'::jsonb $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9001","role":"authenticated"}';

do $$ begin
  perform public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(1));
  insert into r values ('01. sem termo aceito, nada entra', false, 'entrou');
exception when insufficient_privilege then
  insert into r values ('01. sem termo aceito, nada entra', true, 'recusado');
end $$;

select public.responder_termo_do_piloto(true, '2026-12-1', now());
select public.responder_termo_do_piloto(true, '2026-12-1', now());
insert into r select '02. o aceite fica registrado uma vez, com versão e hora',
  count(*) = 1 and bool_and(versao = '2026-12-1' and aceito_em is not null), count(*)::text
  from public.consents where tipo = 'piloto_diagnostico';

select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(1));
select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(1));
insert into r select '03. reenviar o lote não duplica', count(*) = 1, count(*)::text from public.audit_events;

-- Dados sensíveis plantados num lote de app adulterado.
select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(2, '{
  "valor": 1234.56, "descricao": "Mercado do Zé", "email": "a@exemplo.com",
  "mensagem": "Compra de R$ 99,90 no NUBANK", "motivo": "a@exemplo.com",
  "alvo": "transactions", "status": 200,
  "pilha": ["senha=123456"], "entidade_id": "4111 1111 1111 1111",
  "trilha": [{"tipo":"acao","tela":"home","nome":"Maria"}, "texto solto", {"acao":"R$ 10"}]}'));
insert into r select '04. o banco descarta campo e valor fora da lista',
  payload = '{"alvo":"transactions","status":200,"trilha":[{"tipo":"acao","tela":"home"}]}'::jsonb, payload::text
  from public.audit_events where id = '00000000-0000-4000-8000-000000000002';

do $$ begin
  update public.audit_events set screen = 'x';
  insert into r values ('05. o app não altera evento', false, 'alterou');
exception when insufficient_privilege then insert into r values ('05. o app não altera evento', true, 'recusado'); end $$;
do $$ begin
  delete from public.audit_events;
  insert into r values ('06. o app não apaga evento', false, 'apagou');
exception when insufficient_privilege then insert into r values ('06. o app não apaga evento', true, 'recusado'); end $$;
do $$ begin
  perform count(*) from diagnostico.identidades;
  insert into r values ('07. o app não enxerga o schema de diagnóstico', false, 'leu');
exception when insufficient_privilege then insert into r values ('07. o app não enxerga o schema de diagnóstico', true, 'recusado'); end $$;

-- B, com termo aceito.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9002","role":"authenticated"}';
select public.responder_termo_do_piloto(true, '2026-12-1', now());
insert into r select '08. B não lê os eventos de A', count(*) = 0, count(*)::text from public.audit_events;
insert into r select '09. nem o resumo os conta', (public.resumo_dos_meus_diagnosticos()->>'total')::int = 0,
  public.resumo_dos_meus_diagnosticos()->>'total';
reset role;
create temp table quem as select user_id, pseudo_id from diagnostico.identidades;
grant select on quem to authenticated, service_role;
set local role authenticated;
do $$ begin
  insert into public.audit_events(id, ts_utc, user_pseudo_id, session_id, installation_id, event_type)
  select gen_random_uuid(), now(), pseudo_id, gen_random_uuid(), gen_random_uuid(), 'tela'
  from quem where user_id = '00000000-0000-0000-0000-0000000a9001';
  insert into r values ('10. B não grava em nome de A', false, 'gravou');
exception when insufficient_privilege then insert into r values ('10. B não grava em nome de A', true, 'recusado'); end $$;

select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(3));
select public.responder_termo_do_piloto(false, '2026-12-1', now());
do $$ begin
  perform public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(4));
  insert into r values ('11. depois de revogar, nada mais entra', false, 'entrou');
exception when insufficient_privilege then insert into r values ('11. depois de revogar, nada mais entra', true, 'recusado'); end $$;
insert into r select '12. quem revogou ainda vê o que enviou', count(*) = 1, count(*)::text from public.audit_events;

-- C relata um problema sem ter aceitado o termo.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9003","role":"authenticated"}';
select public.enviar_relato(jsonb_build_object('id','33333333-3333-4333-8333-333333333333','em',now(),
  'categoria','erro','descricao','A tela ficou branca','tela','home','sessao','11111111-1111-4111-8111-111111111111',
  'instalacao','22222222-2222-4222-8222-222222222222','versao','1.0.0','build','1','modelo','SM-A115M',
  'sistema','Android 12','rede','wifi','trilha','[{"tipo":"tela","tela":"home","x":"Nubank"}]'::jsonb,
  'imagem', encode('png','base64')));
insert into r select '13. o relato revisado entra sem o termo, com a trilha limpa',
  count(*) = 1 and bool_and(trilha = '[{"tipo":"tela","tela":"home"}]'::jsonb), max(trilha::text) from public.bug_reports;
insert into r select '14. a imagem também', count(*) = 1, count(*)::text from public.bug_report_anexos;
insert into r select '15. a exportação geral traz o relato',
  jsonb_array_length(public.export_my_data()->'problemas_relatados') = 1, 'ok';
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9001","role":"authenticated"}';
insert into r select '16. A não vê o relato nem a imagem de C',
  (select count(*) from public.bug_reports) + (select count(*) from public.bug_report_anexos) = 0, 'ok';

-- Fatal gera alerta.
select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(5, '{}', 'encerramento_anormal', 'fatal'));

reset role; set local role anon; set local request.jwt.claims = '{"role":"anon"}';
do $$ begin
  perform count(*) from public.audit_events;
  insert into r values ('17. sem login não se lê nada', false, 'leu');
exception when insufficient_privilege then insert into r values ('17. sem login não se lê nada', true, 'recusado'); end $$;
do $$ begin
  perform public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(6));
  insert into r values ('18. nem se grava', false, 'gravou');
exception when insufficient_privilege then insert into r values ('18. nem se grava', true, 'recusado'); end $$;

-- Painel: lê por função, com nome e motivo, e fica anotado.
reset role; set local role service_role;
do $$ begin
  perform count(*) from public.audit_events;
  insert into r values ('19. nem o painel lê a tabela direto', false, 'leu');
exception when insufficient_privilege then insert into r values ('19. nem o painel lê a tabela direto', true, 'recusado'); end $$;
do $$ begin
  perform * from diagnostico.session_timeline('11111111-1111-4111-8111-111111111111', '', '');
  insert into r values ('20. consulta sem nome e motivo é recusada', false, 'aceitou');
exception when invalid_parameter_value then insert into r values ('20. consulta sem nome e motivo é recusada', true, 'recusado'); end $$;
insert into r select '21. a linha do tempo da sessão vem em ordem', count(*) = 4, count(*)::text
  from diagnostico.session_timeline('11111111-1111-4111-8111-111111111111', 'Dev Teste', 'investigar erro');
insert into r select '22. o acesso fica anotado por pessoa consultada', count(*) = 2, count(*)::text
  from diagnostico.acessos where consulta = 'session_timeline' and quem = 'Dev Teste';
insert into r select '23. o fatal abre um alerta', count(*) = 1, count(*)::text from diagnostico.fatais_abertos;
insert into r select '24. bugs reportados com contexto', count(*) = 1 and bool_and(tem_imagem), count(*)::text
  from diagnostico.bugs_reportados(now() - interval '1 day', 'Dev Teste', 'triagem da semana');
insert into r select '25. usuários com mais falhas', count(*) = 1, count(*)::text
  from diagnostico.usuarios_com_mais_falhas(7, 'Dev Teste', 'triagem da semana');
insert into r select '26. pseudônimo pelo e-mail', p = (select pseudo_id from quem where user_id = '00000000-0000-0000-0000-0000000a9001'), 'ok'
  from diagnostico.pseudonimo_de('A@exemplo.com', 'Dev Teste', 'pediu ajuda') p;
insert into r select '27. as visões de indicador respondem',
  (select count(*) from diagnostico.tempo_por_tela) + (select count(*) from diagnostico.erros)
  + (select count(*) from diagnostico.acoes_lentas) + (select count(*) from diagnostico.falha_por_fluxo)
  + (select count(*) from diagnostico.funil_do_primeiro_uso) + (select count(*) from diagnostico.regressoes)
  + (select count(*) from diagnostico.painel_do_dia) > 0, 'ok';

reset role;
do $$ begin
  update public.audit_events set screen = 'x';
  insert into r values ('28. nem o dono do banco altera sem querer', false, 'alterou');
exception when insufficient_privilege then insert into r values ('28. nem o dono do banco altera sem querer', true, 'recusado'); end $$;
do $$ begin
  delete from diagnostico.acessos;
  insert into r values ('29. o registro de acessos não se apaga', false, 'apagou');
exception when insufficient_privilege then insert into r values ('29. o registro de acessos não se apaga', true, 'recusado'); end $$;

-- Apagar os próprios dados.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9001","role":"authenticated"}';
select public.apagar_meus_diagnosticos();
insert into r select '30. apagar meus dados apaga os eventos', count(*) = 0, count(*)::text from public.audit_events;
select public.registrar_eventos(pg_temp.ctx(), pg_temp.lote(7));
reset role;
insert into r select '31. e quem continua recomeça com outro pseudônimo', i.pseudo_id <> q.pseudo_id, 'ok'
  from diagnostico.identidades i join quem q using (user_id) where user_id = '00000000-0000-0000-0000-0000000a9001';
insert into r select '32. os de B continuam', count(*) = 1, count(*)::text from public.audit_events e
  join quem q on q.pseudo_id = e.user_pseudo_id;

-- Excluir a conta leva tudo.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000a9003","role":"authenticated"}';
select public.delete_my_account();
reset role;
insert into r select '33. excluir a conta leva os relatos', count(*) = 0, count(*)::text from public.bug_reports;

-- Retenção: três pessoas num mês fechado viram total; duas, não.
insert into auth.users(id, email) select ('00000000-0000-0000-0000-0000000a90' || n)::uuid, n || '@exemplo.com' from generate_series(11, 13) n;
insert into diagnostico.identidades(user_id) select ('00000000-0000-0000-0000-0000000a90' || n)::uuid from generate_series(11, 13) n;
insert into public.audit_events(id, ts_utc, user_pseudo_id, session_id, installation_id, app_version, event_type, action, duration_ms, success)
  select gen_random_uuid(), '2026-08-10', pseudo_id, gen_random_uuid(), gen_random_uuid(), '0.9', 'acao', a, 100, true
  from diagnostico.identidades i, unnest(array['efetivar','pagar_fatura']) a
  where user_id::text like '%a901%' and (a = 'efetivar' or user_id::text not like '%a9013');
select diagnostico.aplicar_retencao('2026-09-05');
insert into r select '34. dentro de 90 dias nada some', count(*) = 5, count(*)::text from public.audit_events where app_version = '0.9';
insert into r select '35. só vira total o grupo com três pessoas ou mais', string_agg(item || vezes, ',') = 'efetivar3', string_agg(item || vezes, ',')
  from diagnostico.agregado_mensal where mes = '2026-08-01';
select diagnostico.aplicar_retencao('2026-11-20');
insert into r select '36. depois de 90 dias só resta o total',
  (select count(*) from public.audit_events where app_version = '0.9') = 0
  and (select count(*) from diagnostico.agregado_mensal where mes = '2026-08-01') = 1, 'ok';

select etapa, case when ok then 'PASSOU' else 'FALHOU' end as resultado, obtido
from r order by etapa;

rollback;
