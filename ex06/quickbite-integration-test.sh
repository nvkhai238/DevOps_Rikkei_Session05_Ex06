#!/usr/bin/env bash
# Usage: ./quickbite-integration-test.sh [run|clean]
#   run   : build jars, docker compose up -d --build, wait for PostgreSQL, smoke-test the Gateway
#   clean : docker compose down
set -uo pipefail
cd "$(dirname "$0")"

GREEN='\033[1;32m'; RED='\033[1;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
DB_CONTAINER=${DB_CONTAINER:-quickbite-db}
PG_TRIES=5                                   # pg_isready every 2s, 5 tries = 10s
HEALTH_URL=${HEALTH_URL:-http://localhost:8080/api/v1/users/actuator/health}
HEALTH_RETRIES=${HEALTH_RETRIES:-12}         # extra curl tries (2s apart) while the JVMs finish starting
SERVICES="user-service restaurant-service order-service notification-service gateway-service"

info() { echo -e "${YELLOW}>>> $*${NC}"; }

# fail MESSAGE [CONTAINER...]: red error, last 30 log lines of each container, tear the stack down, exit 1
fail() {
  local msg=$1; shift
  local containers=("$@")
  [ $# -eq 0 ] && containers=(quickbite-gateway quickbite-user)
  echo -e "${RED}[LỖI] ${msg}${NC}"
  for name in "${containers[@]}"; do
    echo -e "${RED}----- 30 dòng log cuối của ${name} -----"
    docker logs --tail 30 "$name" 2>&1
    echo -ne "${NC}"
  done
  echo -e "${RED}----- Dọn dẹp: docker compose down -----${NC}"
  docker compose down
  exit 1
}

run() {
  [ -f .env ] || { echo -e "${RED}[LỖI] Thiếu file .env (cp .env.example .env)${NC}"; exit 1; }

  info "Build jar: ./gradlew bootJar"
  for s in $SERVICES; do
    (cd "$s" && ./gradlew -q bootJar) || fail "Build $s thất bại"
  done

  info "docker compose up -d --build"
  docker compose up -d --build --quiet-build || fail "docker compose up thất bại"

  info "Kiểm tra PostgreSQL ($DB_CONTAINER) bằng pg_isready mỗi 2s, tối đa $PG_TRIES lần"
  local i
  for ((i = 1; i <= PG_TRIES; i++)); do
    if docker exec "$DB_CONTAINER" pg_isready -h 127.0.0.1 -U postgres; then break; fi
    [ "$i" -eq "$PG_TRIES" ] && fail "PostgreSQL không sẵn sàng sau $((PG_TRIES * 2)) giây" "$DB_CONTAINER"
    sleep 2
  done

  info "Chờ 5 giây để Spring Boot khởi động"
  sleep 5

  info "GET $HEALTH_URL"
  # Retry while the JVMs start: docker-proxy resets the connection until the gateway listens, then 5xx until backends are up
  local code
  code=$(curl -s -o /tmp/quickbite-health.json -w '%{http_code}' \
    --retry "$HEALTH_RETRIES" --retry-delay 2 --retry-all-errors "$HEALTH_URL")
  echo "HTTP $code $(cat /tmp/quickbite-health.json 2>/dev/null | cut -c1-120)"

  if [ "$code" = "200" ]; then
    echo -e "${GREEN}CỔNG GATEWAY HOẠT ĐỘNG ỔN ĐỊNH. HỆ THỐNG LIÊN THÔNG THÀNH CÔNG!${NC}"
    exit 0
  fi
  fail "Gateway trả về HTTP $code (mong đợi 200)"
}

case "${1:-}" in
  run)   run ;;
  clean) docker compose down ;;
  *) echo "Usage: $0 [run|clean]" >&2; exit 2 ;;
esac
