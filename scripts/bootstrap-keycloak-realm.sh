#!/usr/bin/env bash
# Create uniteconpro realm + public client on in-cluster Keycloak (HTTP ALB friendly).
set -Eeuo pipefail

NAMESPACE="${NAMESPACE:-spendsmart}"
KEYCLOAK_RELEASE="${KEYCLOAK_RELEASE:-spendsmart-keycloak}"
REALM="${KEYCLOAK_REALM:-uniteconpro}"
CLIENT_ID="${KEYCLOAK_CLIENT_ID:-uniteconpro}"
PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-}"
DEMO_USER="${DEMO_USER:-demo}"
DEMO_PASSWORD="${DEMO_PASSWORD:-Demo123!}"

if [[ -z "${PUBLIC_BASE_URL}" ]]; then
  SCRIPT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
  PUBLIC_BASE_URL="$(cd "${SCRIPT_ROOT}" && terraform output -raw alb_dns_name 2>/dev/null | xargs -I{} echo http://{} || true)"
fi
if [[ -z "${PUBLIC_BASE_URL}" ]]; then
  echo "Set PUBLIC_BASE_URL (e.g. http://your-alb.elb.amazonaws.com)" >&2
  exit 1
fi

ADMIN_PASS="${KEYCLOAK_ADMIN_PASSWORD:-}"
if [[ -z "${ADMIN_PASS}" ]]; then
  ADMIN_PASS="$(kubectl -n "${NAMESPACE}" get secret "${KEYCLOAK_RELEASE}-auth" -o jsonpath='{.data.admin-password}' | base64 -d)"
fi

kubectl -n "${NAMESPACE}" run kc-realm-bootstrap --rm -i --restart=Never --image=curlimages/curl:8.5.0 --command -- sh -c "
set -e
KC=http://${KEYCLOAK_RELEASE}.${NAMESPACE}.svc.cluster.local:8080
ALB='${PUBLIC_BASE_URL}'
ADMIN_PASS='${ADMIN_PASS}'
TOKEN=\$(curl -sS -X POST \"\$KC/realms/master/protocol/openid-connect/token\" \\
  -d 'client_id=admin-cli' -d 'username=admin' -d \"password=\$ADMIN_PASS\" -d 'grant_type=password' \\
  | sed -n 's/.*\"access_token\":\"\\([^\"]*\\)\".*/\\1/p')
test -n \"\$TOKEN\"
CODE=\$(curl -sS -o /dev/null -w '%{http_code}' -X POST \"\$KC/admin/realms\" \\
  -H \"Authorization: Bearer \$TOKEN\" -H 'Content-Type: application/json' \\
  -d '{\"realm\":\"${REALM}\",\"enabled\":true,\"sslRequired\":\"none\"}')
echo \"realm create/update: HTTP \$CODE (409 is OK if exists)\"
curl -sS -X PUT \"\$KC/admin/realms/${REALM}\" \\
  -H \"Authorization: Bearer \$TOKEN\" -H 'Content-Type: application/json' \\
  -d '{\"realm\":\"${REALM}\",\"enabled\":true,\"sslRequired\":\"none\"}' >/dev/null
CLIENT_JSON=\$(curl -sS \"\$KC/admin/realms/${REALM}/clients?clientId=${CLIENT_ID}\" -H \"Authorization: Bearer \$TOKEN\")
CID=\$(echo \"\$CLIENT_JSON\" | sed -n 's/.*\"id\":\"\\([^\"]*\\)\".*/\\1/p' | head -1)
if [ -z \"\$CID\" ]; then
  curl -sS -X POST \"\$KC/admin/realms/${REALM}/clients\" \\
    -H \"Authorization: Bearer \$TOKEN\" -H 'Content-Type: application/json' \\
    -d \"{\\\"clientId\\\":\\\"${CLIENT_ID}\\\",\\\"enabled\\\":true,\\\"publicClient\\\":true,\\\"directAccessGrantsEnabled\\\":true,\\\"standardFlowEnabled\\\":true,\\\"attributes\\\":{\\\"pkce.code.challenge.method\\\":\\\"S256\\\"},\\\"redirectUris\\\":[\\\"\$ALB/*\\\",\\\"\$ALB/login\\\",\\\"\$ALB/login/*\\\",\\\"\$ALB/silent-check-sso.html\\\",\\\"\$ALB/\\\"],\\\"webOrigins\\\":[\\\"\$ALB\\\",\\\"+\\\"]}\"
  CLIENT_JSON=\$(curl -sS \"\$KC/admin/realms/${REALM}/clients?clientId=${CLIENT_ID}\" -H \"Authorization: Bearer \$TOKEN\")
  CID=\$(echo \"\$CLIENT_JSON\" | sed -n 's/.*\"id\":\"\\([^\"]*\\)\".*/\\1/p' | head -1)
fi
curl -sS -X PUT \"\$KC/admin/realms/${REALM}/clients/\$CID\" \\
  -H \"Authorization: Bearer \$TOKEN\" -H 'Content-Type: application/json' \\
  -d \"{\\\"clientId\\\":\\\"${CLIENT_ID}\\\",\\\"enabled\\\":true,\\\"publicClient\\\":true,\\\"directAccessGrantsEnabled\\\":true,\\\"standardFlowEnabled\\\":true,\\\"attributes\\\":{\\\"pkce.code.challenge.method\\\":\\\"S256\\\"},\\\"redirectUris\\\":[\\\"\$ALB/*\\\",\\\"\$ALB/login\\\",\\\"\$ALB/login/*\\\",\\\"\$ALB/silent-check-sso.html\\\",\\\"\$ALB/\\\"],\\\"webOrigins\\\":[\\\"\$ALB\\\",\\\"+\\\"]}\"
echo 'client redirect URIs updated'
curl -sS -o /dev/null -w 'oidc via UI: %{http_code}\n' \"\$ALB/realms/${REALM}/.well-known/openid-configuration\"
"

echo "Optional demo user: ${DEMO_USER} (create manually in Keycloak admin if needed)."