#!/usr/bin/env bash
# Deploy PostgreSQL, ClickHouse, and Keycloak as Helm releases on EKS.
set -Eeuo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-spendsmart}"
NAMESPACE="${NAMESPACE:-spendsmart}"
POSTGRES_RELEASE="${POSTGRES_RELEASE:-spendsmart-postgres}"
CLICKHOUSE_RELEASE="${CLICKHOUSE_RELEASE:-spendsmart-clickhouse}"
KEYCLOAK_RELEASE="${KEYCLOAK_RELEASE:-spendsmart-keycloak}"
POSTGRES_DATABASE="${POSTGRES_DATABASE:-cloudsentry}"
POSTGRES_USERNAME="${POSTGRES_USERNAME:-spendsmart}"
KEYCLOAK_DATABASE="${KEYCLOAK_DATABASE:-keycloak}"
CLICKHOUSE_DATABASE="${CLICKHOUSE_DATABASE:-spendsmart}"
CLICKHOUSE_USERNAME="${CLICKHOUSE_USERNAME:-spendsmart}"
DEPLOY_POSTGRES="${DEPLOY_POSTGRES:-true}"
DEPLOY_CLICKHOUSE="${DEPLOY_CLICKHOUSE:-true}"
DEPLOY_KEYCLOAK="${DEPLOY_KEYCLOAK:-true}"

if [[ -z "${POSTGRES_PASSWORD:-}" ]]; then
  POSTGRES_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
fi
if [[ -z "${CLICKHOUSE_PASSWORD:-}" ]]; then
  CLICKHOUSE_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
fi
if [[ -z "${KEYCLOAK_ADMIN_PASSWORD:-}" ]]; then
  KEYCLOAK_ADMIN_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
fi

if [[ "${LOCAL_KUBERNETES:-false}" != "true" ]]; then
  aws eks update-kubeconfig --region "${AWS_REGION}" --name "${EKS_CLUSTER_NAME}"
fi
kubectl get ns "${NAMESPACE}" >/dev/null 2>&1 || kubectl create namespace "${NAMESPACE}"

STORAGE_CLASS="${STORAGE_CLASS:-gp2}"
if [[ "${LOCAL_KUBERNETES:-false}" == "true" ]]; then
  STORAGE_CLASS="${STORAGE_CLASS:-standard}"
fi
# EKS ships gp2 but not as default; Bitnami PVCs stay Pending without a class.
kubectl annotate storageclass "${STORAGE_CLASS}" storageclass.kubernetes.io/is-default-class=true --overwrite 2>/dev/null || true

helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

helm_with_retry() {
  local attempt max=5 wait=15
  for ((attempt = 1; attempt <= max; attempt++)); do
    if helm "$@"; then
      return 0
    fi
    echo "Helm failed (attempt ${attempt}/${max}); often Docker Hub/auth.docker.io timeout. Retrying in ${wait}s..." >&2
    sleep "${wait}"
    wait=$((wait * 2))
    helm repo update bitnami 2>/dev/null || true
  done
  return 1
}

wait_for_pod() {
  local selector="$1"
  local timeout="${2:-600}"
  echo "Waiting for pod (${selector}) up to ${timeout}s..."
  kubectl -n "${NAMESPACE}" wait --for=condition=Ready pod -l "${selector}" --timeout="${timeout}s"
}

cleanup_legacy_postgres() {
  kubectl -n "${NAMESPACE}" delete deploy spendsmart-postgres --ignore-not-found
  kubectl -n "${NAMESPACE}" delete pvc spendsmart-postgres-data --ignore-not-found
}

if [[ "${DEPLOY_POSTGRES}" == "true" ]]; then
  cleanup_legacy_postgres
  helm uninstall "${POSTGRES_RELEASE}" -n "${NAMESPACE}" 2>/dev/null || true

  PG_VALUES="$(mktemp)"
  trap 'rm -f "${PG_VALUES}"' EXIT
  cat >"${PG_VALUES}" <<EOF
auth:
  username: ${POSTGRES_USERNAME}
  password: ${POSTGRES_PASSWORD}
  database: ${POSTGRES_DATABASE}
image:
  repository: bitnamilegacy/postgresql
primary:
  persistence:
    storageClass: ${STORAGE_CLASS}
  initdb:
    scripts:
      10-keycloak.sql: |
        CREATE DATABASE ${KEYCLOAK_DATABASE};
EOF

  # Bitnami initdb scripts must be plain strings in a values file; --set builds invalid ConfigMap data.
  helm_with_retry upgrade --install "${POSTGRES_RELEASE}" bitnami/postgresql \
    --namespace "${NAMESPACE}" \
    --values "${PG_VALUES}" \
    --timeout 10m
  wait_for_pod "app.kubernetes.io/instance=${POSTGRES_RELEASE},app.kubernetes.io/name=postgresql" 600

  rm -f "${PG_VALUES}"
  trap - EXIT

  # If Postgres was already initialized without the keycloak DB, create it now.
  PG_POD=$(
    kubectl -n "${NAMESPACE}" get pods -l "app.kubernetes.io/instance=${POSTGRES_RELEASE},app.kubernetes.io/name=postgresql" \
      -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true
  )
  if [[ -n "${PG_POD}" ]]; then
    kubectl -n "${NAMESPACE}" exec "${PG_POD}" -- bash -c \
      "PGPASSWORD='${POSTGRES_PASSWORD}' psql -U '${POSTGRES_USERNAME}' -d postgres -tc \"SELECT 1 FROM pg_database WHERE datname='${KEYCLOAK_DATABASE}'\" | grep -q 1 || PGPASSWORD='${POSTGRES_PASSWORD}' psql -U '${POSTGRES_USERNAME}' -d postgres -c 'CREATE DATABASE ${KEYCLOAK_DATABASE};'" \
      2>/dev/null || true
  fi

  # Same keys as CFT/modules/spendsmart/template.yaml (for Cloud-Sentry / postgres-config)
  kubectl -n "${NAMESPACE}" create secret generic postgres-config \
    --from-literal=POSTGRES_HOST="${POSTGRES_RELEASE}-postgresql" \
    --from-literal=POSTGRES_PORT=5432 \
    --from-literal=POSTGRES_DB="${POSTGRES_DATABASE}" \
    --from-literal=POSTGRES_USER="${POSTGRES_USERNAME}" \
    --from-literal=POSTGRES_PASSWORD="${POSTGRES_PASSWORD}" \
    --dry-run=client -o yaml | kubectl apply -f -
fi

if [[ "${DEPLOY_CLICKHOUSE}" == "true" ]]; then
  # Bitnami removed many images from docker.io/bitnami; legacy repo + single shard avoids keeper pulls.
  CH_VALUES="$(mktemp)"
  trap 'rm -f "${CH_VALUES}"' EXIT
  cat >"${CH_VALUES}" <<EOF
auth:
  username: ${CLICKHOUSE_USERNAME}
  password: ${CLICKHOUSE_PASSWORD}
shards: 1
replicaCount: 1
keeper:
  enabled: false
persistence:
  storageClass: ${STORAGE_CLASS}
image:
  repository: bitnamilegacy/clickhouse
EOF

  helm uninstall "${CLICKHOUSE_RELEASE}" -n "${NAMESPACE}" 2>/dev/null || true
  kubectl -n "${NAMESPACE}" delete pvc -l "app.kubernetes.io/instance=${CLICKHOUSE_RELEASE}" --ignore-not-found 2>/dev/null || true

  helm_with_retry upgrade --install "${CLICKHOUSE_RELEASE}" bitnami/clickhouse \
    --namespace "${NAMESPACE}" \
    --values "${CH_VALUES}" \
    --timeout 15m
  rm -f "${CH_VALUES}"
  trap - EXIT

  wait_for_pod "app.kubernetes.io/instance=${CLICKHOUSE_RELEASE},app.kubernetes.io/component=clickhouse" 900

  # Same keys as CFT/modules/spendsmart/template.yaml (backend: clickhouse, engine: clickhouse-db)
  kubectl -n "${NAMESPACE}" create secret generic clickhouse \
    --from-literal=CLICKHOUSE_HOST="${CLICKHOUSE_RELEASE}" \
    --from-literal=CLICKHOUSE_PORT=8123 \
    --from-literal=CLICKHOUSE_DB="${CLICKHOUSE_DATABASE}" \
    --from-literal=CLICKHOUSE_USER="${CLICKHOUSE_USERNAME}" \
    --from-literal=CLICKHOUSE_PASSWORD="${CLICKHOUSE_PASSWORD}" \
    --dry-run=client -o yaml | kubectl apply -f -

  kubectl -n "${NAMESPACE}" create secret generic clickhouse-db \
    --from-literal=CLICKHOUSE_HOST="${CLICKHOUSE_RELEASE}" \
    --from-literal=CLICKHOUSE_PORT=8123 \
    --from-literal=CLICKHOUSE_DB="${CLICKHOUSE_DATABASE}" \
    --from-literal=CLICKHOUSE_USER="${CLICKHOUSE_USERNAME}" \
    --from-literal=CLICKHOUSE_PASSWORD="${CLICKHOUSE_PASSWORD}" \
    --dry-run=client -o yaml | kubectl apply -f -
fi

if [[ "${DEPLOY_KEYCLOAK}" == "true" ]]; then
  KC_VALUES="$(mktemp)"
  trap 'rm -f "${KC_VALUES}"' EXIT
  cat >"${KC_VALUES}" <<EOF
auth:
  adminUser: admin
  adminPassword: ${KEYCLOAK_ADMIN_PASSWORD}
postgresql:
  enabled: false
externalDatabase:
  host: ${POSTGRES_RELEASE}-postgresql
  port: 5432
  user: ${POSTGRES_USERNAME}
  password: ${POSTGRES_PASSWORD}
  database: ${KEYCLOAK_DATABASE}
service:
  type: ClusterIP
image:
  repository: bitnamilegacy/keycloak
EOF

  helm_with_retry upgrade --install "${KEYCLOAK_RELEASE}" bitnami/keycloak \
    --namespace "${NAMESPACE}" \
    --values "${KC_VALUES}" \
    --timeout 15m
  rm -f "${KC_VALUES}"
  trap - EXIT

  wait_for_pod "app.kubernetes.io/instance=${KEYCLOAK_RELEASE}" 900
fi

kubectl get pods,svc,secret -n "${NAMESPACE}"
echo "Database stack deployed in namespace ${NAMESPACE}"