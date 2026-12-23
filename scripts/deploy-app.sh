#!/usr/bin/env bash
# Deploy SpendSmart chart from charts/spendsmart/values.yaml (single values file).
set -Eeuo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-spendsmart}"
NAMESPACE="${NAMESPACE:-spendsmart}"
HELM_RELEASE="${HELM_RELEASE:-spendsmart}"
SCRIPT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHART_PATH="${CHART_PATH:-${SCRIPT_ROOT}/charts/spendsmart}"

PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-}"
if [[ -z "${PUBLIC_BASE_URL}" ]]; then
  PUBLIC_BASE_URL="$(cd "${SCRIPT_ROOT}" && terraform output -raw alb_dns_name 2>/dev/null | xargs -I{} echo http://{} || true)"
fi

if [[ "${LOCAL_KUBERNETES:-false}" != "true" ]]; then
  aws eks update-kubeconfig --region "${AWS_REGION}" --name "${EKS_CLUSTER_NAME}"
fi
kubectl get ns "${NAMESPACE}" >/dev/null 2>&1 || kubectl create namespace "${NAMESPACE}"

ensure_harbor_pull_secret() {
  if [[ "${USE_ECR_IMAGES:-true}" == "true" || "${SKIP_HARBOR:-false}" == "true" ]]; then
    return 0
  fi
  if kubectl -n "${NAMESPACE}" get secret harbor-ldc-coe-regcred >/dev/null 2>&1; then
    return 0
  fi
  if [[ -n "${HARBOR_USERNAME:-}" && -n "${HARBOR_PASSWORD:-}" ]]; then
    kubectl -n "${NAMESPACE}" create secret docker-registry harbor-ldc-coe-regcred \
      --docker-server="${HARBOR_REGISTRY:-harbor.ldc.opstree.dev}" \
      --docker-username="${HARBOR_USERNAME}" \
      --docker-password="${HARBOR_PASSWORD}" \
      --dry-run=client -o yaml | kubectl apply -f -
    return 0
  fi
  echo "ERROR: imagePullSecret harbor-ldc-coe-regcred missing (Harbor) or set USE_ECR_IMAGES=true." >&2
  exit 1
}

ensure_harbor_pull_secret

if [[ "${USE_ECR_IMAGES:-true}" == "true" ]]; then
  kubectl -n "${NAMESPACE}" patch serviceaccount default -p '{"imagePullSecrets":[{"name":null}]}' 2>/dev/null || true
fi

ensure_encryption_key_secret() {
  if kubectl -n "${NAMESPACE}" get secret encryption-key >/dev/null 2>&1; then
    return 0
  fi
  ENCRYPTION_KEY="${ENCRYPTION_KEY:-$(openssl rand -base64 32)}"
  kubectl -n "${NAMESPACE}" create secret generic encryption-key \
    --from-literal=ENCRYPTION_KEY="${ENCRYPTION_KEY}" \
    --dry-run=client -o yaml | kubectl apply -f -
}

ensure_encryption_key_secret

HELM_SET=()
if [[ -n "${PUBLIC_BASE_URL}" ]]; then
  HELM_SET+=(--set-string "publicBaseUrl=${PUBLIC_BASE_URL}")
  HELM_SET+=(--set-string "frontend.configMap.data.VITE_KEYCLOAK_URL=${PUBLIC_BASE_URL}")
  HELM_SET+=(--set-string "frontend.configMap.data.VITE_CLOUD_SENTRY_API_BASE_URL=${PUBLIC_BASE_URL}/cloud-sentry")
fi
if [[ "${USE_ECR_IMAGES:-true}" == "true" ]]; then
  HELM_SET+=(--set-json "imagePullSecrets=[]")
fi

helm upgrade --install "${HELM_RELEASE}" "${CHART_PATH}" \
  --namespace "${NAMESPACE}" \
  "${HELM_SET[@]}" \
  --timeout 15m

if [[ "${LOCAL_KUBERNETES:-false}" != "true" && "${REGISTER_ALB_TARGETS:-true}" == "true" ]]; then
  "${SCRIPT_ROOT}/scripts/register-alb-targets.sh" || true
fi

kubectl -n "${NAMESPACE}" rollout status deploy/"${HELM_RELEASE}"-frontend --timeout=300s 2>/dev/null || true
kubectl get pods,svc -n "${NAMESPACE}" -l "app.kubernetes.io/instance=${HELM_RELEASE}"
echo "UI: ${PUBLIC_BASE_URL:-see values.yaml publicBaseUrl}"