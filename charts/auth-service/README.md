# Auth Service

A Helm chart for deploying the Auth Service on Kubernetes.

## Description

The Auth Service provides centralized authentication, authorization, and identity management for the Guardian Platform. It acts as the security gateway for all platform services, handling user authentication, RBAC permissions, and service-to-service authentication.

Key capabilities:

- **Identity Provider Integration**: Native support for Auth0, Microsoft Entra ID, and Keycloak
- **RBAC Authorization**: Fine-grained permission management with caching
- **Service Accounts**: Machine-to-machine authentication for platform workers
- **DID Key Management**: Integration with AWS KMS, Azure Key Vault, or GCP KMS for credential signing
- **Token Exchange**: Keycloak and Entra token exchange support for federated authentication

## Configuration Model

Auth Service uses runtime configuration injected via environment variables. Application configuration is provided through Helm values and injected into the container at startup.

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
- Authentication provider (Auth0, Entra ID, or Keycloak)
- Key management provider: AWS KMS, Azure Key Vault, or GCP KMS (for DID key signing)
- Ingress controller (the examples use the HAProxy Kubernetes Ingress Controller)
- TLS certificates (manual or via cert-manager)

## Deployment

When deployed via the `guardian-platform` umbrella chart, Auth Service automatically inherits configuration from global values with no additional configuration required.

### Quick Start

Minimum configuration required in your umbrella chart values:

**Auth0:**

```yaml
auth-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/authService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/authService"
            pathType: "Prefix"
    tls:
      - secretName: "auth-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    idp:
      provider: "auth0"
      issuer: "https://your-tenant.us.auth0.com/"
      auth0:
        domain: "your-tenant.us.auth0.com"
        managementAudience: "https://your-tenant.us.auth0.com/api/v2/"
        apiIdentifier: "https://guardian.yourcompany.com"
    # Key Management Configuration (for DID keys)
    keyManagement:
      provider: "azure_key_vault"
      azure_key_vault:
        vaultUrl: "https://your-vault.vault.azure.net/"
        tenantId: "your-azure-tenant-id"
    # Service Account Configuration
    serviceAccounts:
      guardianWorker:
        audience: "https://guardian.yourcompany.com"
```

**Microsoft Entra ID:**

```yaml
auth-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/authService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/authService"
            pathType: "Prefix"
    tls:
      - secretName: "auth-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    idp:
      provider: "entra"
      issuer: "https://login.microsoftonline.com/your-tenant-id/v2.0"
      entra:
        tenantId: "your-tenant-id"
        defaultRoles: "user"
    tokenExchange:
      enabled: true
      keyId: "auth-service-prod-001"
    # Key Management Configuration (for DID keys)
    keyManagement:
      provider: "azure_key_vault"
      azure_key_vault:
        vaultUrl: "https://your-vault.vault.azure.net/"
        tenantId: "your-azure-tenant-id"
```

**Keycloak:**

```yaml
auth-service:
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
      haproxy.org/path-rewrite: '^/authService/?(.*) /\1'
    hosts:
      - host: "guardian.yourcompany.com"
        paths:
          - path: "/authService"
            pathType: "Prefix"
    tls:
      - secretName: "auth-service-tls"
        hosts:
          - "guardian.yourcompany.com"
  config:
    idp:
      provider: "keycloak"
      issuer: "https://keycloak.yourcompany.com/realms/guardian"
      keycloak:
        realm: "guardian"
        adminUrl: "https://keycloak.yourcompany.com"
        clientId: "guardian-platform-frontend"
    # Key Management Configuration (for DID keys)
    keyManagement:
      provider: "azure_key_vault"
      azure_key_vault:
        vaultUrl: "https://your-vault.vault.azure.net/"
        tenantId: "your-azure-tenant-id"
    # Service Account Configuration
    serviceAccounts:
      guardianWorker:
        audience: "https://keycloak.yourcompany.com/realms/guardian"
    tokenExchange:
      enabled: true
      keyId: "auth-service-prod-001"
      accessTokenExpirySeconds: 3600
```

### Required Configuration

Beyond what is auto-configured, these values **must** be explicitly set:

**Auth0:**

- `config.idp.auth0.domain` - Auth0 tenant domain (e.g., `your-tenant.us.auth0.com`)
- `config.idp.auth0.managementAudience` - Management API audience, the URL of your Auth0 tenant's Management API (e.g., `https://your-tenant.us.auth0.com/api/v2/`)
- `config.idp.auth0.apiIdentifier` - API identifier, the logical identifier for your Guardian Platform API registered in Auth0 (e.g., `https://guardian.yourcompany.com`). This is distinct from `managementAudience`; it identifies _your_ API, not Auth0's Management API.

**Microsoft Entra ID:**

- `config.idp.entra.tenantId` - Microsoft Entra ID tenant ID
- `config.idp.issuer` - OIDC issuer URL (e.g., `https://login.microsoftonline.com/{tenant-id}/v2.0`)
- Client ID, client secret, Graph API client ID, and Graph API client secret are auto-configured from the `global.secrets.auth.entra` secret
- `config.idp.entra.defaultRoles` - Optional: comma-separated default roles for new users

**Keycloak:**

- `config.idp.keycloak.realm` - Realm name (e.g., `guardian`)
- `config.idp.keycloak.adminUrl` - Keycloak server URL (e.g., `https://keycloak.example.com`)
- `config.idp.keycloak.clientId` - Frontend SPA client ID (public, e.g., `guardian-platform-frontend`)
- `config.idp.issuer` - Recommended: OIDC issuer URL (e.g., `https://keycloak.example.com/realms/guardian`)

**Key Management (AWS KMS):**

- `config.keyManagement.aws_kms.region` - AWS region (e.g., `us-east-1`)
- Access Key ID and Secret Access Key are auto-configured from the `global.secrets.keyManagement.aws_kms` secret
- Or set `config.keyManagement.aws_kms.useIamRole: true` to use the IAM role credential chain (IRSA or instance profile) without static keys; for IRSA, annotate `serviceAccount` with `eks.amazonaws.com/role-arn`

**Key Management (Azure Key Vault):**

- `config.keyManagement.azure_key_vault.vaultUrl` - Vault URL (e.g., `https://your-vault.vault.azure.net/`)
- `config.keyManagement.azure_key_vault.tenantId` - Azure tenant ID
- Client ID and secret are auto-configured from the `global.secrets.keyManagement.azure_key_vault` secret

**Key Management (GCP KMS):**

- `config.keyManagement.gcp_kms.projectId` - GCP project ID
- `config.keyManagement.gcp_kms.locationId` - GCP location (e.g., `us-east1`)
- `config.keyManagement.gcp_kms.keyRingId` - KMS key ring ID (defaults to `eqtylab-did`)
- `config.keyManagement.gcp_kms.scheduledDestroyDays` - Key destroy schedule (defaults to `24`)
- Service account JSON is auto-configured from the `global.secrets.keyManagement.gcp_kms` secret (optional with Workload Identity)

**What gets auto-configured:**

From global values:

- Database connection (host, port, credentials from `global.postgresql.*` and `global.secrets.database`)
- Identity provider type and credentials (from `global.secrets.auth.provider` and provider-specific secrets)
- Security secrets - API and JWT keys (from `global.secrets.authService`)
- Key management credentials for DID signing (from `global.secrets.keyManagement`)
- Worker credentials (from `global.secrets.governanceWorker`)
- Environment type (from `global.environmentType`)
- Image pull policy (from `global.imagePullPolicy`)
- Image pull secrets (from `global.secrets.imageRegistry.secretName`, then `global.imagePullSecrets`)

Generated defaults:

- Database host defaults to `{Release.Name}-postgresql` (co-deployed PostgreSQL)
- Integration service URLs use internal cluster DNS (e.g., `http://{Release.Name}-integrity-service:3050`)

## Values

### Global Parameters (Umbrella Chart)

When deployed via the umbrella chart, these global values are automatically used.
The chart's own `global.secrets` defaults match the umbrella's Secret names; a
Secret reference whose local and global names are both empty fails the render.

| Key                                                     | Type   | Description                                                                             |
| ------------------------------------------------------- | ------ | --------------------------------------------------------------------------------------- |
| global.domain                                           | string | Base domain for all services                                                            |
| global.environmentType                                  | string | Environment type (development/staging/production)                                       |
| global.imagePullPolicy                                  | string | Default image pull policy for every container                                           |
| global.imagePullSecrets                                 | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty                |
| global.postgresql.host                                  | string | PostgreSQL host                                                                         |
| global.postgresql.port                                  | int    | PostgreSQL port                                                                         |
| global.postgresql.database                              | string | PostgreSQL database name                                                                |
| global.postgresql.username                              | string | PostgreSQL username                                                                     |
| global.secrets.database.secretName                      | string | Name of database credentials secret (standalone default `platform-database`)            |
| global.secrets.auth.provider                            | string | Auth provider (auth0, entra, or keycloak)                                               |
| global.secrets.auth.auth0.secretName                    | string | Auth0 credentials secret name (standalone default `platform-auth0`)                     |
| global.secrets.auth.entra.secretName                    | string | Entra ID credentials secret name (standalone default `platform-entra`)                  |
| global.secrets.auth.keycloak.secretName                 | string | Keycloak credentials secret name (standalone default `platform-keycloak`)               |
| global.secrets.authService.secretName                   | string | Auth Service security secrets name (standalone default `platform-auth-service`)         |
| global.secrets.keyManagement.provider                   | string | Key management provider (aws_kms, azure_key_vault, gcp_kms, or openbao)                 |
| global.secrets.keyManagement.aws_kms.secretName         | string | AWS KMS credentials secret name (standalone default `platform-aws-kms`)                 |
| global.secrets.keyManagement.azure_key_vault.secretName | string | Azure Key Vault credentials secret name (standalone default `platform-azure-key-vault`) |
| global.secrets.keyManagement.gcp_kms.secretName         | string | GCP KMS credentials secret name                                                         |
| global.secrets.governanceWorker.secretName              | string | Worker credentials secret name (standalone default `platform-governance-worker`)        |
| global.secrets.imageRegistry.secretName                 | string | Registry pull secret name                                                               |
| global.secrets.relay.secretName                         | string | Relay secret Secret name (standalone default `platform-relay`, key `relay-secret`)      |

### Chart-Specific Parameters

| Key              | Type   | Default                          | Description                                                                                                           |
| ---------------- | ------ | -------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| enabled          | bool   | `true`                           | Enable this subchart (umbrella chart only)                                                                            |
| replicaCount     | int    | `2`                              | Number of replicas to deploy                                                                                          |
| image.repository | string | `"ghcr.io/eqtylab/auth-service"` | Container image repository                                                                                            |
| image.pullPolicy | string | `""`                             | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                           |
| image.tag        | string | `""`                             | Overrides the image tag (default is chart appVersion)                                                                 |
| image.digest     | string | `""`                             | Immutable sha256 digest; takes precedence over image.tag                                                              |
| imagePullSecrets | list   | `[]`                             | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty |

### Service Account

| Key                        | Type   | Default | Description                                              |
| -------------------------- | ------ | ------- | -------------------------------------------------------- |
| serviceAccount.create      | bool   | `true`  | Specifies whether a service account should be created    |
| serviceAccount.automount   | bool   | `true`  | Automatically mount the ServiceAccount's API credentials |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account                |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if not set)   |

### Security

| Key                                      | Type   | Default | Description                    |
| ---------------------------------------- | ------ | ------- | ------------------------------ |
| podAnnotations                           | object | `{}`    | Annotations to add to pods     |
| podLabels                                | object | `{}`    | Labels to add to pods          |
| podSecurityContext.runAsNonRoot          | bool   | `true`  | Run container as non-root user |
| podSecurityContext.runAsUser             | int    | `1000`  | User ID to run container       |
| podSecurityContext.fsGroup               | int    | `1000`  | Filesystem group               |
| securityContext.allowPrivilegeEscalation | bool   | `false` | Prevent privilege escalation   |
| securityContext.capabilities.drop        | list   | `[ALL]` | Drop all capabilities          |
| securityContext.readOnlyRootFilesystem   | bool   | `true`  | Read-only root filesystem      |
| securityContext.runAsNonRoot             | bool   | `true`  | Run as non-root user           |
| securityContext.runAsUser                | int    | `1000`  | User ID to run container       |

### Service

| Key             | Type   | Default       | Description               |
| --------------- | ------ | ------------- | ------------------------- |
| service.enabled | bool   | `true`        | Create a Service resource |
| service.type    | string | `"ClusterIP"` | Kubernetes service type   |
| service.port    | int    | `8080`        | Service port              |

### Ingress

| Key                 | Type   | Default                                                                               | Description                                                                                                               |
| ------------------- | ------ | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| ingress.enabled     | bool   | `false`                                                                               | Enable ingress                                                                                                            |
| ingress.className   | string | `""`                                                                                  | Ingress class name                                                                                                        |
| ingress.annotations | object | `{}`                                                                                  | Ingress annotations; a `haproxy.org/request-set-header` must not name `X-Relay-Secret`, which the HAProxy controller sets |
| ingress.hosts       | list   | `[{"host":"auth.example.com","paths":[{"path":"/authService","pathType":"Prefix"}]}]` | Ingress hosts configuration                                                                                               |
| ingress.tls         | list   | `[]`                                                                                  | Ingress TLS configuration                                                                                                 |

### Resources

| Key                                           | Type   | Default | Description                          |
| --------------------------------------------- | ------ | ------- | ------------------------------------ |
| resources.limits.cpu                          | string | `500m`  | CPU limit                            |
| resources.limits.memory                       | string | `512Mi` | Memory limit                         |
| resources.requests.cpu                        | string | `100m`  | CPU request                          |
| resources.requests.memory                     | string | `128Mi` | Memory request                       |
| autoscaling.enabled                           | bool   | `false` | Enable horizontal pod autoscaling    |
| autoscaling.minReplicas                       | int    | `2`     | Minimum number of replicas           |
| autoscaling.maxReplicas                       | int    | `10`    | Maximum number of replicas           |
| autoscaling.targetCPUUtilizationPercentage    | int    | `80`    | Target CPU utilization percentage    |
| autoscaling.targetMemoryUtilizationPercentage | int    | `80`    | Target memory utilization percentage |

### High Availability

| Key                                | Type | Default | Description                                                                                                                             |
| ---------------------------------- | ---- | ------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| podDisruptionBudget.enabled        | bool | `true`  | Enable Pod Disruption Budget                                                                                                            |
| podDisruptionBudget.minAvailable   | int  | `1`     | Minimum available pods during disruptions (only rendered when replicaCount, or autoscaling.minReplicas with autoscaling on, is above 1) |
| podDisruptionBudget.maxUnavailable | int  | `1`     | Maximum unavailable pods during disruptions (only rendered otherwise)                                                                   |

### Node Scheduling

| Key            | Type   | Default           | Description                                              |
| -------------- | ------ | ----------------- | -------------------------------------------------------- |
| nodeSelector   | object | `{}`              | Node labels for pod assignment                           |
| tolerations    | list   | `[]`              | Tolerations for pod assignment                           |
| hostAliases    | list   | `[]`              | Optional pod host aliases (local qualification DNS only) |
| affinity       | object | Pod anti-affinity | Affinity rules (default spreads across nodes)            |
| initContainers | list   | `[]`              | Init containers to add to the pod                        |

### Dependency Wait

The `wait-deps` init container waits for PostgreSQL and, unless disabled, the
Governance Service.

| Key                                | Type   | Default | Description                                                                   |
| ---------------------------------- | ------ | ------- | ----------------------------------------------------------------------------- |
| waitDeps.governanceService.enabled | bool   | `true`  | Wait for the Governance Service; set false when it is not deployed            |
| waitDeps.governanceService.host    | string | `""`    | Governance Service host (auto-generated: `{Release.Name}-governance-service`) |
| waitDeps.governanceService.port    | int    | `10001` | Governance Service port                                                       |

### Health Checks

| Key                                | Type   | Default           | Description                   |
| ---------------------------------- | ------ | ----------------- | ----------------------------- |
| startupProbe.httpGet.path          | string | `"/health/ready"` | Startup probe HTTP path       |
| startupProbe.httpGet.port          | string | `"http"`          | Startup probe port            |
| startupProbe.periodSeconds         | int    | `10`              | Startup probe period          |
| startupProbe.failureThreshold      | int    | `30`              | Startup failure threshold     |
| livenessProbe.httpGet.path         | string | `"/health"`       | Liveness probe HTTP path      |
| livenessProbe.httpGet.port         | string | `"http"`          | Liveness probe port           |
| livenessProbe.initialDelaySeconds  | int    | `30`              | Liveness probe initial delay  |
| livenessProbe.periodSeconds        | int    | `10`              | Liveness probe period         |
| livenessProbe.timeoutSeconds       | int    | `5`               | Liveness probe timeout        |
| livenessProbe.failureThreshold     | int    | `3`               | Liveness failure threshold    |
| livenessProbe.successThreshold     | int    | `1`               | Liveness success threshold    |
| readinessProbe.httpGet.path        | string | `"/health/ready"` | Readiness probe HTTP path     |
| readinessProbe.httpGet.port        | string | `"http"`          | Readiness probe port          |
| readinessProbe.initialDelaySeconds | int    | `10`              | Readiness probe initial delay |
| readinessProbe.periodSeconds       | int    | `5`               | Readiness probe period        |
| readinessProbe.timeoutSeconds      | int    | `3`               | Readiness probe timeout       |
| readinessProbe.failureThreshold    | int    | `3`               | Readiness failure threshold   |
| readinessProbe.successThreshold    | int    | `1`               | Readiness success threshold   |

### Database Configuration

| Key                                        | Type   | Default                      | Description                                                                                                                         |
| ------------------------------------------ | ------ | ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| externalDatabase.host                      | string | `""`                         | Database host (auto-configured from global.postgresql.host or generated as {Release.Name}-postgresql)                               |
| externalDatabase.port                      | string | `""`                         | Database port (auto-configured from global.postgresql.port; defaults to `5432` when empty)                                          |
| externalDatabase.name                      | string | `""`                         | Database name (auto-configured from global.postgresql.database, default "governance")                                               |
| externalDatabase.user                      | string | `""`                         | Database user (auto-configured from global.postgresql.username, default "postgres")                                                 |
| externalDatabase.password                  | string | `""`                         | Database password (auto-configured from global.secrets.database)                                                                    |
| externalDatabase.sslMode                   | string | `""`                         | SSL mode (auto-configured from global.postgresql.sslMode, defaults to "disable"). Options: disable, require, verify-ca, verify-full |
| externalDatabase.passwordSecretKeyRef.name | string | `""`                         | Secret name containing database password                                                                                            |
| externalDatabase.passwordSecretKeyRef.key  | string | `""`                         | Secret key name for password                                                                                                        |
| externalDatabase.pool.maxOpenConns         | int    | `null`                       | Per-pod database pool max open connections (`DB_MAX_OPEN_CONNS`); `null` leaves the Auth Service default `16`                       |
| externalDatabase.pool.maxIdleConns         | int    | `null`                       | Per-pod database pool max idle connections (`DB_MAX_IDLE_CONNS`); `null` leaves `min(8, maxOpenConns)`                              |
| migrations.runAtStartup                    | bool   | `true`                       | Run database migrations automatically at startup                                                                                    |
| migrations.path                            | string | `"/pkg/database/migrations"` | Path to migration files                                                                                                             |

Each replica holds at most `externalDatabase.pool.maxOpenConns` (`DB_MAX_OPEN_CONNS`) connections in its database pool, 16 by default. Auth Service and Governance Service share one Postgres database, so budget their combined connections across replicas and rollout surge (`replicaCount`, or `autoscaling.maxReplicas` with autoscaling on, plus surge) within Postgres `max_connections` less reserved connections. To tune the pool limits, set `externalDatabase.pool.maxOpenConns` and (optionally) `externalDatabase.pool.maxIdleConns`. Auth Service images that do not read these variables ignore both settings.

### Secret Configuration

All secret references support global fallbacks when deployed via umbrella chart.

When the umbrella chart creates the platform Secrets (`global.secrets.create`), the pod's `checksum/platform-secrets` annotation hashes the `global.secrets` entries this chart reads, so changing any of their values rolls Auth Service. See [Rotating Secrets](../guardian-platform/README.md#rotating-secrets).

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

#### Auth Service Secret

| Key                      | Type   | Description                                                              |
| ------------------------ | ------ | ------------------------------------------------------------------------ |
| secrets.authService.name | string | Secret name (auto-configured from global.secrets.authService.secretName) |

#### Key Management Secrets

| Key                                        | Type   | Description                                                                                                                             |
| ------------------------------------------ | ------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.keyManagement.aws_kms.name         | string | Secret name (auto-configured from global.secrets.keyManagement.aws_kms.secretName)                                                      |
| secrets.keyManagement.azure_key_vault.name | string | Secret name (auto-configured from global.secrets.keyManagement.azure_key_vault.secretName)                                              |
| secrets.keyManagement.openbao.name         | string | Operator-managed OpenBao token Secret (openbao + token_file only; auto-configured from global.secrets.keyManagement.openbao.secretName) |
| secrets.keyManagement.gcp_kms.name         | string | Secret name (auto-configured from global.secrets.keyManagement.gcp_kms.secretName)                                                      |

#### Governance Worker Secret

| Key                           | Type   | Description                                                                   |
| ----------------------------- | ------ | ----------------------------------------------------------------------------- |
| secrets.governanceWorker.name | string | Secret name (auto-configured from global.secrets.governanceWorker.secretName) |

#### Relay Secret

| Key                | Type   | Description                                                                                                                                                                              |
| ------------------ | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.relay.name | string | Secret holding the relay secret, read into `RELAY_SECRET` if it exists; without it, Auth Service checks each connection's address (auto-configured from global.secrets.relay.secretName) |

### Application Configuration

#### Server Settings

| Key                           | Type   | Default          | Description                                                                                      |
| ----------------------------- | ------ | ---------------- | ------------------------------------------------------------------------------------------------ |
| config.server.port            | int    | `8080`           | Server port                                                                                      |
| config.server.host            | string | `"0.0.0.0"`      | Server host                                                                                      |
| config.server.authServiceUrl  | string | `""`             | Internal URL for self-reference (auto-generated: `http://{fullname}:{service.port}/api/v1/auth`) |
| config.server.environment     | string | `""`             | Environment (auto-configured from global.environmentType)                                        |
| config.server.swaggerEnabled  | bool   | `true`           | Enable Swagger documentation                                                                     |
| config.server.swaggerBasePath | string | `"/authService"` | Swagger base path (only used when swaggerEnabled is true)                                        |

#### Auth Service Secrets

| Key              | Type   | Default | Description                                                          |
| ---------------- | ------ | ------- | -------------------------------------------------------------------- |
| config.apiSecret | string | `""`    | API secret (auto-configured from global.secrets.authService)         |
| config.jwtSecret | string | `""`    | JWT signing secret (auto-configured from global.secrets.authService) |

#### Logging Configuration

| Key                      | Type   | Default     | Description                           |
| ------------------------ | ------ | ----------- | ------------------------------------- |
| config.logging.level     | string | `"info"`    | Log level (debug/info/warn/error)     |
| config.logging.format    | string | `"json"`    | Log format (json/text/console/pretty) |
| config.logging.skipPaths | string | `"/health"` | Paths to skip in logs (prefix match)  |

#### CORS Configuration

| Key                 | Type   | Default | Description                              |
| ------------------- | ------ | ------- | ---------------------------------------- |
| config.cors.enabled | bool   | `false` | Enable CORS (usually handled by ingress) |
| config.cors.origins | string | `"*"`   | Allowed origins                          |

#### Client Address

| Key                      | Type   | Default | Description                                                                                                                                                                                                                                                                                                                    |
| ------------------------ | ------ | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| config.trustedProxyCIDRs | string | `""`    | Comma-separated CIDRs or addresses of an ingress that can't send the relay secret; Auth Service reads `X-Forwarded-For` past them. List only addresses no other workload can have: a range covering a pod network shared with agents lets any pod name any client. With `--set`, escape each comma (`\,`) or use a values file |

#### Identity Provider Configuration

| Key                               | Type   | Default | Description                                                                                                                                      |
| --------------------------------- | ------ | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| config.idp.provider               | string | `""`    | IDP type: auth0, entra, or keycloak; other values fail the render (auto-configured from global.secrets.auth.provider; REQUIRED when it is unset) |
| config.idp.issuer                 | string | `""`    | OIDC issuer URL                                                                                                                                  |
| config.idp.skipIssuerVerification | bool   | `false` | Skip issuer verification (dev only)                                                                                                              |

**Auth0 Configuration (only used when provider is "auth0"):**

| Key                                     | Type   | Default                              | Description                                                                   |
| --------------------------------------- | ------ | ------------------------------------ | ----------------------------------------------------------------------------- |
| config.idp.auth0.domain                 | string | `""`                                 | Auth0 tenant domain (**must be set**)                                         |
| config.idp.auth0.managementAudience     | string | `""`                                 | Management API audience (**must be set**)                                     |
| config.idp.auth0.apiIdentifier          | string | `""`                                 | API identifier (**must be set**)                                              |
| config.idp.auth0.defaultConnection      | string | `"Username-Password-Authentication"` | Default connection                                                            |
| config.idp.auth0.defaultRoles           | list   | `["user"]`                           | Default roles for new users                                                   |
| config.idp.auth0.clientId               | string | `""`                                 | Auth0 client ID (auto-configured from global.secrets.auth.auth0)              |
| config.idp.auth0.clientSecret           | string | `""`                                 | Auth0 client secret (auto-configured from global.secrets.auth.auth0)          |
| config.idp.auth0.managementClientId     | string | `""`                                 | Management API client ID (auto-configured from global.secrets.auth.auth0)     |
| config.idp.auth0.managementClientSecret | string | `""`                                 | Management API client secret (auto-configured from global.secrets.auth.auth0) |

**Entra ID Configuration (only used when provider is "entra"):**

| Key                                | Type   | Default | Description                                                              |
| ---------------------------------- | ------ | ------- | ------------------------------------------------------------------------ |
| config.idp.entra.tenantId          | string | `""`    | Microsoft Entra ID tenant ID (**must be set**)                           |
| config.idp.entra.clientId          | string | `""`    | OIDC client ID (auto-configured from global.secrets.auth.entra)          |
| config.idp.entra.clientSecret      | string | `""`    | OIDC client secret (auto-configured from global.secrets.auth.entra)      |
| config.idp.entra.graphClientId     | string | `""`    | Graph API client ID (auto-configured from global.secrets.auth.entra)     |
| config.idp.entra.graphClientSecret | string | `""`    | Graph API client secret (auto-configured from global.secrets.auth.entra) |
| config.idp.entra.defaultRoles      | string | `""`    | Comma-separated default roles for new users (optional)                   |

**Keycloak Configuration (only used when provider is "keycloak"):**

| Key                                            | Type   | Default | Description                                                                                                           |
| ---------------------------------------------- | ------ | ------- | --------------------------------------------------------------------------------------------------------------------- |
| config.idp.keycloak.realm                      | string | `""`    | Realm name (**must be set**, e.g., "guardian")                                                                        |
| config.idp.keycloak.adminUrl                   | string | `""`    | Admin URL for user management and invites (e.g., "https://keycloak.example.com")                                      |
| config.idp.keycloak.clientId                   | string | `""`    | Frontend SPA client ID (**must be set**, public client used for user-facing auth, e.g., "guardian-platform-frontend") |
| config.idp.keycloak.serviceAccountClientId     | string | `""`    | Service account client ID (auto-configured from global.secrets.auth.keycloak)                                         |
| config.idp.keycloak.serviceAccountClientSecret | string | `""`    | Service account client secret (auto-configured from global.secrets.auth.keycloak)                                     |

#### Key Management Configuration

| Key                                                      | Type   | Default        | Description                                                                                                                                                                                          |
| -------------------------------------------------------- | ------ | -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.keyManagement.provider                            | string | `""`           | Provider (`"aws_kms"`, `"azure_key_vault"`, `"gcp_kms"`, or `"openbao"`; other values fail the render) (auto-configured from global.secrets.keyManagement.provider)                                  |
| config.keyManagement.cacheTTLMinutes                     | int    | `15`           | DID key cache TTL in minutes                                                                                                                                                                         |
| config.keyManagement.aws_kms.region                      | string | `""`           | AWS KMS region                                                                                                                                                                                       |
| config.keyManagement.aws_kms.endpoint                    | string | `""`           | AWS KMS endpoint (optional, for custom endpoints like LocalStack)                                                                                                                                    |
| config.keyManagement.aws_kms.aliasPrefix                 | string | `""`           | AWS KMS alias prefix (defaults to `alias/eqtylab/did`)                                                                                                                                               |
| config.keyManagement.aws_kms.accessKeyId                 | string | `""`           | AWS access key ID (secret - auto-configured from global.secrets.keyManagement.aws_kms)                                                                                                               |
| config.keyManagement.aws_kms.secretAccessKey             | string | `""`           | AWS secret access key (secret - auto-configured from global.secrets.keyManagement.aws_kms)                                                                                                           |
| config.keyManagement.aws_kms.sessionToken                | string | `""`           | AWS session token (secret, optional - auto-configured from global.secrets.keyManagement.aws_kms; with `global.secrets.create: false`, mapped from the Secret's session-token key when present)       |
| config.keyManagement.aws_kms.useIamRole                  | bool   | `false`        | Use the IAM role credential chain (IRSA/instance profile) instead of static keys; omits the credential env vars and the AWS KMS Secret reference                                                     |
| config.keyManagement.aws_kms.deletionWindowDays          | int    | `7`            | AWS KMS deletion window in days                                                                                                                                                                      |
| config.keyManagement.aws_kms.keyPolicyPrincipalArn       | string | `""`           | IAM user or role ARN granted use of new DID keys (optional, derived from the running credentials; set for a role with a path, or when STS is unreachable)                                            |
| config.keyManagement.azure_key_vault.vaultUrl            | string | `""`           | Azure Key Vault URL (auto-configured from global.secrets.keyManagement.azure_key_vault: values.vaultUrl with `global.secrets.create: true`, otherwise the Secret's vault-url key)                    |
| config.keyManagement.azure_key_vault.tenantId            | string | `""`           | Azure tenant ID (auto-configured from global.secrets.keyManagement.azure_key_vault: values.tenantId with `global.secrets.create: true`, otherwise the Secret's tenant-id key)                        |
| config.keyManagement.azure_key_vault.clientId            | string | `""`           | Azure client ID (secret - auto-configured from global.secrets.keyManagement.azure_key_vault)                                                                                                         |
| config.keyManagement.azure_key_vault.clientSecret        | string | `""`           | Azure client secret (secret - auto-configured from global.secrets.keyManagement.azure_key_vault)                                                                                                     |
| config.keyManagement.gcp_kms.projectId                   | string | `""`           | GCP project ID (**required** with gcp_kms; the render fails without it)                                                                                                                              |
| config.keyManagement.gcp_kms.locationId                  | string | `""`           | GCP location (e.g., `us-east1`; **required** with gcp_kms; the render fails without it)                                                                                                              |
| config.keyManagement.gcp_kms.keyRingId                   | string | `""`           | GCP KMS key ring ID (defaults to `eqtylab-did`)                                                                                                                                                      |
| config.keyManagement.gcp_kms.scheduledDestroyDays        | int    | `24`           | GCP KMS scheduled destroy days                                                                                                                                                                       |
| config.keyManagement.gcp_kms.serviceAccountJson          | string | `""`           | GCP service account JSON (optional with Workload Identity)                                                                                                                                           |
| config.keyManagement.algorithm                           | string | `""`           | DID algorithm: image default secp256k1; OpenBao renders p256.                                                                                                                                        |
| config.keyManagement.openbao.address                     | string | `""`           | Required HTTPS origin; an explicit loopback IP permits HTTP only when the environment is exactly `development`. Optional root slash; no credentials, path, query or fragment. localhost is rejected. |
| config.keyManagement.openbao.transitMount                | string | `""`           | Dedicated Transit mount; defaults to guardian-did.                                                                                                                                                   |
| config.keyManagement.openbao.keyPrefix                   | string | `""`           | Key name prefix; defaults to guardian.                                                                                                                                                               |
| config.keyManagement.openbao.requestTimeout              | string | `""`           | Request timeout; defaults to 5s, maximum 30s.                                                                                                                                                        |
| config.keyManagement.openbao.ca.secretName               | string | `""`           | CA Secret; mutually exclusive with configMapName. Neither uses image system trust.                                                                                                                   |
| config.keyManagement.openbao.ca.configMapName            | string | `""`           | CA ConfigMap; mutually exclusive with secretName.                                                                                                                                                    |
| config.keyManagement.openbao.ca.key                      | string | `""`           | CA bundle key; defaults to ca.pem.                                                                                                                                                                   |
| config.keyManagement.openbao.auth.method                 | string | `"kubernetes"` | kubernetes or token_file.                                                                                                                                                                            |
| config.keyManagement.openbao.auth.mount                  | string | `""`           | Kubernetes auth mount; defaults to kubernetes.                                                                                                                                                       |
| config.keyManagement.openbao.auth.role                   | string | `""`           | Required role for Kubernetes auth.                                                                                                                                                                   |
| config.keyManagement.openbao.auth.audience               | string | `""`           | Required projected token audience; must match the role.                                                                                                                                              |
| config.keyManagement.openbao.auth.tokenExpirationSeconds | int    | `3600`         | Projected token lifetime; kubelet rotates it.                                                                                                                                                        |
| config.keyManagement.openbao.auth.tokenKey               | string | `""`           | Token Secret key and mounted filename; defaults to token. Secret name resolves from secrets.keyManagement.openbao.name before the global fallback.                                                   |
| config.keyManagement.openbao.auth.reviewer.create        | bool   | `false`        | Create a separate reviewer ServiceAccount and system:auth-delegator binding; never grant Auth TokenReview permissions.                                                                               |
| config.keyManagement.openbao.auth.reviewer.name          | string | `""`           | Reviewer name; defaults to <release>-auth-service-openbao-reviewer.                                                                                                                                  |
| config.keyManagement.openbao.auth.reviewer.tokenSecret   | bool   | `false`        | Create a long-lived reviewer token Secret for external OpenBao. Leave false when OpenBao uses its local projected token.                                                                             |
| config.keyManagement.openbao.networkPolicy.to            | list   | `[]`           | OpenBao egress peers (namespaceSelector, podSelector or ipBlock); requires networkPolicy.enabled. Empty adds no rule.                                                                                |
| config.keyManagement.openbao.networkPolicy.port          | int    | `8200`         | OpenBao egress TCP port; applies to networkPolicy.to.                                                                                                                                                |

#### Service Account Configuration

| Key                                                   | Type   | Default | Description                                                                  |
| ----------------------------------------------------- | ------ | ------- | ---------------------------------------------------------------------------- |
| config.serviceAccounts.governanceWorker.enabled       | bool   | `true`  | Enable governance worker account                                             |
| config.serviceAccounts.governanceWorker.audience      | string | `""`    | Token audience (**must be set**; Auth0 API identifier or Keycloak realm URL) |
| config.serviceAccounts.governanceWorker.scope         | string | `""`    | Worker OAuth scope (**Entra only**; defaults to `api://<clientId>/.default`) |
| config.serviceAccounts.governanceWorker.clientId      | string | `""`    | Worker client ID (auto-configured from global.secrets.governanceWorker)      |
| config.serviceAccounts.governanceWorker.clientSecret  | string | `""`    | Worker client secret (auto-configured from global.secrets.governanceWorker)  |
| config.serviceAccounts.governanceWorker.encryptionKey | string | `""`    | Encryption key (auto-configured from global.secrets.governanceWorker)        |

#### Token Exchange Configuration (Optional, Keycloak and Entra)

Token exchange is supported with the Keycloak and Entra providers and is
disabled by default; enabling it with Auth0 fails the render. Unless
`privateKey` is set, the private key is read from the Keycloak or Entra
Secret's `token-exchange-private-key` key. Enable it with Entra too: the
service always issues tokens there, and without a shared key each pod
generates its own.

| Key                                           | Type   | Default                   | Description                                                                                                                                                                  |
| --------------------------------------------- | ------ | ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.tokenExchange.enabled                  | bool   | `false`                   | Enable token exchange (Keycloak or Entra)                                                                                                                                    |
| config.tokenExchange.keyId                    | string | `"auth-service-prod-001"` | Key identifier for signing key                                                                                                                                               |
| config.tokenExchange.privateKey               | string | `""`                      | Token exchange private key (auto-configured from the `global.secrets.auth.keycloak` or `global.secrets.auth.entra` Secret)                                                   |
| config.tokenExchange.accessTokenExpirySeconds | int    | `3600`                    | Access token lifetime in seconds, clamped to `86400` (24h) by the service. Applied on token refresh; the first token after login is capped by the IdP token's remaining life |

#### API Key Configuration

| Key                               | Type | Default | Description                                                    |
| --------------------------------- | ---- | ------- | -------------------------------------------------------------- |
| config.apiKeys.usageRetentionDays | int  | `90`    | Days Auth Service keeps API key usage records, from 1 to 36500 |

### Advanced: Network Policy Configuration

| Key                   | Type | Default         | Description                                                                                                                                                                                         |
| --------------------- | ---- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| networkPolicy.enabled | bool | `false`         | Enable NetworkPolicy                                                                                                                                                                                |
| networkPolicy.ingress | list | See values.yaml | Ingress on 8080 from the haproxy-controller namespace and the bundled HAProxy controller (haproxy-ingress), Governance Service, Integrity Service, eqty-pdfgen, control-plane, and llm-gateway pods |
| networkPolicy.egress  | list | See values.yaml | Egress to DNS in kube-system, PostgreSQL on 5432, the Governance Service on 10001, and HTTPS on 443                                                                                                 |

### Advanced: Migration Job Configuration

| Key                                 | Type   | Default | Description                                                                                                                                                                                      |
| ----------------------------------- | ------ | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| migration.enabled                   | bool   | `false` | Enable migration as a post-install and pre-upgrade Helm hook; the Job gets this release's ConfigMap values, the database, IdP client ID, and API secrets, and the Deployment's security contexts |
| migration.backoffLimit              | int    | `3`     | Job backoff limit                                                                                                                                                                                |
| migration.activeDeadlineSeconds     | int    | `300`   | Job active deadline                                                                                                                                                                              |
| migration.ttlSecondsAfterFinished   | int    | `300`   | TTL for completed jobs                                                                                                                                                                           |
| migration.resources.limits.cpu      | string | `200m`  | Migration job CPU limit                                                                                                                                                                          |
| migration.resources.limits.memory   | string | `256Mi` | Migration job memory limit                                                                                                                                                                       |
| migration.resources.requests.cpu    | string | `100m`  | Migration job CPU request                                                                                                                                                                        |
| migration.resources.requests.memory | string | `128Mi` | Migration job memory request                                                                                                                                                                     |

At pre-upgrade, the Job reads Secrets as they are before the upgrade; update a
rotated Secret before running the upgrade.

### Advanced: Extra Configuration

| Key                   | Type   | Default | Description                                                            |
| --------------------- | ------ | ------- | ---------------------------------------------------------------------- |
| volumes               | list   | `[]`    | Additional volumes on the Deployment; a `tmp` emptyDir is always added |
| volumeMounts          | list   | `[]`    | Additional volumeMounts on the Deployment; `/tmp` is always mounted    |
| extraEnvVars          | list   | `[]`    | Extra environment variables, on the Deployment and the migration Job   |
| extraEnvVarsSecret    | string | `""`    | Secret containing extra env vars                                       |
| extraEnvVarsConfigMap | string | `""`    | ConfigMap containing extra env vars                                    |
| extraContainers       | list   | `[]`    | Extra containers to add to the pod                                     |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level config values** - Explicitly set in `auth-service.config.*`
2. **Global values** - Set in `global.*` (umbrella chart)
3. **Chart defaults** - Default values from `values.yaml`

## Auth0 Configuration

### Required Auth0 Setup

1. **Create a Regular Web Application** for user authentication
2. **Create a Machine-to-Machine Application** for Management API access
3. **Enable Management API** permissions for the M2M application. Required scopes: `read:users`, `create:users`, `update:users`, `delete:users`, `create:user_tickets`, `read:organizations`, `create:organizations`, `update:organizations`, `read:organization_members`, `create:organization_members`, `delete:organization_members`, `update:clients`
4. **Create an API** for the Guardian Platform (this becomes your `apiIdentifier`)

### Example Configuration

```yaml
config:
  idp:
    provider: "auth0"
    issuer: "https://your-tenant.us.auth0.com/"
    auth0:
      domain: "your-tenant.us.auth0.com"
      managementAudience: "https://your-tenant.us.auth0.com/api/v2/"
      apiIdentifier: "https://guardian.yourcompany.com"
      defaultConnection: "Username-Password-Authentication"
      defaultRoles: ["user"]

secrets:
  auth:
    auth0:
      name: "platform-auth0"
```

### Secret Creation

```bash
kubectl create secret generic platform-auth0 \
  --from-literal=client-id=YOUR_AUTH0_CLIENT_ID \
  --from-literal=client-secret=YOUR_AUTH0_CLIENT_SECRET \
  --namespace guardian
```

## Microsoft Entra ID Configuration

### Required Entra ID Setup

1. **Create an App Registration** for OIDC authentication (user-facing login)
2. **Create a second App Registration** (or reuse the first) with Microsoft Graph API permissions for user management
3. **Grant Graph API permissions**: `User.Read.All`, `User.ReadWrite.All`, or scopes required by your deployment
4. **Note your Tenant ID** from Azure Active Directory overview
5. **Create a confidential App Registration** for the governance worker, if the worker service account is enabled
6. **Generate a token signing key** with `openssl genrsa 2048` and store it as the Entra Secret's `token-exchange-private-key`, so every replica signs tokens with the same key

### Example Configuration

```yaml
config:
  idp:
    provider: "entra"
    issuer: "https://login.microsoftonline.com/your-tenant-id/v2.0"
    entra:
      tenantId: "your-tenant-id"
      defaultRoles: "user"

  tokenExchange:
    enabled: true
    keyId: "auth-service-prod-001"

  serviceAccounts:
    governanceWorker:
      scope: "api://your-backend-app-id/.default"

secrets:
  auth:
    entra:
      name: "platform-entra"
```

### Governance Worker Scope

When `config.idp.provider` is `entra` and the governance worker is enabled, auth-service
requests worker tokens using the client credentials flow. The scope comes from
`config.serviceAccounts.governanceWorker.scope`; when it is empty, auth-service falls back
to `api://<clientId>/.default` using the worker's own client ID.

That fallback only works if the worker App Registration has an Application ID URI. The
`entra-bootstrap` chart does not set one on the worker app — it sets `api://<appId>` on the
backend app only — so deployments bootstrapped that way must set the scope explicitly,
pointing at the backend app:

```yaml
config:
  serviceAccounts:
    governanceWorker:
      scope: "api://<backend-app-id>/.default"
```

The rendered `ENTRA_GOVERNANCE_WORKER_SCOPE` config key is omitted entirely when the value
is empty, so auth-service applies its own default rather than receiving a blank scope.

### Secret Creation

The Entra secret should contain the OIDC client credentials and Graph API credentials:

```bash
kubectl create secret generic platform-entra \
  --from-literal=client-id=YOUR_OIDC_CLIENT_ID \
  --from-literal=client-secret=YOUR_OIDC_CLIENT_SECRET \
  --from-literal=graph-client-id=YOUR_GRAPH_API_CLIENT_ID \
  --from-literal=graph-client-secret=YOUR_GRAPH_API_CLIENT_SECRET \
  --namespace guardian
```

## Keycloak Configuration

### Required Keycloak Setup

1. **Create a Realm** for the Guardian Platform
2. **Create a Confidential Client** for backend authentication
3. **Create a Public Client** for frontend authentication
4. **Configure Token Exchange** (if using federated auth)

### Example Configuration

```yaml
config:
  idp:
    provider: "keycloak"
    issuer: "https://keycloak.example.com/realms/guardian"
    keycloak:
      realm: "guardian"
      adminUrl: "https://keycloak.example.com"
      clientId: "guardian-platform-frontend"

  tokenExchange:
    enabled: true
    keyId: "auth-service-prod-001"
    accessTokenExpirySeconds: 3600

secrets:
  auth:
    keycloak:
      name: "platform-keycloak"
```

## Key Management Configuration

Choose one key management provider for DID credential signing: AWS KMS, Azure Key Vault, GCP KMS, or OpenBao Transit.

### AWS KMS

#### Required AWS Setup

1. **Create an IAM user or role** with KMS permissions
2. **Grant KMS permissions** (CreateKey, plus CreateAlias and DeleteAlias on `alias/eqtylab/did/*`; the key policy the auth-service sets on each key grants the rest)

#### Example Configuration

```yaml
config:
  keyManagement:
    provider: "aws_kms"
    aws_kms:
      region: "us-east-1"
      # endpoint: ""           # Optional: custom endpoint (e.g., for LocalStack)
      # aliasPrefix: "alias/eqtylab/did"  # Optional: defaults to alias/eqtylab/did
      # keyPolicyPrincipalArn: ""        # Optional: only for an IAM role with a path, or when STS is unreachable

secrets:
  keyManagement:
    aws_kms:
      name: "platform-aws-kms"
```

#### Secret Creation

```bash
kubectl create secret generic platform-aws-kms \
  --from-literal=access-key-id=YOUR_AWS_ACCESS_KEY_ID \
  --from-literal=secret-access-key=YOUR_AWS_SECRET_ACCESS_KEY \
  --from-literal=session-token="" \
  --namespace guardian
```

### Azure Key Vault

#### Required Azure Setup

1. **Create an Azure Key Vault**
2. **Create a Service Principal** with Key Vault access
3. **Grant Key permissions** (Get, Sign, Verify)

#### Example Configuration

```yaml
config:
  keyManagement:
    provider: "azure_key_vault"
    azure_key_vault:
      vaultUrl: "https://your-vault.vault.azure.net/"
      tenantId: "your-azure-tenant-id"

secrets:
  keyManagement:
    azure_key_vault:
      name: "platform-azure-key-vault"
```

#### Secret Creation

```bash
kubectl create secret generic platform-azure-key-vault \
  --from-literal=client-id=YOUR_AZURE_CLIENT_ID \
  --from-literal=client-secret=YOUR_AZURE_CLIENT_SECRET \
  --from-literal=tenant-id=YOUR_AZURE_TENANT_ID \
  --from-literal=vault-url=https://your-vault.vault.azure.net/ \
  --namespace guardian
```

### GCP KMS

#### Required GCP Setup

1. **Create a GCP project** with Cloud KMS API enabled
2. **Create a key ring** (or use the default `eqtylab-did`)
3. **Create a service account** with KMS permissions (or use Workload Identity)
4. **Grant KMS permissions** (cloudkms.cryptoKeys.create, cloudkms.cryptoKeyVersions.useToSign, cloudkms.cryptoKeyVersions.viewPublicKey, cloudkms.cryptoKeys.get)

#### Example Configuration

```yaml
config:
  keyManagement:
    provider: "gcp_kms"
    gcp_kms:
      projectId: "your-gcp-project-id"
      locationId: "us-east1"
      keyRingId: "eqtylab-did" # defaults to "eqtylab-did"
      scheduledDestroyDays: 24 # defaults to 24

secrets:
  keyManagement:
    gcp_kms:
      name: "platform-gcp-kms"
```

> **Note:** When using GCP Workload Identity or Application Default Credentials, the secret is not required and can be omitted.

#### Secret Creation

```bash
kubectl create secret generic platform-gcp-kms \
  --from-literal=service-account-json="$(cat gcp-service-account.json)" \
  --namespace guardian
```

### OpenBao Transit

OpenBao Transit keeps the DID signing keys in a customer-managed or separately
installed OpenBao and needs no cloud credentials. Auth creates and uses
non-exportable P-256 keys under a dedicated Transit mount and authenticates
with a projected Kubernetes service-account token or an operator-managed token
file. The provider is supported for fresh installations with P-256/SHA-256 in
any environment.

#### Minimum image

Requires an auth-service image that includes eqtylab/guardian#271 (the first release after 1.2.0 ships it). The chart's default `appVersion`
image has no OpenBao provider, and earlier gated images require a variable this
chart does not render; with either, the chart renders cleanly and the pod fails
at startup. Select a supporting image before selecting the provider.

#### Required OpenBao Setup (operator-managed)

1. A dedicated Transit mount for Auth with plaintext backup, export and
   deletion disabled; the scoped policy and its `type=ecdsa-p256` constraint
   are documented in the Auth Service README.
2. For `kubernetes` auth: a Kubernetes auth mount, a role bound to this
   release's ServiceAccount, namespace and audience, and a TokenReview
   reviewer that is not the Auth ServiceAccount.
3. For `token_file` auth: a scoped token in a Secret this chart never creates
   (for example written by an OpenBao Agent); replacing the Secret's content
   rotates the credential without restarting Auth.
4. The CA bundle for the endpoint in a ConfigMap or Secret, unless the image's
   system trust roots already contain it.

Initialization, unsealing, policies and roles are never performed by Auth or
by a Helm hook.

#### Example Configuration (Kubernetes auth)

```yaml
config:
  keyManagement:
    provider: "openbao"
    openbao:
      address: "https://openbao-custody-active.custody.svc.cluster.local:8200"
      transitMount: "guardian-did"
      keyPrefix: "guardian"
      ca:
        configMapName: "openbao-ca"
        key: "ca.pem"
      auth:
        method: "kubernetes"
        mount: "kubernetes"
        role: "guardian-auth"
        audience: "openbao"
```

The chart mounts the CA at `/etc/openbao/ca` and a projected token with the
configured audience at `/var/run/secrets/openbao/token`, and renders every
`OPENBAO_*` setting into the ConfigMap. Complete examples:
`examples/values-openbao-kubernetes.yaml`, `examples/values-openbao-token-file.yaml`.
The address above is the bundled custody chart's active Service. The bundled openbao-custody chart is an optional integration not yet approved for production rollout: for production, point Auth at a customer-operated OpenBao that meets your availability and recovery requirements, or qualify the bundled chart first.

#### Example Configuration (token file, external OpenBao)

This example targets an external, operator-managed endpoint. For the supplied
custody chart, use `https://openbao-custody-active.custody.svc.cluster.local:8200`.
The bundled openbao-custody chart is an optional integration not yet approved for production rollout: for production, point Auth at a customer-operated OpenBao that meets your availability and recovery requirements, or qualify the bundled chart first.

```yaml
config:
  keyManagement:
    provider: "openbao"
    openbao:
      address: "https://openbao.custody.example.internal:8200"
      ca:
        secretName: "openbao-ca"
      auth:
        method: "token_file"

secrets:
  keyManagement:
    openbao:
      name: "platform-openbao-token"
```

```bash
kubectl create secret generic platform-openbao-token \
  --from-file=token=./auth.token \
  --namespace guardian
```

#### Kubernetes auth integration (scoped identity, reviewer, network policy)

Auth authenticates to OpenBao with a projected token for its own
ServiceAccount (`serviceAccount.name`, default `<release>-auth-service`).
OpenBao validates that token with a Kubernetes TokenReview, which needs a
reviewer identity holding `system:auth-delegator`; that identity must never be
Auth's ServiceAccount, and Auth's ServiceAccount receives no TokenReview or
other API permissions from this chart.

- `config.keyManagement.openbao.auth.reviewer.create: true` renders a reviewer
  ServiceAccount (`<release>-auth-service-openbao-reviewer`, token automount
  off) and a ClusterRoleBinding to `system:auth-delegator`. With
  `reviewer.tokenSecret: true` a long-lived `kubernetes.io/service-account-token`
  Secret named `<reviewer>-token` is also created so an OpenBao **outside**
  this cluster can be configured with `token_reviewer_jwt`; an in-cluster
  OpenBao uses its own projected token and should leave this off.
- `config.keyManagement.openbao.networkPolicy.to` (with `networkPolicy.enabled`)
  appends an egress rule to the OpenBao endpoint on `networkPolicy.port`
  (default 8200). Without it a restrictive policy blocks signing.
- `scripts/openbao/configure-auth.sh` performs the OpenBao-side setup with
  operator credentials: the dedicated Transit mount, the scoped policy
  (`scripts/openbao/policies/guardian-auth.hcl`), the Kubernetes auth mount and
  one role bound to exactly Auth's ServiceAccount, namespace and audience, with
  `token_no_default_policy` and a short TTL. It is idempotent, supports
  `--dry-run`, and is a separate operator procedure, never a Helm hook or an
  Auth startup task.

```bash
# in-cluster OpenBao (uses its own projected token and CA for TokenReview)
BAO_ADDR=https://openbao-custody-active.custody.svc.cluster.local:8200 BAO_TOKEN=... \
  scripts/openbao/configure-auth.sh -s guardian-platform-auth-service -n guardian -a openbao

# external OpenBao: export the reviewer credential created by reviewer.tokenSecret
kubectl -n guardian get secret guardian-platform-auth-service-openbao-reviewer-token \
  -o jsonpath='{.data.token}' | base64 -d > reviewer.jwt
scripts/openbao/configure-auth.sh -s guardian-platform-auth-service -n guardian -a openbao \
  --kubernetes-host https://<api-server>:6443 --kubernetes-ca-file ./ca.crt \
  --reviewer-jwt-file ./reviewer.jwt
```

The no-host command **writes** `auth/<mount>/config` with
`kubernetes_host=https://kubernetes.default.svc:443`, enables local CA/JWT lookup,
and clears any previously configured external reviewer/CA. Before using it,
the OpenBao server must run in the target cluster with its projected token and
CA at `/var/run/secrets/kubernetes.io/serviceaccount/`, API connectivity, and
its **own** ServiceAccount bound to `system:auth-delegator`. Creating the Auth
chart's separate reviewer does not grant that role to the OpenBao pod. No
pre-existing Kubernetes auth config is required on a fresh mount.

External mode requires `--reviewer-jwt-file` and exactly one trust choice:
`--kubernetes-ca-file` for a private API CA, or `--kubernetes-system-ca` when the
OpenBao server's system trust store already trusts the API server. It never
falls back to Auth's client JWT as reviewer. Files must be readable, nonempty
regular files, including for dry runs, and Python 3 validates the HTTPS API
origin before any administrative writes. See the
[operator script reference](../../scripts/openbao/README.md) and
[upstream local-token configuration](https://openbao.org/docs/auth/kubernetes/#use-local-service-account-token-as-the-reviewer-jwt).

A login from another ServiceAccount, namespace or audience is rejected by
OpenBao's role binding; renewal and projected-token replacement are handled by
Auth (see the Auth Service README). The minimum image stated above applies; the
live install smoke for this integration is recorded with H4.

#### Render-time checks

`helm template` fails when the provider is `openbao` and: `address` is empty or
not an `https://` origin (loopback `http://` is allowed only when the environment
is `development`),
`algorithm` is set to anything but `p256`, both CA sources are set, a
`kubernetes` role or audience is missing, a `token_file` Secret name is
missing, or the auth method is unknown. Cloud providers and the default render
are unchanged, and no cloud KMS credentials are mounted when `openbao` is
selected.

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian` namespace. With another release name, a `nameOverride`, or a `fullnameOverride`, use the auth-service Deployment that `kubectl get deployment -n <namespace>` lists.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-auth-service -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=auth-service
kubectl describe pod <pod-name> -n guardian
```

### Verifying Configuration

View key environment variables in the running pod:

```bash
kubectl exec -it deployment/guardian-platform-auth-service -n guardian -- env | grep -E 'IDP|AUTH0|ENTRA|KEYCLOAK|VAULT|KMS|GCP|KEY_MANAGEMENT|DATABASE|DB_'
```

View all environment variables:

```bash
kubectl exec -it deployment/guardian-platform-auth-service -n guardian -- env | sort
```

Test health endpoint (liveness):

```bash
kubectl exec -it deployment/guardian-platform-auth-service -n guardian -- curl localhost:8080/health
```

Test readiness endpoint:

```bash
kubectl exec -it deployment/guardian-platform-auth-service -n guardian -- curl localhost:8080/health/ready
```

### Common Issues

**Authentication failures**

- Verify `config.idp.provider` matches your identity provider
- Check the Auth0/Entra/Keycloak domain and client credentials
- Ensure `config.idp.issuer` is correct
- For Entra, verify `config.idp.entra.tenantId` is set and the Graph API credentials are correct
- For development, try `config.idp.skipIssuerVerification: true`

**Database connection errors**

- Verify database host is correct (should be PostgreSQL service name)
- Check database credentials in secret
- Ensure database name matches `externalDatabase.name`
- Verify migrations completed successfully
- Check network policies allow traffic between services

**Key management errors (Azure Key Vault)**

- Verify Azure Key Vault URL and credentials
- Check service principal has required permissions
- Ensure tenant ID is correct

**Key management errors (AWS KMS)**

- Verify AWS region and credentials (access key ID, secret access key)
- Check IAM user/role has required KMS permissions
- If using a custom endpoint, verify it is reachable
- `MalformedPolicyDocumentException` when creating a key: set `config.keyManagement.aws_kms.keyPolicyPrincipalArn` to the full ARN of the IAM user or role the auth-service runs as; if it is already set, check that it names an existing user or role, since a new one can take a few minutes to become usable
- `AccessDeniedException` on `CreateKey` that names `kms:BypassPolicyLockoutSafetyCheck`: an SCP or IAM policy denies the lockout check bypass the auth-service uses for new keys

**Key management errors (GCP KMS)**

- Verify GCP project ID and location ID are correct
- Check service account has required KMS permissions
- If using Workload Identity, ensure the Kubernetes service account is annotated correctly
- Verify the key ring exists in the specified project and location

**Service account issues**

- Verify worker credentials secret exists
- Check Auth0 M2M application permissions
- Ensure audience is set (Auth0 API identifier or Keycloak realm URL)
- Verify secret key names match expected values (e.g., `api-secret`, `jwt-secret`, `client-id`, `client-secret`)

**Configuration not applying**

- Remember: service-level config overrides global config
- Check for typos in global value paths
- Restart pods if configuration was updated: `kubectl rollout restart deployment/guardian-platform-auth-service -n guardian`

## Health Endpoints

| Endpoint            | Description                                        |
| ------------------- | -------------------------------------------------- |
| `GET /health`       | Overall health check (used by livenessProbe)       |
| `GET /health/ready` | Readiness check (used by readiness/startup probes) |
| `GET /health/auth`  | Identity provider health check                     |

### API Documentation

When `config.server.swaggerEnabled` is `true` (default), Swagger UI is available at:

```
https://{domain}/authService/swagger/index.html
```

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
