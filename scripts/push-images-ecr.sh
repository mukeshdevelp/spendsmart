#!/usr/bin/env bash
# Push local Harbor-tagged images to ECR so EKS nodes can pull without harbor.ldc.opstree.dev.
set -Eeuo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
ECR_PREFIX="${ECR_PREFIX:-spendsmart}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

declare -A LOCAL_TAGS=(
  ["uniteconpro-backend"]="${BACKEND_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/uniteconpro-backend-prod:latest}"
  ["uniteconpro-frontend"]="${FRONTEND_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/uniteconpro-frontend-prod:latest}"
  ["cloud-sentry"]="${CLOUDSENTRY_LOCAL_IMAGE:-harbor.ldc.opstree.dev/coe/cloud-sentry-dev:latest}"
)

aws ecr get-login-password --region "${AWS_REGION}" | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

for name in "${!LOCAL_TAGS[@]}"; do
  repo="${ECR_PREFIX}/${name}"
  aws ecr describe-repositories --repository-names "${repo}" --region "${AWS_REGION}" >/dev/null 2>&1 || \
    aws ecr create-repository --repository-name "${repo}" --region "${AWS_REGION}" \
      --image-scanning-configuration scanOnPush=false >/dev/null
  local_image="${LOCAL_TAGS[$name]}"
  target="${ECR_REGISTRY}/${repo}:latest"
  echo "==> ${local_image} -> ${target}"
  docker tag "${local_image}" "${target}"
  docker push "${target}"
done

cat <<EOF
Export for deploy-app.sh:
export USE_ECR_IMAGES=true
export ECR_REGISTRY=${ECR_REGISTRY}
export ECR_PREFIX=${ECR_PREFIX}
EOF