#!/usr/bin/env bash
# Official Keycloak image (quay.io) wired to in-cluster Bitnami PostgreSQL.
set -Eeuo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-spendsmart}"
NAMESPACE="${NAMESPACE:-spendsmart}"
POSTGRES_RELEASE="${POSTGRES_RELEASE:-spendsmart-postgres}"
KEYCLOAK_RELEASE="${KEYCLOAK_RELEASE:-spendsmart-keycloak}"
POSTGRES_USERNAME="${POSTGRES_USERNAME:-spendsmart}"
KEYCLOAK_DATABASE="${KEYCLOAK_DATABASE:-keycloak}"
KEYCLOAK_ADMIN_USER="${KEYCLOAK_ADMIN_USER:-admin}"
KEYCLOAK_IMAGE="${KEYCLOAK_IMAGE:-quay.io/keycloak/keycloak:26.0.7}"
KEYCLOAK_HTTP_PORT="${KEYCLOAK_HTTP_PORT:-8080}"

if [[ "${LOCAL_KUBERNETES:-false}" != "true" ]]; then
  aws eks update-kubeconfig --region "${AWS_REGION}" --name "${EKS_CLUSTER_NAME}" >/dev/null
fi

PG_SECRET="${POSTGRES_RELEASE}-postgresql"
if [[ -z "${POSTGRES_PASSWORD:-}" ]]; then
  POSTGRES_PASSWORD="$(kubectl -n "${NAMESPACE}" get secret "${PG_SECRET}" -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || true)"
fi
if [[ -z "${POSTGRES_PASSWORD}" ]]; then
  echo "POSTGRES_PASSWORD is required (or install ${PG_SECRET} secret first)." >&2
  exit 1
fi

if [[ -z "${KEYCLOAK_ADMIN_PASSWORD:-}" ]]; then
  KEYCLOAK_ADMIN_PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20)"
fi

helm uninstall "${KEYCLOAK_RELEASE}" -n "${NAMESPACE}" 2>/dev/null || true
kubectl -n "${NAMESPACE}" delete statefulset,deploy,svc -l "app.kubernetes.io/instance=${KEYCLOAK_RELEASE}" --ignore-not-found 2>/dev/null || true
kubectl -n "${NAMESPACE}" delete pod "${KEYCLOAK_RELEASE}-0" --ignore-not-found 2>/dev/null || true

echo "Waiting for PostgreSQL pod..."
kubectl -n "${NAMESPACE}" wait --for=condition=Ready pod \
  -l "app.kubernetes.io/instance=${POSTGRES_RELEASE},app.kubernetes.io/name=postgresql" \
  --timeout=600s

PG_POD="$(kubectl -n "${NAMESPACE}" get pods -l "app.kubernetes.io/instance=${POSTGRES_RELEASE},app.kubernetes.io/name=postgresql" -o jsonpath='{.items[0].metadata.name}')"

kubectl -n "${NAMESPACE}" exec "${PG_POD}" -- bash -c \
  "PGPASSWORD='${POSTGRES_PASSWORD}' psql -U '${POSTGRES_USERNAME}' -d postgres -tc \"SELECT 1 FROM pg_database WHERE datname='${KEYCLOAK_DATABASE}'\" | grep -q 1 || PGPASSWORD='${POSTGRES_PASSWORD}' psql -U '${POSTGRES_USERNAME}' -d postgres -c 'CREATE DATABASE ${KEYCLOAK_DATABASE};'"

kubectl -n "${NAMESPACE}" create secret generic "${KEYCLOAK_RELEASE}-auth" \
  --from-literal=admin-user="${KEYCLOAK_ADMIN_USER}" \
  --from-literal=admin-password="${KEYCLOAK_ADMIN_PASSWORD}" \
  --from-literal=db-password="${POSTGRES_PASSWORD}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n "${NAMESPACE}" apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${KEYCLOAK_RELEASE}
  namespace: ${NAMESPACE}
  labels:
    app: ${KEYCLOAK_RELEASE}
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ${KEYCLOAK_RELEASE}
  template:
    metadata:
      labels:
        app: ${KEYCLOAK_RELEASE}
    spec:
      containers:
        - name: keycloak
          image: ${KEYCLOAK_IMAGE}
          args:
            - start
            - --http-enabled=true
            - --hostname-strict=false
          ports:
            - containerPort: ${KEYCLOAK_HTTP_PORT}
              name: http
          env:
            - name: KC_BOOTSTRAP_ADMIN_USERNAME
              valueFrom:
                secretKeyRef:
                  name: ${KEYCLOAK_RELEASE}-auth
                  key: admin-user
            - name: KC_BOOTSTRAP_ADMIN_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: ${KEYCLOAK_RELEASE}-auth
                  key: admin-password
            - name: KC_DB
              value: postgres
            - name: KC_DB_URL
              value: jdbc:postgresql://${POSTGRES_RELEASE}-postgresql:5432/${KEYCLOAK_DATABASE}
            - name: KC_DB_USERNAME
              value: ${POSTGRES_USERNAME}
            - name: KC_DB_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: ${KEYCLOAK_RELEASE}-auth
                  key: db-password
            - name: KC_HEALTH_ENABLED
              value: "true"
            - name: KC_HTTP_ENABLED
              value: "true"
            - name: KC_HOSTNAME_STRICT
              value: "false"
            - name: KC_PROXY_HEADERS
              value: xforwarded
          readinessProbe:
            tcpSocket:
              port: ${KEYCLOAK_HTTP_PORT}
            initialDelaySeconds: 60
            periodSeconds: 15
          resources:
            requests:
              cpu: 250m
              memory: 768Mi
            limits:
              memory: 1536Mi
---
apiVersion: v1
kind: Service
metadata:
  name: ${KEYCLOAK_RELEASE}
  namespace: ${NAMESPACE}
spec:
  type: ClusterIP
  selector:
    app: ${KEYCLOAK_RELEASE}
  ports:
    - name: http
      port: ${KEYCLOAK_HTTP_PORT}
      targetPort: http
EOF

echo "Waiting for Keycloak deployment..."
kubectl -n "${NAMESPACE}" rollout status "deploy/${KEYCLOAK_RELEASE}" --timeout=900s
kubectl -n "${NAMESPACE}" get pods,svc -l "app=${KEYCLOAK_RELEASE}"
echo "Keycloak admin user: ${KEYCLOAK_ADMIN_USER} (password in secret ${KEYCLOAK_RELEASE}-auth)"