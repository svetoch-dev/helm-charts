{{- define "rmqOperator.clusterName" -}}
{{- if contains "rabbitmq-cluster-operator" .Release.Name -}}
{{- .Release.Name -}}
{{- else -}}
{{- printf "%s-rabbitmq-cluster-operator" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "rmqOperator.topologyName" -}}
{{- $name := printf "%s-rabbitmq-messaging-topology-operator" .Release.Name -}}
{{- if gt (len $name) 63 -}}
{{- printf "%s-topology" .Release.Name -}}
{{- else -}}
{{- $name -}}
{{- end -}}
{{- end -}}

{{- define "rmqOperator.webhook" -}}
{{- printf "%s-webhook" (include "rmqOperator.topologyName" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "rmqOperator.image" -}}
{{- printf "%s/%s" .registry .repository -}}
{{- if .digest }}@{{ .digest }}{{ else }}:{{ .tag }}{{ end -}}
{{- end -}}

{{/* The component distinguishes the two Deployments in the same release. */}}
{{- define "rmqOperator.selectorLabels" -}}
{{- $root := index . 0 -}}
{{- $operator := index . 1 -}}
app.kubernetes.io/name: {{ $root.Chart.Name | quote }}
app.kubernetes.io/instance: {{ $root.Release.Name | quote }}
app.kubernetes.io/component: {{ $operator.component | quote }}
{{- end -}}

{{- define "rmqOperator.labels" -}}
{{ include "rmqOperator.selectorLabels" . }}
app.kubernetes.io/part-of: rabbitmq
{{- end -}}

{{- define "rmqOperator.serviceAccount" -}}
{{- $root := index . 0 -}}
{{- $operator := index . 1 -}}
name: {{ tpl $operator.name $root | quote }}
namespace: {{ $root.Release.Namespace | quote }}
create: true
automountServiceAccountToken: false
{{- end -}}

{{- define "rmqOperator.affinity" -}}
podAntiAffinity:
  preferredDuringSchedulingIgnoredDuringExecution:
    - weight: 1
      podAffinityTerm:
        topologyKey: kubernetes.io/hostname
        labelSelector:
          matchLabels:
            {{- include "rmqOperator.selectorLabels" . | nindent 12 }}
{{- end -}}

{{- define "rmqOperator.networkPolicyIngress" -}}
{{- $root := index . 0 -}}
{{- $operator := index . 1 -}}
{{- $ports := $operator.ingressPorts }}
{{- if $root.Values.podMonitor.enabled }}
{{- $ports = append $ports (dict "port" $operator.metricsPort) }}
{{- end }}
{{- if $ports }}
- ports:
    {{- toYaml $ports | nindent 4 }}
{{- end }}
{{- end -}}

{{/* Look up a Service or container port by name, independently of list order. */}}
{{- define "rmqOperator.portNumber" -}}
{{- $root := index . 0 -}}
{{- $ports := index . 1 -}}
{{- $name := index . 2 -}}
{{- $number := 0 -}}
{{- range $ports -}}
  {{- if eq (tpl .name $root) $name -}}
    {{- $number = coalesce .containerPort .port -}}
  {{- end -}}
{{- end -}}
{{- if not $number -}}
  {{- fail (printf "missing RabbitMQ operator port named %s" $name) -}}
{{- end -}}
{{- $number -}}
{{- end -}}
