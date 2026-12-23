#!/usr/bin/env bash
# Create Cloud-Sentry secrets (env vars only — never commit values).
set -Eeuo pipefail

NAMESPACE="${NAMESPACE:-spendsmart}"
POSTGRES_RELEASE="${POSTGRES_RELEASE:-spendsmart-postgres}"
UNITECONPRO_INTERNAL_URL="${UNITECONPRO_INTERNAL_URL:-http://spendsmart-backend.${NAMESPACE}.svc.cluster.local:80}"

: "${GEMINI_API_KEY:?Set GEMINI_API_KEY}"
: "${AWS_ACCESS_KEY_ID:?Set AWS_ACCESS_KEY_ID}"
: "${AWS_SECRET_ACCESS_KEY:?Set AWS_SECRET_ACCESS_KEY}"
AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
UNITECONPRO_API_KEY="${UNITECONPRO_API_KEY:-}"

kubectl -n "${NAMESPACE}" create secret generic gemini-key \
  --from-literal=GEMINI_API_KEY="${GEMINI_API_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n "${NAMESPACE}" create secret generic aws-access \
  --from-literal=AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID}" \
  --from-literal=AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY}" \
  --from-literal=AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n "${NAMESPACE}" create secret generic base-url \
  --from-literal=UNITECONPRO_API_BASE_URL="${UNITECONPRO_INTERNAL_URL}" \
  --from-literal=UNITECONPRO_API_KEY="${UNITECONPRO_API_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n "${NAMESPACE}" get secret postgres-config >/dev/null 2>&1; then
  echo "postgres-config missing — run scripts/deploy-databases.sh first." >&2
  exit 1
fi

kubectl -n "${NAMESPACE}" get secret gemini-key aws-access base-url postgres-config