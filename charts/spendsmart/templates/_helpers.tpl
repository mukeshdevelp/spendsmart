{{/*
Expand the name of the chart.
*/}}
{{- define "spendsmart.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "spendsmart.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Chart label.
*/}}
{{- define "spendsmart.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "spendsmart.labels" -}}
helm.sh/chart: {{ include "spendsmart.chart" . }}
{{ include "spendsmart.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels.
*/}}
{{- define "spendsmart.selectorLabels" -}}
app.kubernetes.io/name: {{ include "spendsmart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Backend name.
*/}}
{{- define "spendsmart.backend.fullname" -}}
{{- printf "%s-backend" (include "spendsmart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Frontend name.
*/}}
{{- define "spendsmart.frontend.fullname" -}}
{{- printf "%s-frontend" (include "spendsmart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Cloud-Sentry name.
*/}}
{{- define "spendsmart.cloudsentry.fullname" -}}
{{- printf "%s-cloud-sentry" (include "spendsmart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Engine name.
*/}}
{{- define "spendsmart.engine.fullname" -}}
{{- printf "%s-engine" (include "spendsmart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Public UI / browser base URL (no trailing slash). */}}
{{- define "spendsmart.publicBaseUrl" -}}
{{- .Values.publicBaseUrl | trimSuffix "/" }}
{{- end }}

{{- define "spendsmart.postgresql.host" -}}
{{- .Values.postgresql.fullnameOverride | default (printf "%s-postgresql" .Release.Name) }}
{{- end }}

{{- define "spendsmart.clickhouse.host" -}}
{{- .Values.clickhouse.fullnameOverride | default (printf "%s-clickhouse" .Release.Name) }}
{{- end }}

{{- define "spendsmart.keycloak.host" -}}
{{- .Values.keycloak.fullnameOverride | default (printf "%s-keycloak" .Release.Name) }}
{{- end }}

{{- define "spendsmart.keycloak.secretName" -}}
{{- include "spendsmart.keycloak.host" . }}
{{- end }}

{{- define "spendsmart.backend.internalUrl" -}}
{{- printf "http://%s.%s.svc.cluster.local:%v" (include "spendsmart.backend.fullname" .) .Release.Namespace .Values.backend.service.port }}
{{- end }}

{{- define "spendsmart.keycloak.hostname" -}}
{{- $u := include "spendsmart.publicBaseUrl" . | trimPrefix "https://" | trimPrefix "http://" }}
{{- (splitList "/" $u | first) }}
{{- end }}

{{- define "spendsmart.keycloak.envConfigMapName" -}}
{{- printf "%s-keycloak-env" .Release.Name }}
{{- end }}

{{- define "spendsmart.keycloak.appConfigMapName" -}}
{{- printf "%s-keycloak-app" .Release.Name }}
{{- end }}

{{- define "spendsmart.keycloak.realmUrlPublic" -}}
{{- printf "%s/realms/%s" (include "spendsmart.publicBaseUrl" .) .Values.keycloakRealm.name }}
{{- end }}

{{- define "spendsmart.keycloak.realmUrlInternal" -}}
{{- printf "http://%s.%s.svc.cluster.local:%v/realms/%s" (include "spendsmart.keycloak.host" .) .Release.Namespace (.Values.keycloak.service.ports.http | default 8080) .Values.keycloakRealm.name }}
{{- end }}
