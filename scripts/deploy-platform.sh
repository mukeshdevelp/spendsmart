#!/usr/bin/env bash
# One command: AWS infrastructure (Terraform) + in-cluster PostgreSQL, ClickHouse, Keycloak.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

AWS_REGION="${AWS_REGION:-us-east-1}"
EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-spendsmart}"

echo "==> Terraform init"
terraform init -input=false

echo "==> Terraform apply (AWS infrastructure)"
terraform apply -input=false -auto-approve

echo "==> Waiting for EKS node group"
aws eks wait nodegroup-active \
  --cluster-name "${EKS_CLUSTER_NAME}" \
  --nodegroup-name node-group-1 \
  --region "${AWS_REGION}" 2>/dev/null || true
aws eks wait nodegroup-active \
  --cluster-name "${EKS_CLUSTER_NAME}" \
  --nodegroup-name node-group-2 \
  --region "${AWS_REGION}" 2>/dev/null || true

echo "==> Deploy databases, Keycloak, and SpendSmart app on EKS (same as Terraform module platform-kubernetes)"
export AWS_REGION EKS_CLUSTER_NAME
export NAMESPACE="${NAMESPACE:-spendsmart}"
if [[ -z "${POSTGRES_PASSWORD:-}" || -z "${CLICKHOUSE_PASSWORD:-}" || -z "${KEYCLOAK_ADMIN_PASSWORD:-}" ]]; then
  echo "Set POSTGRES_PASSWORD, CLICKHOUSE_PASSWORD, KEYCLOAK_ADMIN_PASSWORD (and HARBOR_DOCKERCONFIG_PATH for app images)." >&2
  exit 1
fi
"${ROOT}/scripts/deploy-databases.sh"
"${ROOT}/scripts/deploy-app.sh"

echo "==> Platform deploy complete"
terraform output -json eks_configure_kubectl 2>/dev/null || true