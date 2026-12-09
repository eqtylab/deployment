# Integrity Service

A Helm chart for deploying the Integrity Service on Kubernetes.

## Description

The Integrity Service provides verifiable credentials, data lineage tracking, and statement registry capabilities for the Guardian Platform.

Key capabilities:

- **Verifiable Credentials**: Issue and verify W3C-compliant credentials
- **Data Lineage**: Track provenance and transformation history of data assets
- **Statement Registry**: Store and retrieve signed integrity statements
- **Blob Storage Integration**: Azure Blob Storage, AWS S3, and Google Cloud Storage support for artifact persistence

## Configuration Model

Integrity Service uses runtime configuration injected via environment variables. Application configuration is provided through Helm values and injected into the container at startup.

The container also receives a `SERVICE_VERSION` environment variable, auto-populated from `Chart.Version`. It is reported by the health endpoint and as `info.version` in the OpenAPI document served at `/api-docs/openapi.json`, and is not user-configurable.

This allows:

- A single immutable container image across environments
- Configuration changes without rebuilding images
- Clear separation of infrastructure and application settings
- Automatic configuration inheritance from umbrella chart globals

## Prerequisites

- Kubernetes 1.29+
- Helm 3.20+
- PostgreSQL database (provided by umbrella chart or external)
- Azure Blob Storage, AWS S3, or Google Cloud Storage account (with container/bucket created)
- Ingress controller (the examples use the HAProxy Kubernetes Ingress Controller)
- TLS certificates (manual or via cert-manager)

## Deployment

When deployed via the `guardian-platform` umbrella chart, Integrity Service automatically inherits configuration from global values with no additional configuration required.

### Quick Start

Minimum configuration required in your umbrella chart values:

**AWS S3:**

```yaml
integrity-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/integrityService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/integrityService"
            pathType: "Prefix"
    tls:
      - secretName: "integrity-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    integrityAppBlobStoreType: "aws_s3"
    integrityAppBlobStoreAwsRegion: "us-east-1"
    integrityAppBlobStoreAwsBucket: "your-integrity-store-bucket"
    integrityAppBlobStoreAwsFolder: "your-integrity-store-folder"
```

**Azure Blob Storage:**

```yaml
integrity-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/integrityService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/integrityService"
            pathType: "Prefix"
    tls:
      - secretName: "integrity-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    integrityAppBlobStoreType: "azure_blob"
    integrityAppBlobStoreAccount: "your-storage-account"
    integrityAppBlobStoreContainer: "your-integrity-store-container"
```

**Google Cloud Storage:**

```yaml
integrity-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/integrityService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/integrityService"
            pathType: "Prefix"
    tls:
      - secretName: "integrity-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    integrityAppBlobStoreType: "gcs"
    integrityAppBlobStoreGcsBucket: "your-integrity-store-bucket"
    integrityAppBlobStoreGcsFolder: "your-integrity-store-folder"
```

### Required Configuration

Beyond what is auto-configured, these values **must** be explicitly set:

**Azure Blob Storage:**

- `config.integrityAppBlobStoreType` - Set to `"azure_blob"`
- `config.integrityAppBlobStoreAccount` - Azure storage account name (e.g., `your-storage-account`)
- `config.integrityAppBlobStoreContainer` - Azure blob container name (e.g., `your-integrity-store-container`)

**AWS S3:**

- `config.integrityAppBlobStoreType` - Set to `"aws_s3"`
- `config.integrityAppBlobStoreAwsRegion` - AWS region (e.g., `us-east-1`)
- `config.integrityAppBlobStoreAwsBucket` - S3 bucket name (e.g., `your-integrity-store-bucket`)
- `config.integrityAppBlobStoreAwsFolder` - S3 folder/prefix (e.g., `your-integrity-store-folder`)

**Google Cloud Storage:**

- `config.integrityAppBlobStoreType` - Set to `"gcs"`
- `config.integrityAppBlobStoreGcsBucket` - GCS bucket name (e.g., `your-integrity-store-bucket`)
- `config.integrityAppBlobStoreGcsFolder` - GCS folder/prefix (e.g., `your-integrity-store-folder`)

**What gets auto-configured:**

From global values:

- Database connection (host, port, credentials from `global.postgresql.*` and `global.secrets.database`)
- Storage credentials (from `global.secrets.storage.aws_s3`, `global.secrets.storage.azure_blob`, or `global.secrets.storage.gcs`)
- Auth Service URL (generated as `http://{Release.Name}-auth-service:8080`)
- Environment type (from `global.environmentType`)
- Image pull policy (from `global.imagePullPolicy`)
- Image pull secrets (from `global.secrets.imageRegistry.secretName`, then `global.imagePullSecrets`)
- Public service URL (from `global.domain`)

Generated defaults:

- Database host defaults to `{Release.Name}-postgresql` (co-deployed PostgreSQL)
- Integrity Service URL defaults to `https://{global.domain}/integrityService`

## Values

### Global Parameters (Umbrella Chart)

When deployed via the umbrella chart, these global values are automatically used. The chart's own `global.secrets` defaults match the umbrella's Secret names; a Secret reference whose local and global names are both empty fails the render.

| Key                                          | Type   | Description                                                                        |
| -------------------------------------------- | ------ | ---------------------------------------------------------------------------------- |
| global.domain                                | string | Base domain for all services                                                       |
| global.environmentType                       | string | Environment type (development/staging/production)                                  |
| global.imagePullPolicy                       | string | Default image pull policy for every container                                      |
| global.imagePullSecrets                      | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty           |
| global.postgresql.host                       | string | PostgreSQL host (defaults to {Release.Name}-postgresql)                            |
| global.postgresql.port                       | int    | PostgreSQL port (defaults to 5432)                                                 |
| global.postgresql.database                   | string | PostgreSQL database name                                                           |
| global.postgresql.username                   | string | PostgreSQL username                                                                |
| global.secrets.database.secretName           | string | Name of database credentials secret (standalone default `platform-database`)       |
| global.secrets.imageRegistry.secretName      | string | Name of image pull secret                                                          |
| global.secrets.storage.azure_blob.secretName | string | Azure Blob credentials secret name (standalone default `platform-azure-blob`)      |
| global.secrets.storage.aws_s3.secretName     | string | AWS S3 credentials secret name (standalone default `platform-aws-s3`)              |
| global.secrets.storage.gcs.secretName        | string | GCS credentials secret name (standalone default `platform-gcs`)                    |
| global.secrets.relay.secretName              | string | Relay secret Secret name (standalone default `platform-relay`, key `relay-secret`) |

### Chart-Specific Parameters

| Key              | Type   | Default                               | Description                                                                                                           |
| ---------------- | ------ | ------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| enabled          | bool   | `true`                                | Enable this subchart (umbrella chart only)                                                                            |
| replicaCount     | int    | `2`                                   | Number of replicas to deploy                                                                                          |
| image.repository | string | `"ghcr.io/eqtylab/integrity-service"` | Container image repository                                                                                            |
| image.pullPolicy | string | `""`                                  | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                           |
| image.tag        | string | `""`                                  | Overrides the image tag (default is chart appVersion)                                                                 |
| image.digest     | string | `""`                                  | Immutable sha256 digest; takes precedence over image.tag                                                              |
| imagePullSecrets | list   | `[]`                                  | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty |

### Service Account

| Key                        | Type   | Default | Description                                                                  |
| -------------------------- | ------ | ------- | ---------------------------------------------------------------------------- |
| serviceAccount.create      | bool   | `false` | Specifies whether a service account should be created                        |
| serviceAccount.automount   | bool   | `true`  | Automatically mount the ServiceAccount's API credentials                     |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account                                    |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if serviceAccount.create is true) |

### Security

| Key                                      | Type   | Default | Description                          |
| ---------------------------------------- | ------ | ------- | ------------------------------------ |
| podAnnotations                           | object | `{}`    | Annotations to add to pods           |
| podLabels                                | object | `{}`    | Labels to add to pods                |
| podSecurityContext.runAsNonRoot          | bool   | `true`  | Run the pod as a non-root user       |
| securityContext.runAsNonRoot             | bool   | `true`  | Run the container as a non-root user |
| securityContext.allowPrivilegeEscalation | bool   | `false` | Prevent privilege escalation         |
| securityContext.readOnlyRootFilesystem   | bool   | `true`  | Read-only root filesystem            |
| securityContext.capabilities.drop        | list   | `[ALL]` | Drop all capabilities                |

### Service

| Key             | Type   | Default       | Description                                    |
| --------------- | ------ | ------------- | ---------------------------------------------- |
| service.enabled | bool   | `true`        | Create a Service resource                      |
| service.type    | string | `"ClusterIP"` | Kubernetes service type                        |
| service.port    | int    | `3050`        | Service port exposed by the Kubernetes Service |

### Ingress

| Key                 | Type   | Default                                                                                        | Description                                                                                                               |
| ------------------- | ------ | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| ingress.enabled     | bool   | `false`                                                                                        | Enable ingress                                                                                                            |
| ingress.className   | string | `""`                                                                                           | Ingress class name                                                                                                        |
| ingress.annotations | object | `{}`                                                                                           | Ingress annotations; a `haproxy.org/request-set-header` must not name `X-Relay-Secret`, which the HAProxy controller sets |
| ingress.hosts       | list   | `[{"host":"guardian.example.com","paths":[{"path":"/integrityService","pathType":"Prefix"}]}]` | Ingress hosts configuration                                                                                               |
| ingress.tls         | list   | `[]`                                                                                           | Ingress TLS configuration                                                                                                 |

### Resources

| Key                                           | Type   | Default | Description                          |
| --------------------------------------------- | ------ | ------- | ------------------------------------ |
| resources                                     | object | `{}`    | CPU/Memory resource requests/limits  |
| autoscaling.enabled                           | bool   | `false` | Enable horizontal pod autoscaling    |
| autoscaling.minReplicas                       | int    | `1`     | Minimum number of replicas           |
| autoscaling.maxReplicas                       | int    | `100`   | Maximum number of replicas           |
| autoscaling.targetCPUUtilizationPercentage    | int    | `80`    | Target CPU utilization percentage    |
| autoscaling.targetMemoryUtilizationPercentage | int    | `80`    | Target memory utilization percentage |

> **Note:** Resources are empty by default. For production, set appropriate requests and limits (recommended: cpu 100m-500m, memory 256Mi-512Mi).

### High Availability

| Key                                | Type | Default | Description                                                                                                                             |
| ---------------------------------- | ---- | ------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| podDisruptionBudget.enabled        | bool | `true`  | Enable Pod Disruption Budget                                                                                                            |
| podDisruptionBudget.minAvailable   | int  | `1`     | Minimum available pods during disruptions (only rendered when replicaCount, or autoscaling.minReplicas with autoscaling on, is above 1) |
| podDisruptionBudget.maxUnavailable | int  | `1`     | Maximum unavailable pods during disruptions (only rendered otherwise)                                                                   |

### Node Scheduling

| Key            | Type   | Default | Description                       |
| -------------- | ------ | ------- | --------------------------------- |
| nodeSelector   | object | `{}`    | Node labels for pod assignment    |
| tolerations    | list   | `[]`    | Tolerations for pod assignment    |
| affinity       | object | `{}`    | Affinity rules for pod assignment |
| initContainers | list   | `[]`    | Init containers to add to the pod |

### Health Checks

| Key                                | Type   | Default        | Description                   |
| ---------------------------------- | ------ | -------------- | ----------------------------- |
| startupProbe.httpGet.path          | string | `"/health/v1"` | Startup probe HTTP path       |
| startupProbe.httpGet.port          | string | `"http"`       | Startup probe port            |
| startupProbe.periodSeconds         | int    | `10`           | Startup probe period          |
| startupProbe.failureThreshold      | int    | `30`           | Startup failure threshold     |
| livenessProbe.httpGet.path         | string | `"/health/v1"` | Liveness probe HTTP path      |
| livenessProbe.httpGet.port         | string | `"http"`       | Liveness probe port           |
| livenessProbe.initialDelaySeconds  | int    | `10`           | Liveness probe initial delay  |
| livenessProbe.periodSeconds        | int    | `10`           | Liveness probe period         |
| livenessProbe.failureThreshold     | int    | `3`            | Liveness failure threshold    |
| readinessProbe.httpGet.path        | string | `"/health/v1"` | Readiness probe HTTP path     |
| readinessProbe.httpGet.port        | string | `"http"`       | Readiness probe port          |
| readinessProbe.initialDelaySeconds | int    | `5`            | Readiness probe initial delay |
| readinessProbe.periodSeconds       | int    | `5`            | Readiness probe period        |
| readinessProbe.failureThreshold    | int    | `2`            | Readiness failure threshold   |

### Persistence

| Key                                 | Type   | Default             | Description                                                                    |
| ----------------------------------- | ------ | ------------------- | ------------------------------------------------------------------------------ |
| persistence.enabled                 | bool   | `false`             | Mount an existing PVC for integrity data (**must be set** when using local_fs) |
| persistence.integrity.mountPath     | string | `"/data/integrity"` | Container mount path for integrity data                                        |
| persistence.integrity.existingClaim | string | `""`                | Name of an existing PVC (**must be set** when persistence.enabled is true)     |

Persistence is only needed for `config.integrityAppBlobStoreType: local_fs`; the cloud blob
stores do not write to the pod's disk. For a single-replica local store, set
`config.integrityAppBlobStoreLocalPath` to `persistence.integrity.mountPath`, enable
persistence, and supply `persistence.integrity.existingClaim`. The claim must exist before
installation, and RWO storage is not a shared multi-replica backend.

### Database Configuration

| Key                                        | Type   | Default                | Description                                                                                                                         |
| ------------------------------------------ | ------ | ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| externalDatabase.host                      | string | `""`                   | Database host (auto-configured from global.postgresql.host or generated as {Release.Name}-postgresql)                               |
| externalDatabase.port                      | string | `""`                   | Database port (auto-configured from global.postgresql.port; defaults to `5432` when empty)                                          |
| externalDatabase.name                      | string | `"IntegrityServiceDB"` | Database name                                                                                                                       |
| externalDatabase.user                      | string | `""`                   | Database user (auto-configured from global.postgresql.username, default "postgres")                                                 |
| externalDatabase.password                  | string | `""`                   | Database password (auto-configured from global.secrets.database)                                                                    |
| externalDatabase.sslMode                   | string | `""`                   | SSL mode (auto-configured from global.postgresql.sslMode, defaults to "disable"). Options: disable, require, verify-ca, verify-full |
| externalDatabase.passwordSecretKeyRef.name | string | `""`                   | Secret name (auto-configured from global.secrets.database.secretName)                                                               |
| externalDatabase.passwordSecretKeyRef.key  | string | `""`                   | Secret key for password (defaults to "password")                                                                                    |

### Secret Configuration

All secret references support global fallbacks when deployed via umbrella chart.

When the umbrella chart creates the platform Secrets (`global.secrets.create`), the pod's `checksum/platform-secrets` annotation hashes the `global.secrets` entries this chart reads, so changing any of their values rolls Integrity Service. See [Rotating Secrets](../guardian-platform/README.md#rotating-secrets).

#### Storage Secrets

AWS S3 (only used when integrityAppBlobStoreType is "aws_s3"):

| Key                         | Type   | Description                                                                 |
| --------------------------- | ------ | --------------------------------------------------------------------------- |
| secrets.storage.aws_s3.name | string | Secret name (auto-configured from global.secrets.storage.aws_s3.secretName) |

Azure Blob Storage (only used when integrityAppBlobStoreType is "azure_blob"):

| Key                             | Type   | Description                                                                     |
| ------------------------------- | ------ | ------------------------------------------------------------------------------- |
| secrets.storage.azure_blob.name | string | Secret name (auto-configured from global.secrets.storage.azure_blob.secretName) |

Google Cloud Storage (only used when integrityAppBlobStoreType is "gcs"):

| Key                      | Type   | Description                                                              |
| ------------------------ | ------ | ------------------------------------------------------------------------ |
| secrets.storage.gcs.name | string | Secret name (auto-configured from global.secrets.storage.gcs.secretName) |

#### Relay Secret

| Key                | Type   | Description                                                                                                                                                                                                   |
| ------------------ | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.relay.name | string | Secret holding the relay secret, read into `INTEGRITY_APP__auth__relay_secret` if it exists; without it, Auth Service checks each connection's address (auto-configured from global.secrets.relay.secretName) |

### Application Configuration

All config values support global fallbacks when deployed via umbrella chart.

#### Application Settings

| Key                        | Type   | Default               | Description                                                                                |
| -------------------------- | ------ | --------------------- | ------------------------------------------------------------------------------------------ |
| config.rustEnv             | string | `""`                  | Rust environment (auto-configured from global.environmentType)                             |
| config.integrityServiceUrl | string | `""`                  | Public URL for this service (auto-generated as `https://{global.domain}/integrityService`) |
| config.swaggerBasePath     | string | `"/integrityService"` | Base path for Swagger UI                                                                   |

#### Blob Storage Configuration

| Key                                            | Type   | Default | Description                                                                                                                                              |
| ---------------------------------------------- | ------ | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.integrityAppBlobStoreType               | string | `""`    | Storage provider (**must be set**; `aws_s3`, `azure_blob`, `gcs`, or `local_fs`)                                                                         |
| config.integrityAppBlobStoreLocalPath          | string | `""`    | Local filesystem path (**must be set** when using local_fs; requires persistence with an existing claim)                                                 |
| config.integrityAppBlobStoreAwsRegion          | string | `""`    | AWS region (**must be set** when using S3)                                                                                                               |
| config.integrityAppBlobStoreAwsBucket          | string | `""`    | AWS S3 bucket name (**must be set** when using S3)                                                                                                       |
| config.integrityAppBlobStoreAwsFolder          | string | `""`    | AWS S3 folder/prefix (**must be set** when using S3)                                                                                                     |
| config.integrityAppBlobStoreAwsAccessKeyId     | string | `""`    | AWS access key ID (auto-configured from global.secrets.storage.aws_s3)                                                                                   |
| config.integrityAppBlobStoreAwsSecretAccessKey | string | `""`    | AWS secret access key (auto-configured from global.secrets.storage.aws_s3)                                                                               |
| config.integrityAppBlobStoreAwsUseIamRole      | bool   | `false` | Use the IAM role credential chain (IRSA/instance profile) instead of static keys; omits the credential env vars and the platform-aws-s3 secret reference |
| config.integrityAppBlobStoreAccount            | string | `""`    | Azure storage account name (**must be set** when using Azure Blob)                                                                                       |
| config.integrityAppBlobStoreContainer          | string | `""`    | Azure blob container name (**must be set** when using Azure Blob)                                                                                        |
| config.integrityAppBlobStoreKey                | string | `""`    | Azure storage key (auto-configured from global.secrets.storage.azure_blob)                                                                               |
| config.integrityAppBlobStoreGcsBucket          | string | `""`    | GCS bucket name (**must be set** when using GCS)                                                                                                         |
| config.integrityAppBlobStoreGcsFolder          | string | `""`    | GCS folder/prefix (**must be set** when using GCS)                                                                                                       |

#### Logging Configuration

| Key                                                | Type   | Default  | Description                                               |
| -------------------------------------------------- | ------ | -------- | --------------------------------------------------------- |
| config.integrityAppLoggingLogLevelDefault          | string | `"warn"` | Default log level (trace/debug/info/warn/error)           |
| config.integrityAppLoggingLogLevelIntegrityService | string | `"info"` | Integrity Service log level (trace/debug/info/warn/error) |

#### Authentication Configuration

| Key                         | Type   | Default          | Description                                                                  |
| --------------------------- | ------ | ---------------- | ---------------------------------------------------------------------------- |
| config.integrityAppAuthType | string | `"auth_service"` | Authentication type                                                          |
| config.integrityAppAuthUrl  | string | `""`             | Auth Service URL (auto-generated as http://{Release.Name}-auth-service:8080) |

### Extra Environment Variables

| Key                   | Type   | Default | Description                                                                                                                                                            |
| --------------------- | ------ | ------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| extraEnvVars          | list   | `[]`    | Extra environment variables, set after the chart's own; for settings the chart has no value for, such as `RUST_LOG`, `BLOB_STORE_FETCH_CONCURRENCY_LIMIT` and `OTEL_*` |
| extraEnvVarsSecret    | string | `""`    | Secret whose keys become environment variables                                                                                                                         |
| extraEnvVarsConfigMap | string | `""`    | ConfigMap whose keys become environment variables                                                                                                                      |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level config values** - Explicitly set in `integrity-service.config.*`
2. **Global values** - Set in `global.*` (umbrella chart)
3. **Chart defaults** - Default values from `values.yaml`

## Azure Blob Storage Configuration

### Required Azure Setup

1. **Create an Azure Storage Account**
2. **Create a Blob Container** for integrity artifacts (e.g., `integrity-data`)
3. **Obtain account credentials** (account name, account key, connection string)

### Example Configuration

```yaml
integrity-service:
  config:
    integrityAppBlobStoreType: "azure_blob"
    integrityAppBlobStoreAccount: "your-storage-account"
    integrityAppBlobStoreContainer: "your-integrity-store-container"

secrets:
  storage:
    azure_blob:
      name: "platform-azure-blob"
```

### Secret Creation

```bash
kubectl create secret generic platform-azure-blob \
  --from-literal=account-key=YOUR_AZURE_STORAGE_ACCOUNT_KEY \
  --from-literal=connection-string="DefaultEndpointsProtocol=https;..." \
  --namespace guardian
```

## AWS S3 Configuration

### Required AWS Setup

1. **Create an S3 Bucket** for integrity artifacts (e.g., `integrity-data`)
2. **Create an IAM User or Role** with S3 access to the bucket
3. **Obtain credentials** (access key ID, secret access key)

### Example Configuration

```yaml
integrity-service:
  config:
    integrityAppBlobStoreType: "aws_s3"
    integrityAppBlobStoreAwsRegion: "us-east-1"
    integrityAppBlobStoreAwsBucket: "your-integrity-store-bucket"
    integrityAppBlobStoreAwsFolder: "your-integrity-store-folder"

secrets:
  storage:
    aws_s3:
      name: "platform-aws-s3"
```

### Secret Creation

```bash
kubectl create secret generic platform-aws-s3 \
  --from-literal=access-key-id=YOUR_AWS_ACCESS_KEY \
  --from-literal=secret-access-key=YOUR_AWS_SECRET_KEY \
  --namespace guardian
```

## Google Cloud Storage Configuration

### Required GCS Setup

1. **Create a GCS Bucket** for integrity artifacts (e.g., `integrity-data`)
2. **Create a Service Account** with Storage Object Admin access to the bucket
3. **Export a JSON key** for the service account

### Example Configuration

```yaml
integrity-service:
  config:
    integrityAppBlobStoreType: "gcs"
    integrityAppBlobStoreGcsBucket: "your-integrity-store-bucket"
    integrityAppBlobStoreGcsFolder: "your-integrity-store-folder"

secrets:
  storage:
    gcs:
      name: "platform-gcs"
```

### Secret Creation

```bash
kubectl create secret generic platform-gcs \
  --from-file=service-account-json=YOUR_SERVICE_ACCOUNT_KEY.json \
  --namespace guardian
```

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian` namespace. With another release name, a `nameOverride`, or a `fullnameOverride`, use the integrity-service Deployment that `kubectl get deployment -n <namespace>` lists.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-integrity-service -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=integrity-service
kubectl describe pod <pod-name> -n guardian
```

### Verifying Configuration

View key environment variables in the running pod:

```bash
kubectl exec -it deployment/guardian-platform-integrity-service -n guardian -- env | grep INTEGRITY_APP
```

View all environment variables:

```bash
kubectl exec -it deployment/guardian-platform-integrity-service -n guardian -- env | sort
```

Test health endpoint:

```bash
kubectl exec -it deployment/guardian-platform-integrity-service -n guardian -- curl -s localhost:3050/health/v1
```

### Common Issues

**Application not accessible**

- Verify ingress is enabled and configured correctly
- Check DNS points to your ingress controller
- Verify TLS certificates are valid
- Ensure `global.domain` matches your DNS configuration

**Database connection errors**

- Verify database host is correct (should be PostgreSQL service name)
- Check database credentials in secret
- Ensure database `IntegrityServiceDB` exists
- Verify network policies allow traffic between services

**Storage errors**

- Verify storage provider is explicitly set via `integrityAppBlobStoreType`
- Check storage credentials in secret
- For Azure: verify account name and container exist, container name must be set explicitly
- For AWS: verify bucket exists, region and bucket name must be set explicitly
- For GCS: verify bucket exists, service account JSON key is mounted correctly
- Ensure service has network access to storage

**Authentication fails**

- Verify Auth Service is running and accessible
- Check `integrityAppAuthUrl` points to correct service
- Ensure Auth Service URL is reachable from Integrity Service pods

**Configuration not applying**

- Remember: service-level config overrides global config
- Check for typos in global value paths
- Restart pods if configuration was updated: `kubectl rollout restart deployment/guardian-platform-integrity-service -n guardian`

## Health Endpoints

| Endpoint         | Description          |
| ---------------- | -------------------- |
| `GET /health/v1` | Overall health check |

### API Documentation

Swagger UI is available at:

```
https://{domain}/integrityService/swagger/index.html
```

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
