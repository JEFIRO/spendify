-- Liga o pg_cron e agenda a limpeza de 90 dias do diagnóstico, que a 0039 só
-- agenda quando a extensão já está ativa. Todo dia às 06:17 UTC (03:17 em
-- Brasília). Rodar de novo só atualiza o mesmo agendamento.
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('retencao-do-diagnostico', '17 6 * * *',
                     'select diagnostico.aplicar_retencao()');
