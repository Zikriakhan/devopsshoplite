#!/usr/bin/env bash
set -euo pipefail

TAG="${TAG:-1.0.0}"
case "$(uname -s)" in
  MINGW*|MSYS*)
    export MSYS_NO_PATHCONV=1
    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -W)"
    ;;
  *)
    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    ;;
esac
ENV_FILE="${ENV_FILE:-$ROOT_DIR/.env}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: $ENV_FILE not found. Copy .env.example to .env first." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

ensure_network() {
  local name="$1"
  shift
  if ! docker network inspect "$name" >/dev/null 2>&1; then
    docker network create "$@" "$name" >/dev/null
    echo "Created network: $name"
  fi
}

ensure_volume() {
  local name="$1"
  if ! docker volume inspect "$name" >/dev/null 2>&1; then
    docker volume create "$name" >/dev/null
    echo "Created volume: $name"
  fi
}

wait_healthy() {
  local name="$1"
  local deadline=$((SECONDS + 60))
  local status=""

  while (( SECONDS < deadline )); do
    status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$name" 2>/dev/null || echo "missing")"
    if [[ "$status" == "healthy" ]]; then
      echo "$name is healthy"
      return 0
    fi
    if [[ "$status" == "unhealthy" ]]; then
      echo "ERROR: $name became unhealthy. Last 20 log lines:" >&2
      docker logs --tail 20 "$name" >&2 || true
      return 1
    fi
    sleep 2
  done

  echo "ERROR: $name did not become healthy within 60s (status: $status). Last 20 log lines:" >&2
  docker logs --tail 20 "$name" >&2 || true
  return 1
}

ensure_network edge-net
ensure_network frontend-net
ensure_network backend-net --internal
ensure_volume pgdata

echo "Starting postgres..."
docker rm -f postgres >/dev/null 2>&1 || true
docker run -d \
  --name postgres \
  --restart unless-stopped \
  --network backend-net \
  --env-file "$ENV_FILE" \
  -v pgdata:/var/lib/postgresql/data \
  -v "$ROOT_DIR/db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro" \
  --health-cmd "pg_isready -U ${POSTGRES_USER:-shoplite} -d ${POSTGRES_DB:-shopdb}" \
  --health-interval 5s \
  --health-timeout 3s \
  --health-retries 10 \
  postgres:17-alpine >/dev/null

wait_healthy postgres

echo "Starting backend services (tag: $TAG)..."
for svc in catalog inventory orders; do
  docker rm -f "$svc" >/dev/null 2>&1 || true
  docker run -d \
    --name "$svc" \
    --restart unless-stopped \
    --network backend-net \
    --env-file "$ENV_FILE" \
    "shop-${svc}:${TAG}" >/dev/null
  docker network connect frontend-net "$svc"
done

wait_healthy catalog
wait_healthy inventory
wait_healthy orders

echo "Starting frontend (tag: $TAG)..."
docker rm -f frontend >/dev/null 2>&1 || true
docker run -d \
  --name frontend \
  --restart unless-stopped \
  --network frontend-net \
  "shop-frontend:${TAG}" >/dev/null
docker network connect edge-net frontend

wait_healthy frontend

echo "Starting proxy (tag: $TAG)..."
docker rm -f proxy >/dev/null 2>&1 || true
docker run -d \
  --name proxy \
  --restart unless-stopped \
  --network edge-net \
  -p 80:80 \
  --env-file "$ENV_FILE" \
  "shop-proxy:${TAG}" >/dev/null

wait_healthy proxy

echo "ShopLite is up at http://${SERVER_NAME:-shoplite.test}"
