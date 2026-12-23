#!/usr/bin/env bash
# EKS: push laptop images to ECR, then helm install (no Harbor).
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export AWS_REGION="${AWS_REGION:-us-east-1}"
export USE_ECR_IMAGES=true
export SKIP_HARBOR=true

"${ROOT}/scripts/push-images-ecr.sh" | tee /tmp/spendsmart-ecr-export.txt
eval "$(grep '^export ' /tmp/spendsmart-ecr-export.txt)"

export DEPLOY_CLOUDSENTRY="${DEPLOY_CLOUDSENTRY:-false}"
"${ROOT}/scripts/deploy-app.sh"