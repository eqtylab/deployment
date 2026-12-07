{{/*
Expand the name of the chart.
*/}}
{{- define "llm-gateway.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "llm-gateway.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name (include "llm-gateway.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "llm-gateway.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "llm-gateway.labels" -}}
helm.sh/chart: {{ include "llm-gateway.chart" . }}
{{ include "llm-gateway.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels
*/}}
{{- define "llm-gateway.selectorLabels" -}}
app.kubernetes.io/name: {{ include "llm-gateway.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Resolve the image repository, honoring customer registry mirror overrides.
*/}}
{{- define "llm-gateway.imageRepository" -}}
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
{{- define "llm-gateway.image" -}}
{{- if .Values.image.digest -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" .Values.image.digest) -}}
{{- fail "image.digest must be a sha256 digest" -}}
{{- end -}}
{{- printf "%s@%s" (include "llm-gateway.imageRepository" .) .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" (include "llm-gateway.imageRepository" .) (.Values.image.tag | default .Chart.AppVersion) -}}
{{- end -}}
{{- end -}}

{{/*
Whether the bundled single-node Valkey is enabled. Handles valkey: null and
--set-string valkey.enabled=false without treating the string "false" as truthy.
*/}}
{{- define "llm-gateway.valkey.enabled" -}}
{{- $vk := .Values.valkey | default dict -}}
{{- if and (hasKey $vk "enabled") (not (kindIs "invalid" $vk.enabled)) -}}
{{- if kindIs "bool" $vk.enabled -}}
{{- if $vk.enabled }}true{{ end -}}
{{- else if eq (lower (toString $vk.enabled)) "true" -}}
true
{{- else if ne (lower (toString $vk.enabled)) "false" -}}
{{- fail (printf "valkey.enabled must be a boolean (got %v)" $vk.enabled) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Bundled Valkey fullname. Reserve space for the -valkey suffix before truncating
so a 63-character gateway fullname cannot collide with Valkey's resources.
*/}}
{{- define "llm-gateway.valkey.fullname" -}}
{{- printf "%s-valkey" (include "llm-gateway.fullname" . | trunc 56 | trimSuffix "-") -}}
{{- end -}}

{{/*
Bundled Valkey selector labels.
*/}}
{{- define "llm-gateway.valkey.selectorLabels" -}}
app.kubernetes.io/name: {{ include "llm-gateway.name" . }}-valkey
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Bundled Valkey common labels.
*/}}
{{- define "llm-gateway.valkey.labels" -}}
helm.sh/chart: {{ include "llm-gateway.chart" . }}
{{ include "llm-gateway.valkey.selectorLabels" . }}
app.kubernetes.io/component: valkey
{{- $vkTag := (((.Values.valkey) | default dict).image | default dict).tag -}}
{{- if $vkTag }}
app.kubernetes.io/version: {{ $vkTag | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Deterministic bundled Valkey password when explicitly set or found via lookup.
Empty on offline renders with valkey.password unset.
*/}}
{{- define "llm-gateway.valkey.deterministicPassword" -}}
{{- $vk := .Values.valkey | default dict -}}
{{- if $vk.password -}}
{{- $vk.password -}}
{{- else -}}
{{- $secretName := include "llm-gateway.valkey.fullname" . -}}
{{- $existing := lookup "v1" "Secret" .Release.Namespace $secretName -}}
{{- if and $existing (dig "data" "password" "" $existing) -}}
{{- index $existing.data "password" | b64dec -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Scrypt-derived checksum of the deterministic bundled Valkey password, scoped
to the Valkey fullname and release namespace. Empty on offline renders with
valkey.password unset.
*/}}
{{- define "llm-gateway.valkey.passwordChecksum" -}}
{{- $pw := include "llm-gateway.valkey.deterministicPassword" . -}}
{{- if $pw -}}
{{- derivePassword 1 "maximum" $pw (include "llm-gateway.valkey.fullname" .) .Release.Namespace | sha256sum -}}
{{- end -}}
{{- end -}}

{{/*
Convert a Kubernetes or Valkey memory quantity (e.g. 256Mi, 1Gi, 500M, 1G,
192mb, 1gb, or bytes) to an integer byte count.
*/}}
{{- define "llm-gateway.valkey.memoryToBytes" -}}
{{- $raw := "" -}}
{{- if has (kindOf .) (list "int" "int64" "float64") -}}
{{- if ne (float64 .) (float64 (int64 .)) -}}
{{- fail (printf "memory quantity %v must be a whole number of bytes or include a unit" .) -}}
{{- end -}}
{{- $raw = printf "%d" (int64 .) -}}
{{- else -}}
{{- $raw = trim (toString .) -}}
{{- end -}}
{{- if not (regexMatch "^[0-9]+(\\.[0-9]+)?([A-Za-z]+)?$" $raw) -}}
{{- fail (printf "invalid memory quantity %q" $raw) -}}
{{- end -}}
{{- $numStr := regexFind "^[0-9]+(\\.[0-9]+)?" $raw -}}
{{- $unit := trimPrefix $numStr $raw -}}
{{- $mult := 0 -}}
{{- if or (eq $unit "") (eq $unit "b") (eq $unit "B") -}}
{{- $mult = 1 -}}
{{- else if or (eq $unit "Ki") (eq (lower $unit) "kb") -}}
{{- $mult = 1024 -}}
{{- else if or (eq $unit "Mi") (eq (lower $unit) "mb") -}}
{{- $mult = 1048576 -}}
{{- else if or (eq $unit "Gi") (eq (lower $unit) "gb") -}}
{{- $mult = 1073741824 -}}
{{- else if or (eq $unit "Ti") (eq (lower $unit) "tb") -}}
{{- $mult = 1099511627776 -}}
{{- else if eq (lower $unit) "k" -}}
{{- $mult = 1000 -}}
{{- else if eq (lower $unit) "m" -}}
{{- $mult = 1000000 -}}
{{- else if eq (lower $unit) "g" -}}
{{- $mult = 1000000000 -}}
{{- else if eq (lower $unit) "t" -}}
{{- $mult = 1000000000000 -}}
{{- else -}}
{{- fail (printf "unsupported memory unit %q in %q (supported: Ki/Mi/Gi/Ti, k/M/G/T, kb/mb/gb/tb, or bytes)" $unit $raw) -}}
{{- end -}}
{{- $bytes := int64 (mulf (float64 $numStr) (float64 $mult)) -}}
{{- if le $bytes (int64 0) -}}
{{- fail (printf "memory quantity %q must be greater than 0" $raw) -}}
{{- end -}}
{{- printf "%d" $bytes -}}
{{- end -}}
