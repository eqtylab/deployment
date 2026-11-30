{{/*
Expand the name of the chart.
*/}}
{{- define "eqty-skill-scanner.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "eqty-skill-scanner.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name (include "eqty-skill-scanner.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "eqty-skill-scanner.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels.
*/}}
{{- define "eqty-skill-scanner.labels" -}}
helm.sh/chart: {{ include "eqty-skill-scanner.chart" . }}
{{ include "eqty-skill-scanner.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels.
*/}}
{{- define "eqty-skill-scanner.selectorLabels" -}}
app.kubernetes.io/name: {{ include "eqty-skill-scanner.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Resolve the image repository, honoring customer registry mirror overrides.
*/}}
{{- define "eqty-skill-scanner.imageRepository" -}}
{{- $repository := .Values.image.repository -}}
{{- $registryOverride := default "" ((.Values.global).imageRegistryOverride) -}}
{{- $prefixOverride := default "" ((.Values.global).imageRepositoryPrefixOverride) -}}
{{- if $prefixOverride -}}
{{- printf "%s/%s" (trimSuffix "/" $prefixOverride) (base $repository) -}}
{{- else if $registryOverride -}}
{{- $parts := splitList "/" $repository -}}
{{- printf "%s/%s" (trimSuffix "/" $registryOverride) (join "/" (slice $parts 1)) -}}
{{- else -}}
{{- $repository -}}
{{- end -}}
{{- end -}}

{{/*
Resolve the full image reference.
*/}}
{{- define "eqty-skill-scanner.image" -}}
{{- if .Values.image.digest -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" .Values.image.digest) -}}
{{- fail "image.digest must be a sha256 digest" -}}
{{- end -}}
{{- printf "%s@%s" (include "eqty-skill-scanner.imageRepository" .) .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" (include "eqty-skill-scanner.imageRepository" .) (.Values.image.tag | default .Chart.AppVersion) -}}
{{- end -}}
{{- end -}}

{{/*
Name of the Secret holding the bearer token shared with Governance Service.
*/}}
{{- define "eqty-skill-scanner.tokenSecretName" -}}
{{- required "secrets.skillScanner.name (or global.secrets.skillScanner.secretName) is required: the scanner reads its bearer token from that Secret" (.Values.secrets.skillScanner.name | default ((((.Values.global).secrets).skillScanner).secretName)) -}}
{{- end -}}

{{/*
Key of the bearer token within the token Secret.
*/}}
{{- define "eqty-skill-scanner.tokenSecretKey" -}}
{{- (((((.Values.global).secrets).skillScanner).keys).token) | default "token" -}}
{{- end -}}
