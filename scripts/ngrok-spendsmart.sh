#!/usr/bin/env bash
# HTTPS tunnel to the SpendSmart ALB (Keycloak PKCE needs a secure context).
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PID_FILE="${ROOT}/.ngrok-spendsmart.pid"
LOG_FILE="${ROOT}/.ngrok-spendsmart.log"

if ! command -v ngrok >/dev/null 2>&1; then
  echo "Install ngrok and run: ngrok config add-authtoken <token>" >&2
  exit 1
fi

if [[ "${1:-}" == "stop" ]]; then
  if [[ -f "${PID_FILE}" ]]; then
    kill "$(cat "${PID_FILE}")" 2>/dev/null || true
    rm -f "${PID_FILE}"
  fi
  echo "Stopped ngrok (if running)."
  exit 0
fi

ALB_DNS="$(cd "${ROOT}" && terraform output -raw alb_dns_name 2>/dev/null || true)"
if [[ -z "${ALB_DNS}" ]]; then
  echo "Run terraform apply first (need alb_dns_name output)." >&2
  exit 1
fi

if [[ -f "${PID_FILE}" ]] && kill -0 "$(cat "${PID_FILE}")" 2>/dev/null; then
  kill "$(cat "${PID_FILE}")" 2>/dev/null || true
  sleep 1
fi

echo "Tunneling https://… → http://${ALB_DNS}:80 (log: ${LOG_FILE})"
nohup ngrok http "http://${ALB_DNS}:80" --log=stdout >>"${LOG_FILE}" 2>&1 &
echo $! >"${PID_FILE}"
sleep 2

PUBLIC_URL=""
if curl -sf http://127.0.0.1:4040/api/tunnels >/dev/null 2>&1; then
  PUBLIC_URL="$(curl -sf http://127.0.0.1:4040/api/tunnels | python3 -c "
import sys, json
for t in json.load(sys.stdin).get('tunnels', []):
    u = t.get('public_url', '')
    if u.startswith('https:'):
        print(u.rstrip('/'))
        break
" 2>/dev/null || true)"
fi

if [[ -n "${PUBLIC_URL}" ]]; then
  echo ""
  echo "Public URL: ${PUBLIC_URL}"
  echo "terraform.tfvars: public_base_url = \"${PUBLIC_URL}\""
  echo "Open: ${PUBLIC_URL}/login"
else
  echo "Tunnel starting; inspect: curl -s http://127.0.0.1:4040/api/tunnels"
fi