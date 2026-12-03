#!/usr/bin/env bash
set -euo pipefail

PURGE=false
for arg in "$@"; do
  case "$arg" in
    --purge)
      PURGE=true
      ;;
    *)
      echo "Usage: $0 [--purge]" >&2
      exit 1
      ;;
  esac
done

echo "Stopping and removing containers..."
for name in proxy frontend orders inventory catalog postgres; do
  docker rm -f "$name" >/dev/null 2>&1 || true
done

echo "Removing networks..."
for net in edge-net frontend-net backend-net; do
  docker network rm "$net" >/dev/null 2>&1 || true
done

if [[ "$PURGE" == "true" ]]; then
  echo "Removing volume pgdata..."
  docker volume rm pgdata >/dev/null 2>&1 || true
else
  echo "Keeping volume pgdata (pass --purge to delete data)."
fi
