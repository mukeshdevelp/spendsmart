#!/usr/bin/env bash
# Tunnel the SpendSmart ALB through ngrok (HTTPS) and redeploy app + Keycloak redirects.
#
# Prereqs:
#   1. ngrok account: https://dashboard.ngrok.com/
#   2. export NGROK_AUTHTOKEN='...'  (from dashboard)
#   3. aws/eks access (same as deploy-app.sh)
#
# Usage:
#   ./scripts/ngrok-spendsmart.sh              # start tunnel + configure cluster
#   PUBLIC_BASE_URL=https://xxx.ngrok-free.app ./scripts/ngrok-spendsmart.sh --configure-only
#   ./scripts/ngrok-spendsmart.sh --stop       # stop background ngrok for this project
set -Eeuo pipefail

SCRIPT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AWS_REGION="${AWS_REGION:-us-east-1}"
NGROK_API="${NGROK_API:-http://127.0.0.1:4040}"
NGROK_PID_FILE="${NGROK_PID_FILE:-${SCRIPT_ROOT}/.ngrok-spendsmart.pid}"
CONFIGURE_ONLY=false
STOP_ONLY=false

for arg in "$@"; do
  case "$arg" in
    --configure-only) CONFIGURE_ONLY=true ;;
    --stop) STOP_ONLY=true ;;
    -h|--help)
      sed -n '1,20p' "$0"
      exit 0
      ;;
  esac
done

stop_ngrok() {
  if [[ -f "${NGROK_PID_FILE}" ]]; then
    local pid
    pid="$(cat "${NGROK_PID_FILE}")"
    if kill -0 "${pid}" 2>/dev/null; then
      kill "${pid}" 2>/dev/null || true
      echo "Stopped ngrok (pid ${pid})."
    fi
    rm -f "${NGROK_PID_FILE}"
  fi
}

if [[ "${STOP_ONLY}" == "true" ]]; then
  stop_ngrok
  exit 0
fi

alb_upstream() {
  local alb
  alb="$(cd "${SCRIPT_ROOT}" && terraform output -raw alb_dns_name 2>/dev/null || true)"
  if [[ -z "${alb}" ]]; then
    echo "ERROR: terraform output alb_dns_name is empty. Deploy EKS/ALB first." >&2
    exit 1
  fi
  echo "http://${alb}:80"
}

wait_for_ngrok_url() {
  local tries=0 url=""
  while [[ $tries -lt 60 ]]; do
    url="$(curl -fsS "${NGROK_API}/api/tunnels" 2>/dev/null | python3 -c "
import json,sys
try:
    data=json.load(sys.stdin)
    for t in data.get('tunnels',[]):
        u=t.get('public_url','')
        if u.startswith('https:'):
            print(u)
            break
except Exception:
    pass
" 2>/dev/null || true)"
    if [[ -n "${url}" ]]; then
      echo "${url}"
      return 0
    fi
    tries=$((tries + 1))
    sleep 1
  done
  return 1
}

start_ngrok() {
  if ! command -v ngrok >/dev/null 2>&1; then
    cat >&2 <<'EOF'
ngrok CLI not found. Install then retry:
  curl -sSL https://ngrok-agent.s3.amazonaws.com/ngrok.asc | sudo tee /etc/apt/trusted.gpg.d/ngrok.asc >/dev/null
  echo "deb https://ngrok-agent.s3.amazonaws.com bookworm main" | sudo tee /etc/apt/sources.list.d/ngrok.list
  sudo apt update && sudo apt install -y ngrok
Or: https://ngrok.com/download
EOF
    exit 1
  fi

  if [[ -z "${NGROK_AUTHTOKEN:-}" ]]; then
    echo "ERROR: Set NGROK_AUTHTOKEN (https://dashboard.ngrok.com/get-started/your-authtoken)" >&2
    exit 1
  fi

  ngrok config add-authtoken "${NGROK_AUTHTOKEN}" >/dev/null 2>&1 || true

  stop_ngrok
  local upstream
  upstream="$(alb_upstream)"
  echo "Starting ngrok → ${upstream}" >&2
  # Client Host is the ngrok URL; ALB accepts any Host on the default listener.
  nohup ngrok http "${upstream}" --log=stdout >"${SCRIPT_ROOT}/.ngrok-spendsmart.log" 2>&1 &
  echo $! >"${NGROK_PID_FILE}"

  local public_url
  if ! public_url="$(wait_for_ngrok_url)"; then
    echo "ERROR: ngrok did not expose an HTTPS URL. See ${SCRIPT_ROOT}/.ngrok-spendsmart.log" >&2
    exit 1
  fi
  # No trailing slash
  public_url="${public_url%/}"
  echo "${public_url}"
}

configure_cluster() {
  local base="$1"
  export PUBLIC_BASE_URL="${base}"
  echo "Configuring SpendSmart for ${PUBLIC_BASE_URL}"
  USE_ECR_IMAGES="${USE_ECR_IMAGES:-true}" SKIP_HARBOR="${SKIP_HARBOR:-true}" \
    "${SCRIPT_ROOT}/scripts/deploy-app.sh"
  PUBLIC_BASE_URL="${PUBLIC_BASE_URL}" "${SCRIPT_ROOT}/scripts/bootstrap-keycloak-realm.sh"
  echo ""
  echo "Open in browser: ${PUBLIC_BASE_URL}/login"
  echo "Keycloak login: demo / Demo123! (unless you use another user)"
  echo "Stop tunnel: ${SCRIPT_ROOT}/scripts/ngrok-spendsmart.sh --stop"
  echo "Ngrok logs: ${SCRIPT_ROOT}/.ngrok-spendsmart.log"
}

if [[ "${CONFIGURE_ONLY}" == "true" ]]; then
  if [[ -z "${PUBLIC_BASE_URL:-}" ]]; then
    echo "ERROR: set PUBLIC_BASE_URL=https://your-subdomain.ngrok-free.app" >&2
    exit 1
  fi
  configure_cluster "${PUBLIC_BASE_URL}"
  exit 0
fi

PUBLIC_HTTPS="$(start_ngrok)"
configure_cluster "${PUBLIC_HTTPS}"