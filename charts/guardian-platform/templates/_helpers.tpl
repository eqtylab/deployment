{{/*
Expand the name of the chart.
*/}}
{{- define "guardian-platform.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "guardian-platform.fullname" -}}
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
Create chart name and version as used by the chart label.
*/}}
{{- define "guardian-platform.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "guardian-platform.labels" -}}
helm.sh/chart: {{ include "guardian-platform.chart" . }}
{{ include "guardian-platform.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "guardian-platform.selectorLabels" -}}
app.kubernetes.io/name: {{ include "guardian-platform.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
The bundled HAProxy controller's ConfigMap settings as YAML. A string config is
evaluated with tpl against haproxyIngress's values, as the controller chart
does, then parsed
*/}}
{{- define "guardian-platform.haproxyConfig" -}}
{{- $config := ((.Values.haproxyIngress).controller).config | default dict }}
{{- if kindIs "string" $config }}
{{- $context := dict "Values" .Values.haproxyIngress "Release" .Release "Chart" .Chart "Capabilities" .Capabilities "Template" .Template }}
{{- $config = tpl $config $context | fromYaml }}
{{- if hasKey $config "Error" }}
{{- fail (printf "haproxyIngress.controller.config is a string that isn't a YAML map: %s" (get $config "Error")) }}
{{- end }}
{{- end }}
{{- toYaml $config }}
{{- end }}
