#!/usr/bin/env bash
# Monta o banco local da medição: migrações do repositório + massa de dados.
# Precisa de um PostgreSQL local em 127.0.0.1:55432 com autenticação trust, por
# exemplo um cluster descartável criado com initdb numa pasta temporária.
#
#   PSQL="/c/Program Files/PostgreSQL/18/bin/psql.exe" tool/perf/preparar.sh
#
# MIGRACOES_EXTRAS aponta para SQL ainda não aprovado (docs/perf/*.sql), para
# validá-lo aqui antes de qualquer revisão.
set -euo pipefail
cd "$(dirname "$0")/../.."
export PGCLIENTENCODING=UTF8 PGOPTIONS='--client-min-messages=warning'
PSQL="${PSQL:-psql}"
porta="${PERF_PG_PORTA:-55432}"
sql() { "$PSQL" -h 127.0.0.1 -p "$porta" -U postgres -v ON_ERROR_STOP=1 -q "$@"; }

sql -c 'drop database if exists perf with (force)' -c 'drop database if exists perf_semente with (force)' \
    -c 'create database perf_semente'
arquivos=(-f tool/perf/auth_stub.sql)
for m in supabase/migrations/*.sql ${MIGRACOES_EXTRAS:-}; do arquivos+=(-f "$m"); done
sql -d perf_semente "${arquivos[@]}" -f tool/perf/semente.sql > /dev/null
sql -c 'create database perf template perf_semente'
sql -d perf -At -c "select count(*) || ' linhas do cliente de teste' from public.transactions where user_id = '10000000-0000-4000-8000-000000000001'"
