#!/usr/bin/env bash
# Full platform: AWS (Terraform) + umbrella Helm chart on EKS. No separate database/app scripts.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

terraform init -input=false
terraform apply -input=false "$@"

echo "UI: $(terraform output -raw public_base_url 2>/dev/null || terraform output -raw alb_dns_name | xargs -I{} echo http://{})/"