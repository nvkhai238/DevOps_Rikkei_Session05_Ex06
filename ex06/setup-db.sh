#!/usr/bin/env bash
# Prerequisite from Session 4: external network quickbite-net and a standalone PostgreSQL container quickbite-db.
# Idempotent: creates only what is missing, then makes sure the 4 service databases exist.
set -euo pipefail
PG_PASSWORD=${PG_PASSWORD:-postgres}

docker network inspect quickbite-net >/dev/null 2>&1 || docker network create quickbite-net
docker container inspect quickbite-db >/dev/null 2>&1 || docker run -d --name quickbite-db --network quickbite-net \
  -e POSTGRES_PASSWORD="$PG_PASSWORD" -v quickbite-db-data:/var/lib/postgresql/data postgres:16-alpine
docker start quickbite-db >/dev/null

until docker exec quickbite-db pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; do sleep 1; done
for db in quickbite_user_db quickbite_restaurant_db quickbite_order_db quickbite_notification_db; do
  docker exec quickbite-db psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$db'" | grep -q 1 \
    || docker exec quickbite-db createdb -U postgres "$db"
done
docker exec quickbite-db psql -U postgres -c '\l quickbite*'
