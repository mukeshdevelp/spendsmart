#!/usr/bin/env bash
# Full stack on Minikube: DBs + Keycloak + SpendSmart Helm chart (local test before AWS).
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

NAMESPACE="${NAMESPACE:-spendsmart}"
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-spendsmart}"
SECRETS_FILE="${SECRETS_FILE:-${ROOT}/.local-secrets.env}"

if ! minikube status -p "${MINIKUBE_PROFILE}" >/dev/null 2>&1; then
  echo "==> Starting Minikube profile ${MINIKUBE_PROFILE}"
  minikube start -p "${MINIKUBE_PROFILE}" --cpus=4 --memory=8192 --driver=docker
fi

eval "$(minikube -p "${MINIKUBE_PROFILE}" docker-env 2>/dev/null || true)"
kubectl config use-context "${MINIKUBE_PROFILE}"

if [[ ! -f "${SECRETS_FILE}" ]]; then
  POSTGRES_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
  CLICKHOUSE_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
  KEYCLOAK_ADMIN_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
  ENCRYPTION_KEY="$(openssl rand -base64 32)"
  cat >"${SECRETS_FILE}" <<EOF
POSTGRES_PASSWORD=${POSTGRES_PASSWORD}
CLICKHOUSE_PASSWORD=${CLICKHOUSE_PASSWORD}
KEYCLOAK_ADMIN_PASSWORD=${KEYCLOAK_ADMIN_PASSWORD}
ENCRYPTION_KEY=${ENCRYPTION_KEY}
EOF
  chmod 600 "${SECRETS_FILE}"
  echo "Wrote ${SECRETS_FILE} (reuse on next runs)."
fi
# shellcheck source=/dev/null
source "${SECRETS_FILE}"

export LOCAL_KUBERNETES=true
export NAMESPACE STORAGE_CLASS=standard
export POSTGRES_PASSWORD CLICKHOUSE_PASSWORD KEYCLOAK_ADMIN_PASSWORD
export DEPLOY_POSTGRES=true DEPLOY_CLICKHOUSE=true DEPLOY_KEYCLOAK=true

if [[ -f "${ROOT}/../CFT/deploy/harbor.env" ]]; then
  # shellcheck source=/dev/null
  set -a && source "${ROOT}/../CFT/deploy/harbor.env" && set +a
elif [[ -f "${HARBOR_ENV_FILE:-}" ]]; then
  set -a && source "${HARBOR_ENV_FILE}" && set +a
fi

kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

"${ROOT}/scripts/deploy-databases.sh"

kubectl -n "${NAMESPACE}" create secret generic encryption-key \
  --from-literal=ENCRYPTION_KEY="${ENCRYPTION_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

export CHART_PATH="${ROOT}/charts/spendsmart"
export HELM_RELEASE=spendsmart
"${ROOT}/scripts/deploy-app.sh"

echo ""
echo "==> Local URLs (after pods are Ready):"
minikube service spendsmart-frontend -n "${NAMESPACE}" -p "${MINIKUBE_PROFILE}" --url 2>/dev/null || true
echo "Keycloak admin: kubectl get secret -n ${NAMESPACE} spendsmart-keycloak-auth -o jsonpath='{.data.admin-password}' | base64 -d; echo"
kubectl get pods,svc -n "${NAMESPACE}"