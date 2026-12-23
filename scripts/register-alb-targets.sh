#!/usr/bin/env bash
# Register EKS worker EC2 instances on the Terraform ALB target group (instance:NodePort).
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AWS_REGION="${AWS_REGION:-us-east-1}"
EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-spendsmart}"
NODE_PORT="${ALB_TARGET_PORT:-30080}"

cd "${ROOT}"
TG_ARN="${TG_ARN:-$(terraform output -raw alb_target_group_arn 2>/dev/null || true)}"
if [[ -z "${TG_ARN}" ]]; then
  TG_ARN="$(aws elbv2 describe-target-groups --region "${AWS_REGION}" \
    --names spendsmart-dev-eks --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null || true)"
fi
if [[ -z "${TG_ARN}" || "${TG_ARN}" == "None" ]]; then
  echo "ALB target group not found (terraform output alb_target_group_arn)." >&2
  exit 1
fi

aws eks update-kubeconfig --region "${AWS_REGION}" --name "${EKS_CLUSTER_NAME}" >/dev/null

mapfile -t INSTANCE_IDS < <(
  kubectl get nodes -o jsonpath='{range .items[*]}{.spec.providerID}{"\n"}{end}' \
    | sed -n 's|.*/\(i-[a-z0-9]*\)$|\1|p' | sort -u
)

if [[ "${#INSTANCE_IDS[@]}" -eq 0 ]]; then
  echo "No EKS node instances found." >&2
  exit 1
fi

TARGETS=()
for id in "${INSTANCE_IDS[@]}"; do
  TARGETS+=("Id=${id},Port=${NODE_PORT}")
done

aws elbv2 register-targets --region "${AWS_REGION}" \
  --target-group-arn "${TG_ARN}" \
  --targets "${TARGETS[@]}"

ALB_DNS="$(terraform output -raw alb_dns_name 2>/dev/null || aws elbv2 describe-load-balancers --region "${AWS_REGION}" \
  --names spendsmart-dev-alb --query 'LoadBalancers[0].DNSName' --output text)"

echo "Registered ${#INSTANCE_IDS[@]} node(s) on TG port ${NODE_PORT}."
echo "Frontend URL: http://${ALB_DNS}/"