{{/* vim: set filetype=mustache: */}}
{{- define "postgres-cluster.defaultS3Endpoint" -}}
{{- if eq .Values.global.env.cloud.name "yc" -}}
https://storage.yandexcloud.net
{{- end -}}
{{- end -}}

{{/*
Expand the name of the chart.
*/}}
{{- define "postgres-cluster.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "postgres-cluster.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "postgres-cluster.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "postgres-cluster.labels" -}}
app.kubernetes.io/name: {{ include "postgres-cluster.name" . }}
helm.sh/chart: {{ include "postgres-cluster.chart" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Pod Selector labels
*/}}
{{- define "postgres-cluster.podSelectorLabels" -}}
app.kubernetes.io/name: {{ include "postgres-cluster.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "postgres-cluster.defaultSidecars" -}}
{{- if .Values.defaultSidecars.enabled }}
{{- range $index, $db := (keys .Values.preparedDatabases | sortAlpha )}}
{{- $dbName := $db | replace "_" "-" }}
{{ $db }}:
  name: "pg-exporter-{{ $dbName }}"
  image: "{{ tpl $.Values.defaultSidecars.pgExporterImage $ }}"
  ports:
    - containerPort: {{ add "9187" $index }}
      name: {{ printf "metrics-%s" $dbName | trunc 15 }}
  resources:
    limits:
      cpu: 400m
      memory: 200Mi
    requests:
      cpu: 10m
      memory: 15Mi
  env:
{{- if eq $index 0 }}
    DATA_SOURCE_NAME:
      value: "postgresql://$(POSTGRES_USER):$(POSTGRES_PASSWORD)@localhost:5432/{{ $db }}?sslmode=disable"
    PG_EXPORTER_COLLECTOR_DATABASE:
      value: "true"
    PG_EXPORTER_COLLECTOR_LOCKS:
      value: "true"
    PG_EXPORTER_COLLECTOR_REPLICATION:
      value: "true"
    PG_EXPORTER_COLLECTOR_REPLICATION_SLOT:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_BGWRITER:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_DATABASE:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_USER_TABLES:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_STATEMENTS:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_STATEMENTS_INCLUDE_QUERY:
      value: "true"
    PG_EXPORTER_COLLECTOR_STAT_STATEMENTS_QUERY_LENGTH:
      value: "5000"
    PG_EXPORTER_COLLECTOR_STATIO_USER_INDEXES:
      value: "true"
    PG_EXPORTER_COLLECTOR_STATIO_USER_TABLES:
      value: "true"
    PG_EXPORTER_COLLECTOR_WAL:
      value: "true"
    PG_EXPORTER_DISABLE_SETTINGS_METRICS:
      value: "false"
{{- else }}
    PG_EXPORTER_WEB_LISTEN_ADDRESS:
      value: "{{ add "9187" $index }}"
    DATA_SOURCE_NAME:
      value: postgresql://$(POSTGRES_USER):$(POSTGRES_PASSWORD)@localhost:5432/{{ $db }}?sslmode=disable
    PG_EXPORTER_COLLECTOR_STAT_USER_TABLES:
      value: "true"
    PG_EXPORTER_COLLECTOR_STATIO_USER_INDEXES:
      value: "true"
    PG_EXPORTER_COLLECTOR_STATIO_USER_TABLES:
      value: "true"
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{- define "postgres-cluster.defaultPodMetricsEndpoints" }}
{{- if .Values.defaultSidecars.enabled }}
{{- range $db := (keys .Values.preparedDatabases | sortAlpha )}}
{{- $dbName := $db | replace "_" "-" | trunc 15 }}
{{ $db }}:
  port: {{ printf "metrics-%s" $dbName | trunc 15 }}
  relabelings:
    - sourceLabels: [__meta_kubernetes_pod_label_app_kubernetes_io_instance]
      action: Replace
      regex: (.*)
      targetLabel: label_app_kubernetes_io_instance
{{- end }}
{{- end }}
{{- end }}

{{- define "postgres-cluster.fluentbitPodMetricsEndpoints" }}
{{- if .Values.fluentbit.enabled }}
{{- with .Values.fluentbit.metricsEndpoints }}
{{- tpl (toYaml .) $ }}
{{- end }}
{{- end }}
{{- end }}

{{- define "postgres-cluster.fluentbitSidecars" -}}
  {{- if .Values.fluentbit.enabled }}
  {{- with .Values.fluentbit.sidecars }}
  {{- tpl (toYaml .) $ | nindent 2 }}
  {{- end }}
  {{- end }}
{{- end }}

{{- define "postgres-cluster.additionalVolumes" -}}
  {{- if .Values.fluentbit.enabled }}
  {{- with .Values.fluentbit.additionalVolumes }}
  {{- tpl (toYaml .) $ | nindent 2 }}
  {{- end }}
  {{- end }}
  {{- with .Values.additionalVolumes }}
  {{- tpl (toYaml .) $ | nindent 2 }}
  {{- end }}
{{- end }}

{{- define "postgres-cluster.walEnv" -}}
{{- $vedro := .Values.vedro -}}
{{- $cloud := .Values.global.env.cloud -}}
{{- $storage := $cloud.buckets.type -}}
{{- $overrides := $vedro.walEnv | default dict -}}
{{- if hasKey $overrides $storage }}
{{- with index $overrides $storage }}
{{ toYaml . }}
{{- end }}
{{- else if eq $storage "gcs" }}
- name: WAL_GS_BUCKET
  value: {{ tpl $vedro.buckets.wal.name . | quote }}
{{- else if eq $storage "s3" }}
- name: WAL_S3_BUCKET
  value: {{ tpl $vedro.buckets.wal.name . | quote }}
- name: AWS_ENDPOINT
  value: {{ tpl $vedro.walS3Endpoint . | quote }}
{{- end }}
{{- if and (eq $storage "s3") (has $cloud.name .Values.global.vedro.principals.staticCredsClouds) }}
{{- if hasKey $vedro "s3CredentialsEnv" }}
{{- with $vedro.s3CredentialsEnv }}
{{ toYaml . }}
{{- end }}
{{- else }}
{{- $secret := tpl .Values.global.vedro.principals.default.secretName . }}
{{- range list "AWS_ACCESS_KEY_ID" "AWS_SECRET_ACCESS_KEY" }}
- name: {{ . }}
  valueFrom:
    secretKeyRef:
      name: {{ $secret | quote }}
      key: {{ . }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{- define "postgres-cluster.logicalBackupName" -}}
{{- printf "%s-backup" (include "postgres-cluster.fullname" . | trunc 45 | trimSuffix "-") -}}
{{- end }}

{{- define "postgres-cluster.logicalBackupEnv" -}}
- name: SCOPE
  value: {{ include "postgres-cluster.fullname" . | quote }}
- name: CLUSTER_NAME_LABEL
  value: {{ .Values.logicalBackup.clusterNameLabel | quote }}
- name: POD_NAMESPACE
  valueFrom:
    fieldRef:
      fieldPath: metadata.namespace
- name: PG_VERSION
  value: {{ .Values.postgresql.version | default "" | quote }}
- name: PGPORT
  value: "5432"
- name: PGUSER
  value: {{ .Values.logicalBackup.username | quote }}
- name: PGDATABASE
  value: {{ .Values.logicalBackup.database | quote }}
- name: PGSSLMODE
  value: require
- name: PGPASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ tpl .Values.logicalBackup.credentialsSecretName . | quote }}
      key: password
- name: LOGICAL_BACKUP_PROVIDER
  value: {{ .Values.global.env.cloud.buckets.type | quote }}
- name: LOGICAL_BACKUP_S3_BUCKET
  value: {{ tpl (index .Values.vedro.buckets "logical-backup").name . | quote }}
- name: LOGICAL_BACKUP_S3_BUCKET_PREFIX
  value: spilo
{{- end }}

{{- define "postgres-cluster.logicalBackupS3Env" -}}
- name: LOGICAL_BACKUP_S3_ENDPOINT
  value: {{ tpl .Values.logicalBackup.s3Endpoint . | quote }}
- name: LOGICAL_BACKUP_S3_REGION
  value: {{ .Values.global.env.cloud.location.region | default "" | quote }}
- name: LOGICAL_BACKUP_S3_SSE
  value: ""
- name: LOGICAL_BACKUP_S3_RETENTION_TIME
  value: ""
{{- end }}

{{- define "postgres-cluster.logicalBackupCommand" -}}
set -euo pipefail
namespace=$1
cluster=$2
api_host=$KUBERNETES_SERVICE_HOST
if [[ $api_host == *:* ]]; then
  api_host="[$api_host]"
fi
service_account=/var/run/secrets/kubernetes.io/serviceaccount
token=$(cat "$service_account/token")
uid=$(curl --fail --silent --show-error --max-time 30 \
  --cacert "$service_account/ca.crt" \
  --header "Authorization: Bearer $token" \
  "https://$api_host:${KUBERNETES_SERVICE_PORT:-443}/apis/acid.zalan.do/v1/namespaces/$namespace/postgresqls/$cluster" |
  jq -er '.metadata.uid | strings | select(length > 0)')
export LOGICAL_BACKUP_S3_BUCKET_SCOPE_SUFFIX="/$uid"
exec /dump.sh
{{- end }}
