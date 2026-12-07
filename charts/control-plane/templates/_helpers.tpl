{{/*
Expand the name of the chart.
*/}}
{{- define "control-plane.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "control-plane.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name (include "control-plane.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "control-plane.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "control-plane.labels" -}}
helm.sh/chart: {{ include "control-plane.chart" . }}
{{ include "control-plane.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels
*/}}
{{- define "control-plane.selectorLabels" -}}
app.kubernetes.io/name: {{ include "control-plane.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Resolve the image repository, honoring customer registry mirror overrides.
*/}}
{{- define "control-plane.imageRepository" -}}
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
{{- define "control-plane.image" -}}
{{- if .Values.image.digest -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" .Values.image.digest) -}}
{{- fail "image.digest must be a sha256 digest" -}}
{{- end -}}
{{- printf "%s@%s" (include "control-plane.imageRepository" .) .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" (include "control-plane.imageRepository" .) (.Values.image.tag | default .Chart.AppVersion) -}}
{{- end -}}
{{- end -}}

{{/*
Validate an artifactstore-backed object storage block (plugin artifacts or audit bodies).
Expects a dict with: storage, secrets, configPath, secretsPath, filePathField, requireCleanFilePath.
*/}}
{{- define "control-plane.objectStorage.validate" -}}
{{- $storage := .storage | default dict -}}
{{- $azure := $storage.azure | default dict -}}
{{- $file := $storage.file | default dict -}}
{{- $secrets := .secrets | default dict -}}
{{- $azureSecrets := $secrets.azure | default dict -}}
{{- if $storage.provider -}}
{{- if not (has $storage.provider (list "gcs" "s3" "azure" "file")) -}}
{{- fail (printf "%s.provider must be one of gcs, s3, azure, file" .configPath) -}}
{{- end -}}
{{- if eq $storage.provider "azure" -}}
{{- $modes := 0 -}}
{{- range (list $azure.connectionString $azure.accountKey $azureSecrets.name $azure.useManagedIdentity) -}}
{{- if . }}{{ $modes = add1 $modes }}{{ end -}}
{{- end -}}
{{- if ne (int $modes) 1 -}}
{{- fail (printf "%s.azure requires exactly one of connectionString, accountKey, useManagedIdentity, or %s.azure.name" .configPath .secretsPath) -}}
{{- end -}}
{{- if and (or $azure.accountKey $azure.useManagedIdentity) (not $azure.accountName) -}}
{{- fail (printf "%s.azure.accountName is required with accountKey or useManagedIdentity" .configPath) -}}
{{- end -}}
{{- if and $azure.connectionString $azure.endpoint -}}
{{- fail (printf "%s.azure.endpoint cannot be combined with connectionString" .configPath) -}}
{{- end -}}
{{- end -}}
{{- if eq $storage.provider "file" -}}
{{- if not $file.existingClaim -}}
{{- fail (printf "%s.file.existingClaim is required when provider is file" .configPath) -}}
{{- end -}}
{{- $filePath := ternary $file.mountPath $storage.bucket (eq .filePathField "file.mountPath") -}}
{{- if .requireCleanFilePath -}}
{{- if or (not (hasPrefix "/" (default "" $filePath))) (ne (clean $filePath) $filePath) -}}
{{- fail (printf "%s.%s must be a clean absolute path when provider is file" .configPath .filePathField) -}}
{{- end -}}
{{- else if not (hasPrefix "/" (default "" $filePath)) -}}
{{- fail (printf "%s.%s must be an absolute path when provider is file" .configPath .filePathField) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Render container env vars for an artifactstore-backed object storage block.
When includeConfig is true, emits provider and non-secret settings alongside credentials;
when false, emits only credential env vars (used by plugin artifact storage, whose non-secret
settings stay in container args).
*/}}
{{- define "control-plane.objectStorage.env" -}}
{{- $storage := .storage | default dict -}}
{{- $gcs := $storage.gcs | default dict -}}
{{- $s3 := $storage.s3 | default dict -}}
{{- $azure := $storage.azure | default dict -}}
{{- $secrets := .secrets | default dict -}}
{{- $gcsSecrets := $secrets.gcs | default dict -}}
{{- $s3Secrets := $secrets.s3 | default dict -}}
{{- $s3SecretKeys := $s3Secrets.keys | default dict -}}
{{- $azureSecrets := $secrets.azure | default dict -}}
{{- $azureSecretKeys := $azureSecrets.keys | default dict -}}
{{- $gcsSecretKey := $gcsSecrets.key | default "serviceAccountJson" -}}
{{- $gcsMountPath := $gcs.mountPath | default .defaultGCSMountPath -}}
{{- if $storage.provider -}}
{{- if .includeConfig }}
- name: {{ printf "%s_PROVIDER" .envPrefix }}
  value: {{ $storage.provider | quote }}
{{- if eq $storage.provider "gcs" }}
{{- if $gcs.endpoint }}
- name: {{ printf "%s_GCS_ENDPOINT" .envPrefix }}
  value: {{ $gcs.endpoint | quote }}
{{- end }}
{{- if $gcsSecrets.name }}
- name: {{ printf "%s_GCS_CREDENTIALS_FILE" .envPrefix }}
  value: {{ printf "%s/%s" (trimSuffix "/" $gcsMountPath) $gcsSecretKey | quote }}
{{- end }}
{{- end }}
{{- if eq $storage.provider "s3" }}
{{- if $s3.endpoint }}
- name: {{ printf "%s_S3_ENDPOINT" .envPrefix }}
  value: {{ $s3.endpoint | quote }}
{{- end }}
- name: {{ printf "%s_S3_REGION" .envPrefix }}
  value: {{ required (printf "%s.s3.region is required when provider is s3" .configPath) $s3.region | quote }}
- name: {{ printf "%s_S3_FORCE_PATH_STYLE" .envPrefix }}
  value: {{ ternary "true" "false" ($s3.forcePathStyle | default false) | quote }}
{{- end }}
{{- if eq $storage.provider "azure" }}
{{- if $azure.accountName }}
- name: {{ printf "%s_AZURE_ACCOUNT_NAME" .envPrefix }}
  value: {{ $azure.accountName | quote }}
{{- end }}
{{- if $azure.endpoint }}
- name: {{ printf "%s_AZURE_ENDPOINT" .envPrefix }}
  value: {{ $azure.endpoint | quote }}
{{- end }}
{{- if $azure.useManagedIdentity }}
- name: {{ printf "%s_AZURE_USE_MANAGED_IDENTITY" .envPrefix }}
  value: "true"
{{- end }}
{{- end }}
{{- end }}
{{- if eq $storage.provider "s3" }}
{{- if $s3Secrets.name }}
- name: {{ printf "%s_S3_ACCESS_KEY_ID" .envPrefix }}
  valueFrom:
    secretKeyRef:
      name: {{ $s3Secrets.name | quote }}
      key: {{ $s3SecretKeys.accessKeyID | default "accessKeyID" | quote }}
- name: {{ printf "%s_S3_SECRET_ACCESS_KEY" .envPrefix }}
  valueFrom:
    secretKeyRef:
      name: {{ $s3Secrets.name | quote }}
      key: {{ $s3SecretKeys.secretAccessKey | default "secretAccessKey" | quote }}
{{- else }}
- name: {{ printf "%s_S3_ACCESS_KEY_ID" .envPrefix }}
  value: {{ required (printf "%s.s3.accessKeyID is required when provider is s3 and %s.s3.name is empty" .configPath .secretsPath) $s3.accessKeyID | quote }}
- name: {{ printf "%s_S3_SECRET_ACCESS_KEY" .envPrefix }}
  value: {{ required (printf "%s.s3.secretAccessKey is required when provider is s3 and %s.s3.name is empty" .configPath .secretsPath) $s3.secretAccessKey | quote }}
{{- end }}
{{- end }}
{{- if eq $storage.provider "azure" }}
{{- if $azureSecrets.name }}
- name: {{ printf "%s_AZURE_ACCOUNT_KEY" .envPrefix }}
  valueFrom:
    secretKeyRef:
      name: {{ $azureSecrets.name | quote }}
      key: {{ $azureSecretKeys.accountKey | default "accountKey" | quote }}
      optional: true
- name: {{ printf "%s_AZURE_CONNECTION_STRING" .envPrefix }}
  valueFrom:
    secretKeyRef:
      name: {{ $azureSecrets.name | quote }}
      key: {{ $azureSecretKeys.connectionString | default "connectionString" | quote }}
      optional: true
{{- else if $azure.accountKey }}
- name: {{ printf "%s_AZURE_ACCOUNT_KEY" .envPrefix }}
  value: {{ $azure.accountKey | quote }}
{{- else if $azure.connectionString }}
- name: {{ printf "%s_AZURE_CONNECTION_STRING" .envPrefix }}
  value: {{ $azure.connectionString | quote }}
{{- end }}
{{- end }}
{{- end -}}
{{- end -}}

{{/*
Render volumeMounts for an artifactstore-backed object storage block (GCS credentials and file PVC).
*/}}
{{- define "control-plane.objectStorage.volumeMounts" -}}
{{- $storage := .storage | default dict -}}
{{- $gcs := $storage.gcs | default dict -}}
{{- $gcsSecrets := (.secrets | default dict).gcs | default dict -}}
{{- $gcsMountPath := $gcs.mountPath | default .defaultGCSMountPath -}}
{{- if and (eq $storage.provider "gcs") $gcsSecrets.name }}
- name: {{ .gcsVolumeName }}
  mountPath: {{ $gcsMountPath | quote }}
  readOnly: true
{{- end }}
{{- if eq $storage.provider "file" }}
- name: {{ .fileVolumeName }}
  mountPath: {{ .fileMountPath | quote }}
{{- if .fileReadOnly }}
  readOnly: true
{{- end }}
{{- end }}
{{- end -}}

{{/*
Render volumes for an artifactstore-backed object storage block (GCS credentials and file PVC).
*/}}
{{- define "control-plane.objectStorage.volumes" -}}
{{- $storage := .storage | default dict -}}
{{- $file := $storage.file | default dict -}}
{{- $gcsSecrets := (.secrets | default dict).gcs | default dict -}}
{{- $gcsSecretKey := $gcsSecrets.key | default "serviceAccountJson" -}}
{{- if and (eq $storage.provider "gcs") $gcsSecrets.name }}
- name: {{ .gcsVolumeName }}
  secret:
    secretName: {{ $gcsSecrets.name | quote }}
    items:
      - key: {{ $gcsSecretKey | quote }}
        path: {{ $gcsSecretKey | quote }}
{{- end }}
{{- if eq $storage.provider "file" }}
- name: {{ .fileVolumeName }}
  persistentVolumeClaim:
    claimName: {{ $file.existingClaim | quote }}
{{- end }}
{{- end -}}
