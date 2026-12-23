#!/usr/bin/env bash
# Push local (or pre-pulled) images to ECR so EKS nodes can pull without harbor.ldc.opstree.dev.
set -Eeuo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
ECR_PREFIX="${ECR_PREFIX:-spendsmart}"
PULL_MISSING="${PULL_MISSING:-true}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

declare -A LOCAL_TAGS=(
  ["uniteconpro-backend"]="${BACKEND_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/uniteconpro-backend-prod:latest}"
  ["uniteconpro-frontend"]="${FRONTEND_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/uniteconpro-frontend-prod:latest}"
  ["uniteconpro-engine"]="${ENGINE_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/uniteconpro-engine-dev:latest}"
  ["cloud-sentry"]="${CLOUDSENTRY_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/cloud-sentry-dev:latest}"
)

aws ecr get-login-password --region "${AWS_REGION}" | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

ensure_local_image() {
  local ref="$1"
  if docker image inspect "${ref}" >/dev/null 2>&1; then
    return 0
  fi
  if [[ "${PULL_MISSING}" == "true" ]]; then
    echo "Pulling ${ref} ..."
    if docker pull "${ref}"; then
      return 0
    fi
  fi
  return 1
}

FAILED=()
for name in "${!LOCAL_TAGS[@]}"; do
  repo="${ECR_PREFIX}/${name}"
  aws ecr describe-repositories --repository-names "${repo}" --region "${AWS_REGION}" >/dev/null 2>&1 || \
    aws ecr create-repository --repository-name "${repo}" --region "${AWS_REGION}" \
      --image-scanning-configuration scanOnPush=false >/dev/null
  local_image="${LOCAL_TAGS[$name]}"
  target="${ECR_REGISTRY}/${repo}:latest"
  if ! ensure_local_image "${local_image}"; then
    echo "SKIP: no local image for ${name} (${local_image})." >&2
    echo "      Set ENGINE_LOCAL_IMAGE=... or pull from Harbor, or push engine later." >&2
    FAILED+=("${name}")
    continue
  fi
  echo "==> ${local_image} -> ${target}"
  docker tag "${local_image}" "${target}"
  docker push "${target}"
done

echo "Images pushed under ${ECR_REGISTRY}/${ECR_PREFIX}/ (use_ecr_images=true in terraform.tfvars)."
if ((${#FAILED[@]} > 0)); then
  echo "Skipped (not on this machine): ${FAILED[*]}" >&2
  exit 0
fi