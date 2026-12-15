{{- define "rabbitmq-users.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name | quote }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" | quote }}
{{- end -}}

{{- define "rabbitmq-users.clusterReference" -}}
{{- $root := index . 0 -}}
{{- $userName := index . 1 -}}
{{- $cluster := (index $root.Values.users $userName).cluster | default dict -}}
{{- $message := printf "users.%s.cluster.name is required" $userName -}}
{{- $name := tpl (required $message $cluster.name) $root -}}
rabbitmqClusterReference:
  name: {{ required $message $name | quote }}
  namespace: {{ $cluster.namespace | default $root.Release.Namespace | quote }}
{{- end -}}
