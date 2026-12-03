#!/usr/bin/env bash
set -euo pipefail

: "${IMAGE_TAG:?IMAGE_TAG must be set (e.g. IMAGE_TAG=<commit-sha> /opt/shoplite/deploy.sh)}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/db/init.sql" ]]; then
  APP_DIR="$SCRIPT_DIR"
else
  APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi

ENV_FILE="${ENV_FILE:-$APP_DIR/.env}"
if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: $ENV_FILE not found." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

AWS_REGION="${AWS_REGION:-ap-south-1}"
ACCOUNT_ID="${ACCOUNT_ID:-$(aws sts get-caller-identity --query Account --output text)}"
REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

echo "Logging in to ECR: $REGISTRY ($AWS_REGION)"
aws ecr get-login-password --region "$AWS_REGION" | \
  docker login --username AWS --password-stdin "$REGISTRY"

SERVICES=(proxy frontend catalog inventory orders)

echo "Pulling images for tag: $IMAGE_TAG"
for svc in "${SERVICES[@]}"; do
  docker pull "${REGISTRY}/shoplite/${svc}:${IMAGE_TAG}"
done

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

if [[ "$(docker inspect -f '{{.State.Running}}' postgres 2>/dev/null || echo false)" == "true" ]]; then
  echo "postgres is already running; leaving it untouched."
else
  echo "Starting postgres..."
  docker rm -f postgres >/dev/null 2>&1 || true
  docker run -d \
    --name postgres \
    --restart unless-stopped \
    --network backend-net \
    --env-file "$ENV_FILE" \
    -v pgdata:/var/lib/postgresql/data \
    -v "$APP_DIR/db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro" \
    --health-cmd "pg_isready -U ${POSTGRES_USER:-shoplite} -d ${POSTGRES_DB:-shopdb}" \
    --health-interval 5s \
    --health-timeout 3s \
    --health-retries 10 \
    postgres:17-alpine >/dev/null
fi

wait_healthy postgres

echo "Deploying backend services..."
for svc in catalog inventory orders; do
  docker rm -f "$svc" >/dev/null 2>&1 || true
  docker run -d \
    --name "$svc" \
    --restart unless-stopped \
    --network backend-net \
    --env-file "$ENV_FILE" \
    "${REGISTRY}/shoplite/${svc}:${IMAGE_TAG}" >/dev/null
  docker network connect frontend-net "$svc"
done

wait_healthy catalog
wait_healthy inventory
wait_healthy orders

echo "Deploying frontend..."
docker rm -f frontend >/dev/null 2>&1 || true
docker run -d \
  --name frontend \
  --restart unless-stopped \
  --network frontend-net \
  "${REGISTRY}/shoplite/frontend:${IMAGE_TAG}" >/dev/null
docker network connect edge-net frontend

wait_healthy frontend

echo "Deploying proxy..."
docker rm -f proxy >/dev/null 2>&1 || true
docker run -d \
  --name proxy \
  --restart unless-stopped \
  --network edge-net \
  -p 80:80 \
  --env-file "$ENV_FILE" \
  "${REGISTRY}/shoplite/proxy:${IMAGE_TAG}" >/dev/null

wait_healthy proxy

echo "Verifying /api/catalog/health through frontend..."
health_ok=false
deadline=$((SECONDS + 60))
while (( SECONDS < deadline )); do
  if curl -fsS -H "Host: ${SERVER_NAME}" "http://127.0.0.1/api/catalog/health" >/dev/null 2>&1; then
    echo "Frontend /api/catalog/health check passed."
    health_ok=true
    break
  fi
  sleep 2
done

if [[ "$health_ok" != "true" ]]; then
  echo "ERROR: Frontend did not answer /api/catalog/health within 60s." >&2
  docker logs --tail 20 frontend >&2 || true
  docker logs --tail 20 proxy >&2 || true
  exit 1
fi

echo "Pruning unused images older than 7 days..."
docker image prune -af --filter "until=168h"

echo "Deploy complete: $IMAGE_TAG"
