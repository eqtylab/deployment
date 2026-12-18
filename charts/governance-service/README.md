# Governance Service

A Helm chart for deploying the Governance Service on Kubernetes.

## Description

The Governance Service provides governance validation, analysis capabilities, and workflow processing for the Guardian Platform. It includes REST API endpoints for governance operations and a background worker service for processing governance workflows.

Key capabilities:

- **Governance Workflows**: Validation, analysis, and processing of governance policies
- **Storage Integration**: Multi-provider support for GCS, Azure Blob, and AWS S3
- **Worker Service**: Background processing with service account authentication
- **Multi-Provider Auth**: Backend support for Auth0, Microsoft Entra ID, and Keycloak identity providers

## Configuration Model

Governance Service uses runtime configuration injected via environment variables. Application configuration is provided through Helm values and injected into the container at startup.

The container also receives a `SERVICE_VERSION` environment variable, auto-populated from `Chart.Version`. It is reported by the health endpoints and as `info.version` in the Swagger document served at `/swagger/doc.json`, and is not user-configurable.

This allows:

- A single immutable container image across environments
- Configuration changes without rebuilding images
- Clear separation of infrastructure and application settings
- Automatic configuration inheritance from umbrella chart globals

## Prerequisites

- Kubernetes 1.29+
- Helm 3.20+
- PostgreSQL database (provided by umbrella chart or external)
- Storage provider (GCS, Azure Blob Storage, or AWS S3)
- Authentication provider (Auth0, Entra ID, or Keycloak)
- Ingress controller (the examples use the HAProxy Kubernetes Ingress Controller)
- TLS certificates (manual or via cert-manager)

## Deployment

When deployed via the `guardian-platform` umbrella chart, Governance Service automatically inherits configuration from global values with no additional configuration required.

### Quick Start

Minimum configuration required in your umbrella chart values:

**Auth0:**

```yaml
global:
  secrets:
    auth:
      provider: "auth0"

governance-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/governanceService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/governanceService"
            pathType: "Prefix"
    tls:
      - secretName: "governance-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    auth0Domain: "your-tenant.us.auth0.com"

    # Storage Configuration - GCS
    storageProvider: "gcs"
    gcsBucketName: "your-governance-artifacts-bucket"

    # Storage Configuration - Azure Blob (uncomment to use instead)
    # storageProvider: "azure_blob"
    # azureStorageAccountName: "your-storage-account"
    # azureStorageContainerName: "your-governance-artifacts-container"

    # Storage Configuration - AWS S3 (uncomment to use instead)
    # storageProvider: "aws_s3"
    # awsS3Region: "us-east-1"
    # awsS3BucketName: "your-governance-artifacts-bucket"
```

**Microsoft Entra ID:**

```yaml
global:
  secrets:
    auth:
      provider: "entra"

governance-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/governanceService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/governanceService"
            pathType: "Prefix"
    tls:
      - secretName: "governance-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    entraTenantId: "your-tenant-id"

    # Storage Configuration - GCS
    storageProvider: "gcs"
    gcsBucketName: "your-governance-artifacts-bucket"

    # Storage Configuration - Azure Blob (uncomment to use instead)
    # storageProvider: "azure_blob"
    # azureStorageAccountName: "your-storage-account"
    # azureStorageContainerName: "your-governance-artifacts-container"

    # Storage Configuration - AWS S3 (uncomment to use instead)
    # storageProvider: "aws_s3"
    # awsS3Region: "us-east-1"
    # awsS3BucketName: "your-governance-artifacts-bucket"
```

**Keycloak:**

```yaml
global:
  secrets:
    auth:
      provider: "keycloak"

governance-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/governanceService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/governanceService"
            pathType: "Prefix"
    tls:
      - secretName: "governance-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    keycloakUrl: "https://keycloak.yourcompany.com"
    keycloakRealm: "guardian"

    # Storage Configuration - GCS
    storageProvider: "gcs"
    gcsBucketName: "your-governance-artifacts-bucket"

    # Storage Configuration - Azure Blob (uncomment to use instead)
    # storageProvider: "azure_blob"
    # azureStorageAccountName: "your-storage-account"
    # azureStorageContainerName: "your-governance-artifacts-container"

    # Storage Configuration - AWS S3 (uncomment to use instead)
    # storageProvider: "aws_s3"
    # awsS3Region: "us-east-1"
    # awsS3BucketName: "your-governance-artifacts-bucket"
```

### Required Configuration

Beyond what is auto-configured, these values **must** be explicitly set:

**Storage (exactly one provider must be configured):**

- `config.storageProvider` - Storage provider type (`aws_s3`, `azure_blob`, or `gcs`)
- AWS S3: `config.awsS3Region` - AWS region, `config.awsS3BucketName` - S3 bucket name
- Azure Blob: `config.azureStorageAccountName` - Storage account name, `config.azureStorageContainerName` - Azure container name
- GCS: `config.gcsBucketName` - GCS bucket name

**Auth0:**

- `config.auth0Domain` - Auth0 tenant domain (e.g., `yourcompany.auth0.com`)
- Client ID and secret are auto-configured from the `global.secrets.auth.auth0` secret

**Microsoft Entra ID:**

- `config.entraTenantId` - Microsoft Entra ID tenant ID (can also be auto-configured from `global.secrets.auth.entra` secret)
- Client ID and secret are auto-configured from the `global.secrets.auth.entra` secret

**Keycloak:**

- `config.keycloakUrl` - Keycloak server URL (e.g., `https://keycloak.yourcompany.com`)
- `config.keycloakRealm` - Keycloak realm name (e.g., `guardian`)
- Service account client ID and secret are auto-configured from the `global.secrets.auth.keycloak` secret

Only one authentication provider should be configured at a time, set via `global.secrets.auth.provider` in the umbrella chart.

**What gets auto-configured:**

From global values:

- Database connection (host, port, credentials from `global.postgresql.*` and `global.secrets.database`)
- Auth provider configuration (from `global.secrets.auth.provider`)
- Storage credentials (from `global.secrets.storage.*`)
- Auth Service credentials for worker authentication (from `global.secrets.authService`)
- Environment type (from `global.environmentType`)
- Image pull policy (from `global.imagePullPolicy`)
- Image pull secrets (from `global.secrets.imageRegistry.secretName`, then `global.imagePullSecrets`)

Generated defaults:

- Database host defaults to `{Release.Name}-postgresql` (co-deployed PostgreSQL)
- Integration service URLs use internal cluster DNS (e.g., `http://{Release.Name}-integrity-service:3050`)
- Public API base path defaults to `https://{global.domain}/governanceService` (when ingress is enabled)

## Values

### Global Parameters (Umbrella Chart)

When deployed via the umbrella chart, these global values are automatically used. The chart's own `global.secrets` defaults match the umbrella's Secret names; a Secret reference whose local and global names are both empty fails the render.

| Key                                          | Type   | Description                                                                        |
| -------------------------------------------- | ------ | ---------------------------------------------------------------------------------- |
| global.domain                                | string | Base domain for all services                                                       |
| global.environmentType                       | string | Environment type (development/staging/production)                                  |
| global.imagePullPolicy                       | string | Default image pull policy for every container                                      |
| global.imagePullSecrets                      | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty           |
| global.postgresql.host                       | string | PostgreSQL host                                                                    |
| global.postgresql.port                       | int    | PostgreSQL port                                                                    |
| global.postgresql.database                   | string | PostgreSQL database name                                                           |
| global.postgresql.username                   | string | PostgreSQL username                                                                |
| global.secrets.database.secretName           | string | Name of database credentials secret (standalone default `platform-database`)       |
| global.secrets.auth.provider                 | string | Auth provider (auth0, entra, or keycloak)                                          |
| global.secrets.auth.auth0.secretName         | string | Auth0 credentials secret name (standalone default `platform-auth0`)                |
| global.secrets.auth.entra.secretName         | string | Entra ID credentials secret name (standalone default `platform-entra`)             |
| global.secrets.auth.keycloak.secretName      | string | Keycloak credentials secret name (standalone default `platform-keycloak`)          |
| global.secrets.storage.gcs.secretName        | string | GCS credentials secret name (standalone default `platform-gcs`)                    |
| global.secrets.storage.azure_blob.secretName | string | Azure Blob credentials secret name (standalone default `platform-azure-blob`)      |
| global.secrets.storage.aws_s3.secretName     | string | AWS S3 credentials secret name (standalone default `platform-aws-s3`)              |
| global.secrets.authService.secretName        | string | Auth Service API key secret name (standalone default `platform-auth-service`)      |
| global.secrets.skillScanner.secretName       | string | Skill Scanner token secret name (standalone default `platform-skill-scanner`)      |
| global.secrets.skillScanner.keys.token       | string | Key of the Skill Scanner token (default `token`)                                   |
| global.secrets.virusTotal.secretName         | string | VirusTotal API key secret name (standalone default `platform-virustotal`)          |
| global.secrets.virusTotal.keys.apiKey        | string | Key of the VirusTotal API key (default `api-key`)                                  |
| global.secrets.imageRegistry.secretName      | string | Image registry credentials secret name                                             |
| global.secrets.relay.secretName              | string | Relay secret Secret name (standalone default `platform-relay`, key `relay-secret`) |

### Chart-Specific Parameters

| Key              | Type   | Default                                | Description                                                                                                           |
| ---------------- | ------ | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| enabled          | bool   | `true`                                 | Enable this subchart (umbrella chart only)                                                                            |
| replicaCount     | int    | `2`                                    | Number of replicas to deploy                                                                                          |
| image.repository | string | `"ghcr.io/eqtylab/governance-service"` | Container image repository                                                                                            |
| image.pullPolicy | string | `""`                                   | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                           |
| image.tag        | string | `""`                                   | Overrides the image tag (default is chart appVersion)                                                                 |
| image.digest     | string | `""`                                   | Immutable sha256 digest; takes precedence over image.tag                                                              |
| imagePullSecrets | list   | `[]`                                   | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty |
| command          | list   | `["./governance-service"]`             | Container entrypoint command                                                                                          |
| args             | list   | `[]`                                   | Container arguments (-debug-config, -help, etc.)                                                                      |

### Service Account

| Key                        | Type   | Default | Description                                              |
| -------------------------- | ------ | ------- | -------------------------------------------------------- |
| serviceAccount.create      | bool   | `false` | Specifies whether a service account should be created    |
| serviceAccount.automount   | bool   | `true`  | Automatically mount the ServiceAccount's API credentials |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account                |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if not set)   |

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

| Key             | Type   | Default       | Description               |
| --------------- | ------ | ------------- | ------------------------- |
| service.enabled | bool   | `true`        | Create a Service resource |
| service.type    | string | `"ClusterIP"` | Kubernetes service type   |
| service.port    | int    | `10001`       | Service port              |

### Ingress

| Key                 | Type   | Default                                                                                         | Description                                                                                                               |
| ------------------- | ------ | ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| ingress.enabled     | bool   | `false`                                                                                         | Enable ingress                                                                                                            |
| ingress.className   | string | `""`                                                                                            | Ingress class name                                                                                                        |
| ingress.annotations | object | `{}`                                                                                            | Ingress annotations; a `haproxy.org/request-set-header` must not name `X-Relay-Secret`, which the HAProxy controller sets |
| ingress.hosts       | list   | `[{"host":"guardian.example.com","paths":[{"path":"/governanceService","pathType":"Prefix"}]}]` | Ingress hosts configuration                                                                                               |
| ingress.tls         | list   | `[]`                                                                                            | Ingress TLS configuration                                                                                                 |

### Resources

| Key                                           | Type   | Default | Description                          |
| --------------------------------------------- | ------ | ------- | ------------------------------------ |
| resources                                     | object | `{}`    | CPU/Memory resource requests/limits  |
| autoscaling.enabled                           | bool   | `false` | Enable horizontal pod autoscaling    |
| autoscaling.minReplicas                       | int    | `1`     | Minimum number of replicas           |
| autoscaling.maxReplicas                       | int    | `100`   | Maximum number of replicas           |
| autoscaling.targetCPUUtilizationPercentage    | int    | `80`    | Target CPU utilization percentage    |
| autoscaling.targetMemoryUtilizationPercentage | int    | `80`    | Target memory utilization percentage |

> **Note:** Resources are empty by default. For production, set appropriate requests and limits (recommended: cpu 250m-500m, memory 256Mi-512Mi).

### High Availability

| Key                                | Type | Default | Description                                                                                                                             |
| ---------------------------------- | ---- | ------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| podDisruptionBudget.enabled        | bool | `true`  | Enable Pod Disruption Budget                                                                                                            |
| podDisruptionBudget.minAvailable   | int  | `1`     | Minimum available pods during disruptions (only rendered when replicaCount, or autoscaling.minReplicas with autoscaling on, is above 1) |
| podDisruptionBudget.maxUnavailable | int  | `1`     | Maximum unavailable pods during disruptions (only rendered otherwise)                                                                   |

### Node Scheduling

| Key            | Type   | Default | Description                                              |
| -------------- | ------ | ------- | -------------------------------------------------------- |
| nodeSelector   | object | `{}`    | Node labels for pod assignment                           |
| tolerations    | list   | `[]`    | Tolerations for pod assignment                           |
| hostAliases    | list   | `[]`    | Optional pod host aliases (local qualification DNS only) |
| affinity       | object | `{}`    | Affinity rules for pod assignment                        |
| initContainers | list   | `[]`    | Init containers to add to the pod                        |

### Health Checks

| Key                                | Type   | Default           | Description                   |
| ---------------------------------- | ------ | ----------------- | ----------------------------- |
| startupProbe.httpGet.path          | string | `"/health/ready"` | Startup probe HTTP path       |
| startupProbe.httpGet.port          | string | `"http"`          | Startup probe port            |
| startupProbe.periodSeconds         | int    | `10`              | Startup probe period          |
| startupProbe.failureThreshold      | int    | `30`              | Startup failure threshold     |
| livenessProbe.httpGet.path         | string | `"/health"`       | Liveness probe HTTP path      |
| livenessProbe.httpGet.port         | string | `"http"`          | Liveness probe port           |
| livenessProbe.initialDelaySeconds  | int    | `10`              | Liveness probe initial delay  |
| livenessProbe.periodSeconds        | int    | `10`              | Liveness probe period         |
| livenessProbe.failureThreshold     | int    | `3`               | Liveness failure threshold    |
| readinessProbe.httpGet.path        | string | `"/health/ready"` | Readiness probe HTTP path     |
| readinessProbe.httpGet.port        | string | `"http"`          | Readiness probe port          |
| readinessProbe.initialDelaySeconds | int    | `5`               | Readiness probe initial delay |
| readinessProbe.periodSeconds       | int    | `5`               | Readiness probe period        |
| readinessProbe.failureThreshold    | int    | `2`               | Readiness failure threshold   |

### Database Configuration

| Key                                        | Type   | Default             | Description                                                                                                                         |
| ------------------------------------------ | ------ | ------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| externalDatabase.host                      | string | `""`                | Database host (auto-generated as {Release.Name}-postgresql)                                                                         |
| externalDatabase.port                      | string | `""`                | Database port (auto-configured from global.postgresql.port; defaults to `5432` when empty)                                          |
| externalDatabase.name                      | string | `""`                | Database name (auto-configured from global.postgresql.database, default "governance")                                               |
| externalDatabase.user                      | string | `""`                | Database user (auto-configured from global.postgresql.username, default "postgres")                                                 |
| externalDatabase.password                  | string | `""`                | Database password (auto-configured from global.secrets.database)                                                                    |
| externalDatabase.sslMode                   | string | `""`                | SSL mode (auto-configured from global.postgresql.sslMode, defaults to "disable"). Options: disable, require, verify-ca, verify-full |
| externalDatabase.passwordSecretKeyRef.name | string | `""`                | Secret name (auto-configured from global.secrets.database.secretName)                                                               |
| externalDatabase.passwordSecretKeyRef.key  | string | `""`                | Secret key name for password (auto-configured from global.secrets.database.keys.password, default "password")                       |
| externalDatabase.pool.maxOpenConns         | int    | `null`              | Per-pod database pool max open connections (`DB_MAX_OPEN_CONNS`); `null` leaves the Governance Service default `16`                 |
| externalDatabase.pool.maxIdleConns         | int    | `null`              | Per-pod database pool max idle connections (`DB_MAX_IDLE_CONNS`); `null` leaves `min(8, maxOpenConns)`                              |
| migrations.runAtStartup                    | bool   | `true`              | Run database migrations automatically at startup                                                                                    |
| migrations.path                            | string | `"/app/migrations"` | Path to migration files within the container                                                                                        |

Each replica holds at most `externalDatabase.pool.maxOpenConns` (`DB_MAX_OPEN_CONNS`) connections in its database pool, 16 by default. Governance Service and Auth Service share one Postgres database, so budget their combined connections across replicas and rollout surge (`replicaCount`, or `autoscaling.maxReplicas` with autoscaling on, plus surge) within Postgres `max_connections` less reserved connections. To tune the pool limits, set `externalDatabase.pool.maxOpenConns` and (optionally) `externalDatabase.pool.maxIdleConns`. Governance Service images that do not read these variables ignore both settings.

### Secret Configuration

All secret references support global fallbacks when deployed via umbrella chart.

When the umbrella chart creates the platform Secrets (`global.secrets.create`), the pod's `checksum/platform-secrets` annotation hashes the `global.secrets` entries this chart reads, so changing any of their values rolls Governance Service. See [Rotating Secrets](../guardian-platform/README.md#rotating-secrets).

#### Auth0 Secret (only used when auth provider is Auth0)

| Key                     | Type   | Description                                                             |
| ----------------------- | ------ | ----------------------------------------------------------------------- |
| secrets.auth.auth0.name | string | Secret name (auto-configured from global.secrets.auth.auth0.secretName) |

#### Entra ID Secret (only used when auth provider is Entra ID)

| Key                     | Type   | Description                                                             |
| ----------------------- | ------ | ----------------------------------------------------------------------- |
| secrets.auth.entra.name | string | Secret name (auto-configured from global.secrets.auth.entra.secretName) |

#### Keycloak Secret (only used when auth provider is Keycloak)

| Key                        | Type   | Description                                                                |
| -------------------------- | ------ | -------------------------------------------------------------------------- |
| secrets.auth.keycloak.name | string | Secret name (auto-configured from global.secrets.auth.keycloak.secretName) |

#### Storage Secrets

**AWS S3 (only used when storage provider is aws_s3):**

| Key                         | Type   | Description                                                                 |
| --------------------------- | ------ | --------------------------------------------------------------------------- |
| secrets.storage.aws_s3.name | string | Secret name (auto-configured from global.secrets.storage.aws_s3.secretName) |

**Azure Blob Storage (only used when storage provider is azure_blob):**

| Key                             | Type   | Description                                                                     |
| ------------------------------- | ------ | ------------------------------------------------------------------------------- |
| secrets.storage.azure_blob.name | string | Secret name (auto-configured from global.secrets.storage.azure_blob.secretName) |

**Google Cloud Storage (only used when storage provider is gcs):**

| Key                      | Type   | Description                                                              |
| ------------------------ | ------ | ------------------------------------------------------------------------ |
| secrets.storage.gcs.name | string | Secret name (auto-configured from global.secrets.storage.gcs.secretName) |

#### Auth Service Secret

| Key                      | Type   | Description                                                              |
| ------------------------ | ------ | ------------------------------------------------------------------------ |
| secrets.authService.name | string | Secret name (auto-configured from global.secrets.authService.secretName) |

#### Relay Secret

| Key                | Type   | Description                                                                                                                                                                              |
| ------------------ | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.relay.name | string | Secret holding the relay secret, read into `RELAY_SECRET` if it exists; without it, Auth Service checks each connection's address (auto-configured from global.secrets.relay.secretName) |

### Application Configuration

All config values support global fallbacks when deployed via umbrella chart.

#### Application Settings

| Key                | Type   | Default     | Description                                                                                      |
| ------------------ | ------ | ----------- | ------------------------------------------------------------------------------------------------ |
| config.healthPath  | string | `"/health"` | Health check endpoint path                                                                       |
| config.environment | string | `""`        | Application environment (auto-configured from global.environmentType; empty when both are unset) |
| config.logLevel    | string | `"info"`    | Logging level (debug/info/warn/error)                                                            |
| config.logFormat   | string | `"json"`    | Log output format (json/text/console/pretty)                                                     |
| config.skipPaths   | string | `"/health"` | Paths to skip in logs (prefix match)                                                             |

#### HTTP Server Configuration

| Key                           | Type   | Default                | Description                                               |
| ----------------------------- | ------ | ---------------------- | --------------------------------------------------------- |
| config.server.readTimeout     | int    | `30`                   | Maximum time to read request (seconds)                    |
| config.server.writeTimeout    | int    | `30`                   | Maximum time to write response (seconds)                  |
| config.server.idleTimeout     | int    | `120`                  | Maximum idle time for connections (seconds)               |
| config.server.swaggerEnabled  | bool   | `true`                 | Enable Swagger documentation                              |
| config.server.swaggerBasePath | string | `"/governanceService"` | Swagger base path (only used when swaggerEnabled is true) |

#### Storage Configuration

| Key                    | Type   | Default | Description                                             |
| ---------------------- | ------ | ------- | ------------------------------------------------------- |
| config.storageProvider | string | `""`    | Storage provider (aws_s3/azure_blob/gcs) - **REQUIRED** |

**AWS S3 (only used when storageProvider is "aws_s3"):**

| Key                         | Type   | Default | Description                                                                                                                                              |
| --------------------------- | ------ | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.awsS3Region          | string | `""`    | AWS region (**REQUIRED**)                                                                                                                                |
| config.awsS3BucketName      | string | `""`    | AWS S3 bucket name (**REQUIRED**)                                                                                                                        |
| config.awsS3AccessKeyId     | string | `""`    | AWS access key ID (auto-configured from global.secrets.storage.aws_s3)                                                                                   |
| config.awsS3SecretAccessKey | string | `""`    | AWS secret access key (auto-configured from global.secrets.storage.aws_s3)                                                                               |
| config.awsS3UseIamRole      | bool   | `false` | Use the IAM role credential chain (IRSA/instance profile) instead of static keys; omits the credential env vars and the platform-aws-s3 secret reference |

**Azure Blob Storage (only used when storageProvider is "azure_blob"):**

| Key                                 | Type   | Default | Description                                                                                                                                                    |
| ----------------------------------- | ------ | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.azureStorageAccountName      | string | `""`    | Azure storage account name (**must be set** when using Azure Blob)                                                                                             |
| config.azureStorageAccountKey       | string | `""`    | Azure storage account key (auto-configured from global.secrets.storage.azure_blob; the Secret key is optional)                                                 |
| config.azureStorageConnectionString | string | `""`    | Azure storage connection string, used instead of the account key when set (auto-configured from global.secrets.storage.azure_blob; the Secret key is optional) |
| config.azureStorageContainerName    | string | `""`    | Azure container name (**REQUIRED**)                                                                                                                            |
| config.azureUseManagedIdentity      | bool   | `false` | Use Azure managed identity for authentication                                                                                                                  |

**Google Cloud Storage (only used when storageProvider is "gcs"):**

| Key                  | Type   | Default | Description                    |
| -------------------- | ------ | ------- | ------------------------------ |
| config.gcsBucketName | string | `""`    | GCS bucket name (**REQUIRED**) |

**Local HTTPS artifact endpoint CA (optional, any storage provider):**

| Key                          | Type   | Default    | Description                                                                         |
| ---------------------------- | ------ | ---------- | ----------------------------------------------------------------------------------- |
| localStorageCA.configMapName | string | `""`       | ConfigMap holding a public PEM CA for a local HTTPS artifact endpoint (never a key) |
| localStorageCA.key           | string | `"ca.pem"` | ConfigMap key containing the PEM CA                                                 |

The CA is mounted read-only and exposed through `SSL_CERT_DIR`. The image keeps
its own `SSL_CERT_FILE` public bundle and Go loads both, so public CAs stay
trusted; the local CA is additive.

#### Authentication Provider Configuration

| Key                 | Type   | Default | Description                                                                              |
| ------------------- | ------ | ------- | ---------------------------------------------------------------------------------------- |
| config.authProvider | string | `""`    | Auth provider (auth0/entra/keycloak) - auto-configured from global.secrets.auth.provider |

#### Auth0 Configuration (only used when auth provider is Auth0)

| Key                       | Type   | Default | Description                                                          |
| ------------------------- | ------ | ------- | -------------------------------------------------------------------- |
| config.auth0Domain        | string | `""`    | Auth0 tenant domain (**must be set**)                                |
| config.auth0ClientId      | string | `""`    | Auth0 client ID (auto-configured from global.secrets.auth.auth0)     |
| config.auth0ClientSecret  | string | `""`    | Auth0 client secret (auto-configured from global.secrets.auth.auth0) |
| config.auth0SyncAtStartup | bool   | `true`  | Sync Auth0 users at application startup                              |
| config.auth0SyncPageSize  | int    | `100`   | Number of users to sync per page                                     |

#### Microsoft Entra ID Configuration (only used when auth provider is Entra ID)

| Key                      | Type   | Default | Description                                                                   |
| ------------------------ | ------ | ------- | ----------------------------------------------------------------------------- |
| config.entraTenantId     | string | `""`    | Microsoft Entra ID tenant ID (auto-configured from global.secrets.auth.entra) |
| config.entraClientId     | string | `""`    | Entra client ID (auto-configured from global.secrets.auth.entra)              |
| config.entraClientSecret | string | `""`    | Entra client secret (auto-configured from global.secrets.auth.entra)          |

#### Keycloak Configuration (only used when auth provider is Keycloak)

| Key                         | Type   | Default | Description                                                                                |
| --------------------------- | ------ | ------- | ------------------------------------------------------------------------------------------ |
| config.keycloakUrl          | string | `""`    | Keycloak server URL (**must be set**, e.g., "https://keycloak.example.com")                |
| config.keycloakRealm        | string | `""`    | Keycloak realm name (**must be set**, e.g., "guardian")                                    |
| config.keycloakClientId     | string | `""`    | Keycloak service account client ID (auto-configured from global.secrets.auth.keycloak)     |
| config.keycloakClientSecret | string | `""`    | Keycloak service account client secret (auto-configured from global.secrets.auth.keycloak) |

#### Integration URLs

| Key                        | Type   | Default | Description                                                                                                  |
| -------------------------- | ------ | ------- | ------------------------------------------------------------------------------------------------------------ |
| config.integrityServiceUrl | string | `""`    | Integrity Service URL (auto-generated as http://{Release.Name}-integrity-service:3050)                       |
| config.authServiceUrl      | string | `""`    | Auth Service URL (auto-generated as http://{Release.Name}-auth-service:8080)                                 |
| config.pdfgenServiceUrl    | string | `""`    | PDF Generation Service URL (auto-generated as http://{Release.Name}-eqty-pdfgen:8080)                        |
| config.controlPlaneUrl     | string | `""`    | Control Plane URL for agent assessments and certifications (e.g., http://{Release.Name}-control-plane:10010) |

#### Skill Scanner

With `config.skillScanner.enabled`, the chart sets `SKILL_SCANNER_URL` and mounts the bearer token at `SKILL_SCANNER_TOKEN_FILE`, and Governance Service runs its skill scan worker. Without them no worker runs. In the umbrella chart it must equal `eqty-skill-scanner.enabled`; see [eqty-skill-scanner/README.md](../eqty-skill-scanner/README.md).

| Key                         | Type   | Default | Description                                                                         |
| --------------------------- | ------ | ------- | ----------------------------------------------------------------------------------- |
| config.skillScanner.enabled | bool   | `false` | Call Skill Scanner (`true` in the umbrella chart)                                   |
| config.skillScanner.url     | string | `""`    | Skill Scanner URL (auto-generated as http://{Release.Name}-eqty-skill-scanner:8080) |
| secrets.skillScanner.name   | string | `""`    | Token Secret name (auto-configured from global.secrets.skillScanner.secretName)     |

#### VirusTotal

With `config.virusTotal.enabled`, the chart mounts the VirusTotal API key read-only at `VIRUSTOTAL_API_KEY_FILE`, and Governance Service runs its advisory VirusTotal worker. Without it no worker runs. The worker sends file hashes to VirusTotal and uploads files VirusTotal doesn't already know, only from skills whose publisher allowed scanner uploads. VirusTotal shares submitted files with its partners. Governance Service re-reads the key when the Secret changes, so rotating it needs no restart.

The worker needs outbound HTTPS to `www.virustotal.com`; leave it off in air-gapped installs. Requires Integrity Service and Governance Service from a Guardian Platform release later than v1.3.0; an older Integrity Service rejects VirusTotal's scans, and those scans are never retried.

| Key                       | Type   | Default | Description                                                                     |
| ------------------------- | ------ | ------- | ------------------------------------------------------------------------------- |
| config.virusTotal.enabled | bool   | `false` | Mount the API key and set `VIRUSTOTAL_API_KEY_FILE`                             |
| secrets.virusTotal.name   | string | `""`    | API key Secret name (auto-configured from global.secrets.virusTotal.secretName) |

#### Worker Service Account Configuration

The governance-service background worker authenticates against the auth-service using an API key. This configuration controls how the worker identifies itself and connects to the auth-service.

| Key                                             | Type   | Default               | Description                                                            |
| ----------------------------------------------- | ------ | --------------------- | ---------------------------------------------------------------------- |
| config.serviceAccount.enabled                   | bool   | `true`                | Enable service account authentication for the background worker        |
| config.serviceAccount.authServiceUrl            | string | `""`                  | Not read by any template; the worker uses `config.authServiceUrl`      |
| config.serviceAccount.authServiceApiKey         | string | `""`                  | Auth-service API key (auto-configured from global.secrets.authService) |
| config.serviceAccount.serviceName               | string | `"governance-worker"` | Not read by any template; has no effect                                |
| config.serviceAccount.existingSecret            | string | `""`                  | Override secret name (falls back to secrets.authService)               |
| config.serviceAccount.existingSecretKeys.apiKey | string | `"api-secret"`        | Key within the secret containing the auth-service API key              |

### Extra Environment Variables

| Key                   | Type   | Default | Description                                                                                                                                                   |
| --------------------- | ------ | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| extraEnvVars          | list   | `[]`    | Extra environment variables, set after the chart's own; for settings the chart has no value for, such as `AUTH_CACHE_TTL`, `AUTH_CLIENT_TIMEOUT` and `OTEL_*` |
| extraEnvVarsSecret    | string | `""`    | Secret whose keys become environment variables                                                                                                                |
| extraEnvVarsConfigMap | string | `""`    | ConfigMap whose keys become environment variables                                                                                                             |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level config values** - Explicitly set in `governance-service.config.*`
2. **Global values** - Set in `global.*` (umbrella chart)
3. **Chart defaults** - Default values from `values.yaml`

## Storage Provider Configuration

### Google Cloud Storage

```yaml
global:
  secrets:
    storage:
      gcs:
        secretName: "platform-gcs"

governance-service:
  config:
    storageProvider: "gcs" # Explicitly set storage provider
    gcsBucketName: "your-governance-artifacts-bucket" # Must be set
```

### Azure Blob Storage

```yaml
global:
  secrets:
    storage:
      azure_blob:
        secretName: "platform-azure-blob"

governance-service:
  config:
    storageProvider: "azure_blob" # Explicitly set storage provider
    azureStorageAccountName: "your-storage-account" # Must be set
    azureStorageContainerName: "your-governance-artifacts-container" # Must be set
```

### AWS S3

```yaml
global:
  secrets:
    storage:
      aws_s3:
        secretName: "platform-aws-s3"

governance-service:
  config:
    storageProvider: "aws_s3" # Explicitly set storage provider
    awsS3Region: "us-east-1" # Must be set
    awsS3BucketName: "your-governance-artifacts-bucket" # Must be set
```

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian` namespace. With another release name, a `nameOverride`, or a `fullnameOverride`, use the governance-service Deployment that `kubectl get deployment -n <namespace>` lists.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-governance-service -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=governance-service
kubectl describe pod <pod-name> -n guardian
```

### Verifying Configuration

View key environment variables in the running pod:

```bash
kubectl exec -it deployment/guardian-platform-governance-service -n guardian -- env | grep -E 'STORAGE|AUTH|ENTRA|KEYCLOAK|DATABASE|DB_'
```

View all environment variables:

```bash
kubectl exec -it deployment/guardian-platform-governance-service -n guardian -- env | sort
```

Test health endpoint (liveness):

```bash
kubectl exec -it deployment/guardian-platform-governance-service -n guardian -- curl localhost:10001/health
```

Test readiness endpoint:

```bash
kubectl exec -it deployment/guardian-platform-governance-service -n guardian -- curl localhost:10001/health/ready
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
- Ensure database `governance` exists
- Verify migrations completed successfully: check logs for migration output
- Check network policies allow traffic between services

**Storage errors**

- Verify storage provider is explicitly set via `config.storageProvider`
- Check storage credentials in secret
- For GCS: verify service account JSON is valid and bucket exists
- For Azure: verify account name, key/connection string, and container exist
- For AWS: verify access keys are valid, bucket exists, and region is correct
- Ensure service has network access to storage provider

**Authentication fails**

- Verify auth provider matches `global.secrets.auth.provider`
- For Auth0: check domain, client ID, and client secret are correct
- For Entra: check tenant ID, client ID, and client secret are correct
- For Keycloak: check URL, realm, client ID, and client secret are correct
- Ensure Auth Service is running and accessible
- Check worker credentials are properly configured

**Worker authentication failures**

- Check Auth Service secret exists (`secrets.authService.name`)
- Verify service account is configured in Auth Service
- Ensure Auth Service API key is valid
- Check `config.authServiceUrl` is accessible

**Configuration not applying**

- Remember: service-level config overrides global config
- Check for typos in global value paths
- Restart pods if configuration was updated: `kubectl rollout restart deployment/guardian-platform-governance-service -n guardian`
- Use `-debug-config` or `-debug-config-only` args to see loaded configuration

## Health Endpoints

| Endpoint            | Description                                        |
| ------------------- | -------------------------------------------------- |
| `GET /health`       | Overall health check (used by livenessProbe)       |
| `GET /health/ready` | Readiness check (used by readiness/startup probes) |
| `GET /health/auth`  | Identity provider health check                     |

### API Documentation

When `config.server.swaggerEnabled` is `true` (default), Swagger UI is available at:

```
https://{domain}/governanceService/swagger/index.html
```

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
