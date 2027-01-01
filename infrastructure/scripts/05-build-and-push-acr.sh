#!/usr/bin/env bash
set -Eeuo pipefail

: "${ACR_NAME:?Set ACR_NAME to your Azure Container Registry name}"
IMAGE_TAG="${IMAGE_TAG:-latest}"
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"

az account show >/dev/null 2>&1 || { echo "Run az login first." >&2; exit 1; }
az acr login --name "$ACR_NAME"
REGISTRY="${ACR_NAME}.azurecr.io"

docker build -t "${REGISTRY}/person-web:${IMAGE_TAG}" "$ROOT_DIR/application/web"
docker build -t "${REGISTRY}/person-api:${IMAGE_TAG}" "$ROOT_DIR/application/app"

docker push "${REGISTRY}/person-web:${IMAGE_TAG}"
docker push "${REGISTRY}/person-api:${IMAGE_TAG}"

echo "Pushed ${REGISTRY}/person-web:${IMAGE_TAG}"
echo "Pushed ${REGISTRY}/person-api:${IMAGE_TAG}"
