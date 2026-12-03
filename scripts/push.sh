#!/usr/bin/env bash
set -euo pipefail

case "$(uname -s)" in
  MINGW*|MSYS*)
    export MSYS_NO_PATHCONV=1
    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -W)"
    ;;
  *)
    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    ;;
esac
AWS_REGION="${AWS_REGION:-ap-south-1}"
ACCOUNT_ID="${ACCOUNT_ID:-$(aws sts get-caller-identity --query Account --output text)}"
REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
TAG="${TAG:-$(git -C "$ROOT_DIR" rev-parse HEAD)}"

echo "Logging in to ECR: $REGISTRY ($AWS_REGION)"
aws ecr get-login-password --region "$AWS_REGION" | \
  docker login --username AWS --password-stdin "$REGISTRY"

for svc in proxy frontend catalog inventory orders; do
  case "$svc" in
    proxy) dir="proxy" ;;
    frontend) dir="frontend" ;;
    catalog) dir="catalog-service" ;;
    inventory) dir="inventory-service" ;;
    orders) dir="order-service" ;;
  esac
  image="${REGISTRY}/shoplite/${svc}:${TAG}"
  echo "Building and pushing $image from $dir..."
  docker build --platform linux/amd64 -t "$image" "$ROOT_DIR/$dir"
  docker push "$image"
done

echo "All images pushed with tag: $TAG"
