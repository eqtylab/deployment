# LLM Gateway

A Helm chart for deploying the LLM Gateway on Kubernetes.

## Description

The LLM Gateway is the signing proxy of the Agent Gateway for the Guardian Platform. Agents send model requests through it; it verifies each request's signature, applies plugins and project policy, forwards the request to the upstream model provider, and records audit events. It shares its database with the Control Plane, which manages the agent registry and plugins it reads.

Key capabilities:

- **Request Verification**: Verifies RFC 9421 message signatures from registered agents
- **Agent Registration**: Enrolls agents with registration tokens the Control Plane issues, or with Auth Service API keys
- **Plugin Runtime**: Runs signed plugins from the Control Plane's artifact storage, with store-backed or environment secrets
- **Audit Logging**: Records every request to the shared database through an in-memory buffer

## Configuration Model

The LLM Gateway uses runtime configuration injected via container arguments and environment variables. Application configuration is provided through Helm values and applied to the container at startup.

The container also receives a `LLM_GATEWAY_SERVICE_VERSION` environment variable, auto-populated from `Chart.Version`. It is reported by the health endpoint, and is not user-configurable.

This allows:

- A single immutable container image across environments
- Configuration changes without rebuilding images
- Clear separation of infrastructure and application settings
- Automatic configuration inheritance from umbrella chart globals

## Prerequisites

- Kubernetes 1.29+
- Helm 3.20+
- PostgreSQL database shared with the Control Plane (provided by the umbrella chart or external)
- The Control Plane, which issues registration tokens and publishes plugins
- Ingress controller (the examples use the HAProxy Kubernetes Ingress Controller)
- TLS certificates (manual or via cert-manager)

## Deployment

When deployed via the `guardian-platform` umbrella chart, the LLM Gateway inherits its database and credential Secrets from global values. The umbrella chart leaves it disabled; set `llm-gateway.enabled: true` to deploy it.

### Quick Start

Minimum configuration required in your umbrella chart values:

```yaml
llm-gateway:
  enabled: true
  # Single replica without Valkey. For HA (2+ replicas), remove replicaCount: 1
  # and set secrets.valkey.name to an external Valkey Secret (or
  # valkey.enabled: true for evaluations and demos only).
  replicaCount: 1
  # secrets:
  #   valkey:
  #     name: "guardian-valkey"
  image:
    tag: ""
  ingress:
    enabled: true
    className: "haproxy"
    annotations:
      cert-manager.io/issuer: "letsencrypt-prod"
    hosts:
      - host: "llmgateway.guardian.yourcompany.com"
        paths:
          - path: "/"
            pathType: "Prefix"
    tls:
      - secretName: "llm-gateway-tls"
        hosts:
          - "llmgateway.guardian.yourcompany.com"
```

### Required Configuration

Beyond what is auto-configured, these values **must** be explicitly set:

- `global.secrets.database.values.gatewayDsn` - DSN of the gateway database, when `global.secrets.create` is true
- `global.secrets.llmGateway.values.credentialSignerSeed` - Credential signer seed, when `global.secrets.create` is true and `config.registration.enabled` is true (generate with `openssl rand -hex 32`)
- `global.secrets.controlPlane.values.registrationTokenSecret` - Registration token secret, when `global.secrets.create` is true and `config.registration.enabled` is true

**What gets auto-configured:**

From global values:

- Database DSN (from `global.secrets.database`, key `gatewayDsn`)
- Registration token secret (from `global.secrets.controlPlane`)
- Credential signer seed and plugin secret environment variables (from `global.secrets.llmGateway`)
- Image pull policy (from `global.imagePullPolicy`)
- Image pull secrets (from `global.secrets.imageRegistry.secretName`, then `global.imagePullSecrets`)

## Values

### Global Parameters (Umbrella Chart)

When deployed via the umbrella chart, these global values are automatically used. The chart's own `global.secrets` defaults match the umbrella's Secret names; a Secret reference whose local and global names are both empty fails the render.

| Key                                                      | Type   | Description                                                                                         |
| -------------------------------------------------------- | ------ | --------------------------------------------------------------------------------------------------- |
| global.imagePullPolicy                                   | string | Default image pull policy for every container                                                       |
| global.imagePullSecrets                                  | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty                            |
| global.secrets.database.secretName                       | string | Name of database credentials secret (standalone default `platform-database`)                        |
| global.secrets.database.keys.gatewayDsn                  | string | Key holding the gateway DSN (defaults to `gateway-dsn`)                                             |
| global.secrets.controlPlane.secretName                   | string | Name of the Control Plane secret (standalone default `platform-control-plane`)                      |
| global.secrets.controlPlane.keys.registrationTokenSecret | string | Key holding the registration token secret (defaults to `registration-token-secret`)                 |
| global.secrets.llmGateway.secretName                     | string | Name of the LLM Gateway secret (standalone default `platform-llm-gateway`)                          |
| global.secrets.llmGateway.keys.credentialSignerSeed      | string | Key holding the credential signer seed (defaults to `credential-signer-seed`)                       |
| global.secrets.llmGateway.values.pluginSecretEnvs        | object | Plugin secret environment variables the umbrella chart writes to the LLM Gateway secret; names only |
| global.secrets.imageRegistry.secretName                  | string | Name of image pull secret                                                                           |
| global.secrets.relay.secretName                          | string | Relay secret Secret name (standalone default `platform-relay`, key `relay-secret`)                  |

### Chart-Specific Parameters

| Key              | Type   | Default                         | Description                                                                                                                                            |
| ---------------- | ------ | ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| enabled          | bool   | `true`                          | Enable this subchart (umbrella chart only)                                                                                                             |
| replicaCount     | int    | `1`                             | Number of replicas to deploy                                                                                                                           |
| image.repository | string | `"ghcr.io/eqtylab/llm-gateway"` | Container image repository                                                                                                                             |
| image.pullPolicy | string | `""`                            | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                                                            |
| image.tag        | string | `""`                            | Overrides the image tag (default is chart appVersion)                                                                                                  |
| image.digest     | string | `""`                            | Immutable sha256 digest; takes precedence over image.tag                                                                                               |
| imagePullSecrets | list   | `[]`                            | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty                                  |
| args             | list   | `[]`                            | Container arguments, appended after those the chart builds from config; set the metrics address with `config.metricsListenAddr`, not `-metrics-listen` |

### Service Account

| Key                        | Type   | Default | Description                                                                                         |
| -------------------------- | ------ | ------- | --------------------------------------------------------------------------------------------------- |
| serviceAccount.create      | bool   | `true`  | Specifies whether a service account should be created                                               |
| serviceAccount.automount   | bool   | `true`  | Automatically mount the ServiceAccount's API credentials                                            |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account, such as a cloud IAM identity for plugin artifact storage |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if serviceAccount.create is true)                        |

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
| service.port    | int    | `10000`       | Service port exposed by the Kubernetes Service |

### Ingress

| Key                 | Type   | Default                                                                                   | Description                                                                                                               |
| ------------------- | ------ | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| ingress.enabled     | bool   | `false`                                                                                   | Enable ingress                                                                                                            |
| ingress.className   | string | `""`                                                                                      | Ingress class name                                                                                                        |
| ingress.annotations | object | `{}`                                                                                      | Ingress annotations; a `haproxy.org/request-set-header` must not name `X-Relay-Secret`, which the HAProxy controller sets |
| ingress.hosts       | list   | `[{"host":"llmgateway.guardian.example.com","paths":[{"path":"/","pathType":"Prefix"}]}]` | Ingress hosts configuration                                                                                               |
| ingress.tls         | list   | `[]`                                                                                      | Ingress TLS configuration                                                                                                 |

### Resources

| Key                                           | Type   | Default | Description                                                        |
| --------------------------------------------- | ------ | ------- | ------------------------------------------------------------------ |
| resources.requests.cpu                        | string | `100m`  | CPU request; a starting point, set your own from measured usage    |
| resources.requests.memory                     | string | `384Mi` | Memory request; a starting point, set your own from measured usage |
| autoscaling.enabled                           | bool   | `false` | Enable horizontal pod autoscaling                                  |
| autoscaling.minReplicas                       | int    | `1`     | Minimum number of replicas                                         |
| autoscaling.maxReplicas                       | int    | `10`    | Maximum number of replicas                                         |
| autoscaling.targetCPUUtilizationPercentage    | int    | `80`    | Target CPU utilization percentage                                  |
| autoscaling.targetMemoryUtilizationPercentage | int    | `80`    | Target memory utilization percentage                               |

> **Note:** The chart sets CPU and memory requests and no limits. The requests
> are starting points; set your own from measured usage. Set `resources: null`
> to render no requests.

### High Availability

| Key                                   | Type   | Default         | Description                                                                                                                             |
| ------------------------------------- | ------ | --------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| podDisruptionBudget.enabled           | bool   | `true`          | Enable Pod Disruption Budget                                                                                                            |
| podDisruptionBudget.minAvailable      | int    | `1`             | Minimum available pods during disruptions (only rendered when replicaCount, or autoscaling.minReplicas with autoscaling on, is above 1) |
| podDisruptionBudget.maxUnavailable    | int    | `1`             | Maximum unavailable pods during disruptions (only rendered otherwise)                                                                   |
| strategy.type                         | string | `RollingUpdate` | Deployment strategy; `rollingUpdate` is rendered only with `RollingUpdate`                                                              |
| strategy.rollingUpdate.maxSurge       | int    | `1`             | Pods created above the replica count during a rollout                                                                                   |
| strategy.rollingUpdate.maxUnavailable | int    | `0`             | Pods that may be unavailable during a rollout                                                                                           |
| shutdown.budgetSeconds                | int    | `60`            | Seconds a stopping gateway lets in-flight requests and streams finish; passed as `LLM_GATEWAY_SHUTDOWN_TIMEOUT`, at least 1             |
| shutdown.preStopSleepSeconds          | int    | `10`            | Seconds the pod waits before SIGTERM so endpoints are removed first; `0` removes the preStop hook                                       |

> **Note:** Running more than one replica requires Valkey (`secrets.valkey.name`,
> or `valkey.enabled: true` for evaluations and demos) so every replica shares
> replay nonces, the certification badge ledger, and the VirusTotal rate limit
> and upload claims. Without Valkey, a single replica keeps them in memory. The
> chart refuses to render when `replicaCount` (or `autoscaling.maxReplicas` with
> autoscaling on) is above `1` and neither `secrets.valkey.name` nor
> `valkey.enabled` is set. What stays per-pod is safe across replicas: the plugin
> artifact cache is per pod, keyed and checked by artifact digest
> (`artifact_sha256`) from the registry database; configuration caches refresh
> via Postgres `LISTEN` and polling; audit records wait in a per-pod in-memory
> buffer that flushes to Postgres continuously and during graceful shutdown; and
> `request.end` plugin work is queued in Postgres so any replica can finish it.

The pod's `terminationGracePeriodSeconds` is derived as
`shutdown.preStopSleepSeconds + shutdown.budgetSeconds + 30`, which is 100
seconds with the defaults. The 30 seconds are fixed in the gateway: 5 for
canceled requests to return, 20 for the audit and plugin queues to drain, and 5
for telemetry. The grace period has no value of its own, so it always covers the
budget; change it through `shutdown.budgetSeconds` and
`shutdown.preStopSleepSeconds`. A gateway image without the shutdown budget
ignores `LLM_GATEWAY_SHUTDOWN_TIMEOUT`. The preStop hook runs `/usr/bin/sleep` in
the gateway image.

### Node Scheduling

| Key                       | Type   | Default                      | Description                                                                                        |
| ------------------------- | ------ | ---------------------------- | -------------------------------------------------------------------------------------------------- |
| nodeSelector              | object | `{}`                         | Node labels for pod assignment                                                                     |
| tolerations               | list   | `[]`                         | Tolerations for pod assignment                                                                     |
| hostAliases               | list   | `[]`                         | Optional pod host aliases (local qualification DNS only)                                           |
| affinity                  | object | `{}`                         | Affinity rules for pod assignment                                                                  |
| topologySpreadConstraints | list   | Spread by zone, then by node | `ScheduleAnyway` on `topology.kubernetes.io/zone` then `kubernetes.io/hostname`; `[]` turns it off |
| initContainers            | list   | `[]`                         | Init containers to add to the pod                                                                  |

An entry in `topologySpreadConstraints` without a `labelSelector` gets one that
matches this release's gateway pods. The default entries set
`matchLabelKeys: [pod-template-hash]`, so a rollout spreads the new pods among
themselves rather than around the old ones.

### Health Checks

| Key                                | Type   | Default     | Description                   |
| ---------------------------------- | ------ | ----------- | ----------------------------- |
| startupProbe.httpGet.path          | string | `"/health"` | Startup probe HTTP path       |
| startupProbe.httpGet.port          | string | `"http"`    | Startup probe port            |
| startupProbe.failureThreshold      | int    | `180`       | Startup failure threshold     |
| startupProbe.periodSeconds         | int    | `5`         | Startup probe period          |
| livenessProbe.httpGet.path         | string | `"/health"` | Liveness probe HTTP path      |
| livenessProbe.httpGet.port         | string | `"metrics"` | Liveness probe port           |
| livenessProbe.initialDelaySeconds  | int    | `5`         | Liveness probe initial delay  |
| livenessProbe.periodSeconds        | int    | `10`        | Liveness probe period         |
| readinessProbe.httpGet.path        | string | `"/ready"`  | Readiness probe HTTP path     |
| readinessProbe.httpGet.port        | string | `"metrics"` | Readiness probe port          |
| readinessProbe.initialDelaySeconds | int    | `3`         | Readiness probe initial delay |
| readinessProbe.periodSeconds       | int    | `10`        | Readiness probe period        |

The startup probe allows up to 15 minutes for long-running index migrations before liveness checks can restart the pod.

By default, readiness probes `/ready` and liveness probes `/health`, both on the
metrics port (`config.metricsListenAddr`). `/ready` answers `503` until the
gateway starts serving and again from SIGTERM, so a stopping pod leaves the
Service's endpoints. The metrics port keeps answering `/health` while the
gateway drains in-flight requests and its queues, after the API port has stopped
taking connections.

> **Note:** This chart requires Agent Gateway 1.4.0 or an image built from
> `main` at or after `sha-46e77cd`; for an older image, use the 1.3.0 chart.

### Database Configuration

| Key                                   | Type   | Default | Description                                                                                                          |
| ------------------------------------- | ------ | ------- | -------------------------------------------------------------------------------------------------------------------- |
| externalDatabase.dsnSecretKeyRef.name | string | `""`    | Secret holding the gateway DSN (auto-configured from global.secrets.database.secretName)                             |
| externalDatabase.dsnSecretKeyRef.key  | string | `""`    | Key holding the DSN (auto-configured from global.secrets.database.keys.gatewayDsn, defaults to `gateway-dsn`)        |
| externalDatabase.pool.maxOpenConns    | int    | `null`  | Per-pod database pool max open connections (`LLM_GATEWAY_DB_MAX_OPEN_CONNS`); `null` leaves the gateway default `16` |
| externalDatabase.pool.maxIdleConns    | int    | `null`  | Per-pod database pool max idle connections (`LLM_GATEWAY_DB_MAX_IDLE_CONNS`); `null` leaves `min(8, maxOpenConns)`   |

The LLM Gateway and the Control Plane share one database, and the LLM Gateway runs its migrations at startup. The DSN names the host, database, and credentials, so the LLM Gateway reads no `global.postgresql` settings. URL-encode credentials that contain reserved URI characters.

From Guardian Platform 1.4, each replica holds at most `externalDatabase.pool.maxOpenConns` (`LLM_GATEWAY_DB_MAX_OPEN_CONNS`) connections in its database pool, 16 by default; the chart passes one DSN, so a replica has one pool. Each replica also holds one connection of its own, outside the pool, on which it runs `LISTEN` for the change notices Postgres sends when routing data, provider keys, agents' profiles, organizations and memberships, plugin configurations or plugin secrets change. Budget `externalDatabase.pool.maxOpenConns` + 2 connections per replica, 18 by default: the pool, the `LISTEN` connection, and one more held outside the pool. Count the most replicas that run at once: during a rollout that is `replicaCount` plus `strategy.rollingUpdate.maxSurge`, and a stopping replica keeps its connections until its grace period ends. Together with the Control Plane's connections (`pod_max_conns` per Control Plane replica, tuned with the Control Plane chart's `externalDatabase.pool.maxOpenConns`), the total must fit the Postgres server's `max_connections` less its reserved connections. To tune the pool limits, set `externalDatabase.pool.maxOpenConns` and (optionally) `externalDatabase.pool.maxIdleConns`.

`LISTEN` needs a session that keeps one server connection, so don't put a pooler in transaction mode, such as PgBouncer with `pool_mode = transaction`, between the LLM Gateway and Postgres. Point the DSN at Postgres itself, or at a pooler in session mode. If the `LISTEN` connection can't be made, the gateway keeps serving and retries, and changes reach each replica within its caches' 15- or 30-second refresh instead, except a rotated plugin secret, which the refresh doesn't pick up: a replica resolves plugin secrets only when it compiles a newly activated plugin configuration, so it keeps the old value until the next activation or a restart.

### Secret Configuration

All secret references support global fallbacks when deployed via umbrella chart.

#### LLM Gateway Secret

| Key                     | Type   | Description                                                                                                                                          |
| ----------------------- | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.llmGateway.name | string | Secret holding the credential signer seed, read when config.registration.enabled is true (auto-configured from global.secrets.llmGateway.secretName) |

When the umbrella chart creates the Secret, it also holds `global.secrets.llmGateway.values.pluginSecretEnvs`, each as an environment variable of the same name. Setting `secrets.llmGateway.name` skips them; use `secrets.pluginSecretEnvs.name` instead.

#### Control Plane Secret

| Key                       | Type   | Description                                                                                                                                               |
| ------------------------- | ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.controlPlane.name | string | Secret holding the registration token secret, read when config.registration.enabled is true (auto-configured from global.secrets.controlPlane.secretName) |

The LLM Gateway and the Control Plane must read the same registration token secret; the umbrella chart fails to render when their Secret names differ.

When the umbrella chart creates the platform Secrets (`global.secrets.create`), the pod's `checksum/platform-secrets` annotation hashes the `global.secrets` entries this chart reads, so changing any of their values rolls the LLM Gateway. See [Rotating Secrets](../guardian-platform/README.md#rotating-secrets).

#### Relay Secret

| Key                | Type   | Description                                                                                                                                                                                          |
| ------------------ | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.relay.name | string | Secret holding the relay secret, read into `LLM_GATEWAY_RELAY_SECRET` if it exists; without it, Auth Service checks each connection's address (auto-configured from global.secrets.relay.secretName) |

#### Plugin Secrets

| Key                           | Type   | Description                                                                                                                                  |
| ----------------------------- | ------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.pluginSecretsKey.name | string | Secret holding the plugin secrets encryption key; use the same Secret as the Control Plane                                                   |
| secrets.pluginSecretsKey.key  | string | Key holding the encryption key (defaults to `encryption-key`)                                                                                |
| secrets.pluginSecretEnvs.name | string | Secret whose keys become plugin secret environment variables; also sets `config.plugins.secrets.resolutionOrder` to `env` when that is empty |

#### Plugin Artifact Storage Secrets

Only configure the section matching config.plugins.artifactStorage.provider:

| Key                                                       | Type   | Description                                                                          |
| --------------------------------------------------------- | ------ | ------------------------------------------------------------------------------------ |
| secrets.pluginArtifactStorage.gcs.name                    | string | Secret holding a GCS service account JSON; empty uses the pod's Workload Identity    |
| secrets.pluginArtifactStorage.gcs.key                     | string | Key holding the service account JSON (defaults to `serviceAccountJson`)              |
| secrets.pluginArtifactStorage.s3.name                     | string | Secret holding the S3 credentials; empty uses config.plugins.artifactStorage.s3 keys |
| secrets.pluginArtifactStorage.s3.keys.accessKeyID         | string | Key holding the access key ID (defaults to `accessKeyID`)                            |
| secrets.pluginArtifactStorage.s3.keys.secretAccessKey     | string | Key holding the secret access key (defaults to `secretAccessKey`)                    |
| secrets.pluginArtifactStorage.azure.name                  | string | Secret holding an account key or a connection string                                 |
| secrets.pluginArtifactStorage.azure.keys.accountKey       | string | Key holding the account key (defaults to `accountKey`)                               |
| secrets.pluginArtifactStorage.azure.keys.connectionString | string | Key holding the connection string (defaults to `connectionString`)                   |

#### Audit Body Storage Secrets

Only configure the section matching `config.audit.bodyStorage.provider`:

| Key                                                  | Type   | Description                                                                       |
| ---------------------------------------------------- | ------ | --------------------------------------------------------------------------------- |
| secrets.auditBodyStorage.gcs.name                    | string | Secret holding a GCS service account JSON; empty uses the pod's Workload Identity |
| secrets.auditBodyStorage.gcs.key                     | string | Key holding the service account JSON (defaults to `serviceAccountJson`)           |
| secrets.auditBodyStorage.s3.name                     | string | Secret holding the S3 credentials; empty uses `config.audit.bodyStorage.s3` keys  |
| secrets.auditBodyStorage.s3.keys.accessKeyID         | string | Key holding the access key ID (defaults to `accessKeyID`)                         |
| secrets.auditBodyStorage.s3.keys.secretAccessKey     | string | Key holding the secret access key (defaults to `secretAccessKey`)                 |
| secrets.auditBodyStorage.azure.name                  | string | Secret holding an account key or a connection string                              |
| secrets.auditBodyStorage.azure.keys.accountKey       | string | Key holding the account key (defaults to `accountKey`)                            |
| secrets.auditBodyStorage.azure.keys.connectionString | string | Key holding the connection string (defaults to `connectionString`)                |

#### Valkey Secret

Valkey shares replay nonces, the certification badge ledger, and the VirusTotal rate limit and upload claims across the LLM Gateway's replicas. Running more than one replica requires either `secrets.valkey.name` (an external Valkey) or `valkey.enabled: true` (the bundled evaluation Valkey); the two cannot be combined, and the chart refuses to render more than one replica without one of them. Without Valkey, a single replica keeps them in memory. See [docs/valkey.md](../../docs/valkey.md) for the Memorystore instances and their `guardian-valkey` Secrets.

| Key                          | Type   | Description                                                                                                                    |
| ---------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------------ |
| secrets.valkey.name          | string | Secret holding the Valkey URL, password and CA certificate; cannot be combined with `valkey.enabled`                           |
| secrets.valkey.keys.url      | string | Key holding the URL, `redis://host:port` or `rediss://host:port` for TLS (defaults to `url`)                                   |
| secrets.valkey.keys.password | string | Key holding the password, such as Memorystore's auth token (defaults to `password`); empty for a Valkey without authentication |
| secrets.valkey.keys.caCert   | string | Key holding the PEM of the CAs that sign Valkey's certificate (defaults to `ca.crt`); empty verifies against the system roots  |

The CA certificate is mounted under `/run/secrets/guardian-valkey` and needs a `rediss://` URL. A Secret change doesn't restart the pods; restart the LLM Gateway after changing it.

#### Bundled Valkey (Evaluations and Demos Only)

> **Warning:** The bundled single-node Valkey is for evaluations and demos only;
> do not use it in production. It runs as a single replica with `Recreate`
> strategy, no persistence (`--save "" --appendonly no`), and
> `--maxmemory-policy noeviction`. A Valkey restart empties the nonce store, so
> replay protection falls back to each pod's memory until keys refill.

| Key                              | Type   | Default           | Description                                                                                                                           |
| -------------------------------- | ------ | ----------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| valkey.enabled                   | bool   | `false`           | Deploy a single-node in-cluster Valkey; cannot be combined with `secrets.valkey.name`                                                 |
| valkey.image.repository          | string | `"valkey/valkey"` | Valkey container image repository (`global.imageRegistryOverride` and `global.imageRepositoryPrefixOverride` do not apply)            |
| valkey.image.tag                 | string | `"9.1.4"`         | Pinned Valkey image tag                                                                                                               |
| valkey.image.pullPolicy          | string | `"IfNotPresent"`  | Valkey image pull policy                                                                                                              |
| valkey.port                      | int    | `6379`            | Valkey Service and container port                                                                                                     |
| valkey.password                  | string | `""`              | Password written to `<fullname>-valkey` Secret; empty generates a 32-character password preserved across upgrades                     |
| valkey.maxmemory                 | string | `""`              | Passed as `--maxmemory`; empty defaults to 75% of `valkey.resources.limits.memory` (`192mb` for `256Mi`); fails if `>= limits.memory` |
| valkey.resources.requests.cpu    | string | `50m`             | Bundled Valkey CPU request                                                                                                            |
| valkey.resources.requests.memory | string | `128Mi`           | Bundled Valkey memory request                                                                                                         |
| valkey.resources.limits.memory   | string | `256Mi`           | Bundled Valkey memory limit (keep above `valkey.maxmemory`)                                                                           |
| valkey.nodeSelector              | object | `null`            | Bundled Valkey node selector (`null` inherits `nodeSelector`; set `{}` for none)                                                      |
| valkey.tolerations               | list   | `null`            | Bundled Valkey tolerations (`null` inherits `tolerations`; set `[]` for none)                                                         |
| valkey.affinity                  | object | `null`            | Bundled Valkey affinity (`null` inherits `affinity.nodeAffinity` only; set `{}` for none)                                             |

> **Note:** When `valkey.password` is set (or found via `lookup`), both the
> gateway and bundled Valkey Deployments carry a scrypt-derived
> `checksum/valkey-password` annotation (scoped to the Valkey fullname and
> release namespace) so password changes roll them together. An explicit
> `valkey.password` must be long and random (the chart-generated password
> already is). On a fresh install with `valkey.password` empty, the first
> `helm upgrade` adds the checksum and restarts the gateway and Valkey once,
> which empties the nonce store. Under `helm template`, `helm diff`, or GitOps
> tools where `lookup` returns empty, set `valkey.password` explicitly or the
> generated password rotates on every render.

### Application Configuration

All config values support global fallbacks when deployed via umbrella chart.

#### Application Settings

| Key                                | Type   | Default                                       | Description                                                                                                                               |
| ---------------------------------- | ------ | --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| config.listenAddr                  | string | `":10000"`                                    | Listen address                                                                                                                            |
| config.metricsListenAddr           | string | `":10001"`                                    | Metrics listen address, passed as `-metrics-listen` and exposed as the container port `metrics`; its port must differ from `service.port` |
| config.deploymentEnvironment       | string | `""`                                          | Reported on audit events and used by gateway runtime policy                                                                               |
| config.upstreams.anthropicURL      | string | `"https://api.anthropic.com"`                 | Anthropic upstream URL                                                                                                                    |
| config.upstreams.openaiURL         | string | `"https://api.openai.com"`                    | OpenAI upstream URL                                                                                                                       |
| config.upstreams.chatgptBackendURL | string | `"https://chatgpt.com/backend-api"`           | ChatGPT backend upstream URL                                                                                                              |
| config.upstreams.geminiURL         | string | `"https://generativelanguage.googleapis.com"` | Gemini upstream URL                                                                                                                       |
| config.upstreams.vertexAIURL       | string | `"https://aiplatform.googleapis.com"`         | Vertex AI upstream URL                                                                                                                    |
| config.upstreams.approvedRanges    | list   | `[]`                                          | Private CIDR ranges or addresses where model catalog deployments may be reached; passed as `-approved-upstream-range`                     |
| config.maxRequestBodyBytes         | int    | `null`                                        | Most bytes accepted per inbound request body (`null` leaves the gateway default, 32 MiB)                                                  |
| config.signature.label             | string | `"sig"`                                       | RFC 9421 signature label; must match the label Viper signs with                                                                           |
| config.signature.defaultSigMaxAge  | string | `"60s"`                                       | Default signature max age                                                                                                                 |
| config.signature.defaultClockSkew  | string | `"120s"`                                      | Default clock skew allowance                                                                                                              |
| config.projectContext.mode         | string | `"disabled"`                                  | `disabled`, `observe`, or `enforce`; requires config.plugins.enabled unless `disabled`                                                    |

#### Agent Registration Configuration

| Key                             | Type   | Default           | Description                                                                                                                   |
| ------------------------------- | ------ | ----------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| config.registration.enabled     | bool   | `false`           | Enable token registration; reads the registration token secret from secrets.controlPlane and the seed from secrets.llmGateway |
| config.registration.tokenIssuer | string | `"control-plane"` | Must match the Control Plane's config.auth.registrationTokenIssuer                                                            |
| config.registration.apiKeys     | bool   | `true`            | Accept Auth Service API keys with Register Agents; false accepts only registration tokens                                     |
| config.authServiceBaseURL       | string | `""`              | Auth Service URL for API-key enrollment (`http://<release>-auth-service:8080`)                                                |

#### Audit Configuration

| Key                                               | Type   | Default                                  | Description                                                                                                                                                                                                                                                                                                                               |
| ------------------------------------------------- | ------ | ---------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.audit.enabled                              | bool   | `true`                                   | Enable audit logging                                                                                                                                                                                                                                                                                                                      |
| config.audit.bufferMaxRows                        | int    | `null`                                   | Most audit rows held in memory before new rows are dropped (`-audit-buffer-max-rows`); `null` uses `10000`                                                                                                                                                                                                                                |
| config.audit.bufferMaxBytes                       | int    | `null`                                   | Most estimated bytes of audit rows in memory (`-audit-buffer-max-bytes`); `null` uses `134217728` (128 MiB)                                                                                                                                                                                                                               |
| config.audit.batchSize                            | int    | `100`                                    | Audit batch size                                                                                                                                                                                                                                                                                                                          |
| config.audit.flushInterval                        | string | `"1s"`                                   | Audit flush interval                                                                                                                                                                                                                                                                                                                      |
| config.audit.retentionDays                        | int    | `90`                                     | Retention in days for audit exchanges, agent state history, plugin hook events, and unreferenced blobs and blob provenance; applies even when `config.audit.enabled` is `false`. Must match the bucket lifecycle (`retention_days` in `infrastructure/gcp/<env>/terraform/audit-storage`) when `config.audit.bodyStorage.provider` is set |
| config.audit.bodyStorage.provider                 | string | `""`                                     | Audit body storage provider (`gcs`, `s3`, `azure`, or `file`); empty keeps bodies inline in Postgres                                                                                                                                                                                                                                      |
| config.audit.bodyStorage.bucket                   | string | `""`                                     | Bucket or container; clean absolute mount path when provider is `file` (**must be set** when provider is set)                                                                                                                                                                                                                             |
| config.audit.bodyStorage.gcs.endpoint             | string | `""`                                     | GCS endpoint override                                                                                                                                                                                                                                                                                                                     |
| config.audit.bodyStorage.gcs.mountPath            | string | `"/run/secrets/guardian-audit-body-gcs"` | Where the GCS service account JSON is mounted                                                                                                                                                                                                                                                                                             |
| config.audit.bodyStorage.s3.endpoint              | string | `""`                                     | S3 endpoint override                                                                                                                                                                                                                                                                                                                      |
| config.audit.bodyStorage.s3.region                | string | `""`                                     | S3 region (**must be set** when provider is `s3`)                                                                                                                                                                                                                                                                                         |
| config.audit.bodyStorage.s3.forcePathStyle        | bool   | `false`                                  | Use path-style S3 addressing                                                                                                                                                                                                                                                                                                              |
| config.audit.bodyStorage.s3.accessKeyID           | string | `""`                                     | S3 access key ID (**must be set** when provider is `s3` and `secrets.auditBodyStorage.s3.name` is empty)                                                                                                                                                                                                                                  |
| config.audit.bodyStorage.s3.secretAccessKey       | string | `""`                                     | S3 secret access key (**must be set** when provider is `s3` and `secrets.auditBodyStorage.s3.name` is empty)                                                                                                                                                                                                                              |
| config.audit.bodyStorage.azure.accountName        | string | `""`                                     | Storage account name (**must be set** with an account key or managed identity)                                                                                                                                                                                                                                                            |
| config.audit.bodyStorage.azure.endpoint           | string | `""`                                     | Blob service endpoint override; not with `connectionString`                                                                                                                                                                                                                                                                               |
| config.audit.bodyStorage.azure.useManagedIdentity | bool   | `false`                                  | Authenticate with the pod's managed identity                                                                                                                                                                                                                                                                                              |
| config.audit.bodyStorage.azure.accountKey         | string | `""`                                     | Account key                                                                                                                                                                                                                                                                                                                               |
| config.audit.bodyStorage.azure.connectionString   | string | `""`                                     | Connection string                                                                                                                                                                                                                                                                                                                         |
| config.audit.bodyStorage.file.existingClaim       | string | `""`                                     | ReadWriteMany PVC shared with the Control Plane, mounted read-write at `bucket` (**must be set** when provider is `file`)                                                                                                                                                                                                                 |

Azure takes exactly one of `accountKey`, `connectionString`, `useManagedIdentity`, or `secrets.auditBodyStorage.azure.name`. Roll out the Control Plane with read access (`control-plane.config.audit.bodyStorage`) before setting `config.audit.bodyStorage.provider` here.

#### Valkey Client Settings

Applied only when Valkey is configured (`secrets.valkey.name` or `valkey.enabled`). Unset values omit the environment variable so the gateway's own defaults apply.

| Key                     | Type   | Default | Description                                                                                                        |
| ----------------------- | ------ | ------- | ------------------------------------------------------------------------------------------------------------------ |
| config.valkey.cluster   | bool   | `null`  | Connect to Valkey in cluster mode (`LLM_GATEWAY_VALKEY_CLUSTER`); `null` leaves gateway default `false`            |
| config.valkey.keyPrefix | string | `""`    | Prefix for every Valkey key (`LLM_GATEWAY_VALKEY_KEY_PREFIX`); empty uses the gateway default `"guardian-gateway"` |
| config.valkey.timeout   | string | `""`    | Bound on each Valkey call (`LLM_GATEWAY_VALKEY_TIMEOUT`); empty uses the gateway default `"500ms"`                 |

#### Plugin Configuration

| Key                                                     | Type   | Default                                       | Description                                                                                                            |
| ------------------------------------------------------- | ------ | --------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| config.plugins.enabled                                  | bool   | `false`                                       | Enable the plugin runtime                                                                                              |
| config.plugins.pollInterval                             | string | `"15s"`                                       | How often to poll for plugin changes                                                                                   |
| config.plugins.authorizerShadowEnabled                  | bool   | `false`                                       | Evaluate authorizer plugins without enforcing their decisions                                                          |
| config.plugins.endQueueMaxBytes                         | int    | `134217728`                                   | Bounds `request.end` plugin work queued in the registry database across every replica (128 MiB)                        |
| config.plugins.artifactCacheDir                         | string | `"/var/lib/guardian/plugin-artifacts"`        | Plugin artifact cache directory, an emptyDir volume                                                                    |
| config.plugins.artifactStorage.provider                 | string | `""`                                          | Storage provider (`gcs`, `s3`, `azure`, or `file`)                                                                     |
| config.plugins.artifactStorage.bucket                   | string | `""`                                          | Bucket or container; the mount path when provider is `file`                                                            |
| config.plugins.artifactStorage.prefix                   | string | `""`                                          | Object key prefix                                                                                                      |
| config.plugins.artifactStorage.gcs.endpoint             | string | `""`                                          | GCS endpoint override                                                                                                  |
| config.plugins.artifactStorage.gcs.mountPath            | string | `"/run/secrets/guardian-plugin-artifact-gcs"` | Where the service account JSON is mounted                                                                              |
| config.plugins.artifactStorage.s3.endpoint              | string | `""`                                          | S3 endpoint override                                                                                                   |
| config.plugins.artifactStorage.s3.region                | string | `""`                                          | S3 region (**must be set** when provider is `s3`)                                                                      |
| config.plugins.artifactStorage.s3.forcePathStyle        | bool   | `false`                                       | Use path-style S3 addressing                                                                                           |
| config.plugins.artifactStorage.s3.accessKeyID           | string | `""`                                          | S3 access key ID (**must be set** when provider is `s3` and secrets.pluginArtifactStorage.s3.name is empty)            |
| config.plugins.artifactStorage.s3.secretAccessKey       | string | `""`                                          | S3 secret access key (**must be set** when provider is `s3` and secrets.pluginArtifactStorage.s3.name is empty)        |
| config.plugins.artifactStorage.azure.accountName        | string | `""`                                          | Storage account name (**must be set** with an account key or managed identity)                                         |
| config.plugins.artifactStorage.azure.endpoint           | string | `""`                                          | Blob service endpoint override; not with connectionString                                                              |
| config.plugins.artifactStorage.azure.useManagedIdentity | bool   | `false`                                       | Authenticate with the pod's managed identity                                                                           |
| config.plugins.artifactStorage.azure.accountKey         | string | `""`                                          | Account key                                                                                                            |
| config.plugins.artifactStorage.azure.connectionString   | string | `""`                                          | Connection string                                                                                                      |
| config.plugins.artifactStorage.file.existingClaim       | string | `""`                                          | ReadWriteMany PVC shared with the Control Plane, mounted read-only at bucket (**must be set** when provider is `file`) |
| config.plugins.trustedSignerKeys                        | object | `{}`                                          | Map of signer key ID to did:key public key; match the Control Plane's                                                  |
| config.plugins.secrets.resolutionOrder                  | list   | `[]`                                          | Where plugin secrets resolve from (`store`, `env`); `["env"]` when plugin secret environment variables are set         |

Azure takes exactly one of `accountKey`, `connectionString`, `useManagedIdentity`, or `secrets.pluginArtifactStorage.azure.name`.

The Control Plane writes plugin artifacts and the LLM Gateway reads them, so point both at the same storage with read access for the LLM Gateway.

### Advanced: Extra Configuration

| Key          | Type | Default | Description                                                                   |
| ------------ | ---- | ------- | ----------------------------------------------------------------------------- |
| extraEnvVars | list | `[]`    | Extra environment variables, such as the `OTEL_*` variables the gateway reads |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level config values** - Explicitly set in `llm-gateway.config.*`
2. **Global values** - Set in `global.*` (umbrella chart)
3. **Chart defaults** - Default values from `values.yaml`

## Google Cloud Storage Configuration

### Required GCS Setup

1. **Use the Control Plane's GCS bucket** for plugin artifacts
2. **Grant read access** to the bucket: bind a Google service account to `serviceAccount.annotations` through Workload Identity, or export a JSON key

### Example Configuration

```yaml
llm-gateway:
  serviceAccount:
    annotations:
      iam.gke.io/gcp-service-account: "guardian-plugins-reader@your-project.iam.gserviceaccount.com"
  config:
    plugins:
      enabled: true
      artifactStorage:
        provider: "gcs"
        bucket: "your-plugin-artifact-bucket"
        prefix: "guardian-plugins"
```

### Secret Creation

Only without Workload Identity; set `secrets.pluginArtifactStorage.gcs.name` to the Secret:

```bash
kubectl create secret generic llm-gateway-gcs \
  --from-file=serviceAccountJson=YOUR_SERVICE_ACCOUNT_KEY.json \
  --namespace guardian
```

## AWS S3 Configuration

### Required AWS Setup

1. **Use the Control Plane's S3 bucket** for plugin artifacts, or a bucket on an S3-compatible store
2. **Create an IAM user** with read access to the bucket and generate access keys

### Example Configuration

```yaml
llm-gateway:
  config:
    plugins:
      enabled: true
      artifactStorage:
        provider: "s3"
        bucket: "your-plugin-artifact-bucket"
        prefix: "guardian-plugins"
        s3:
          region: "us-east-1"
  secrets:
    pluginArtifactStorage:
      s3:
        name: "llm-gateway-s3"
```

### Secret Creation

```bash
kubectl create secret generic llm-gateway-s3 \
  --from-literal=accessKeyID=YOUR_ACCESS_KEY_ID \
  --from-literal=secretAccessKey=YOUR_SECRET_ACCESS_KEY \
  --namespace guardian
```

## Azure Blob Storage Configuration

### Required Azure Setup

1. **Use the Control Plane's Azure Blob container** for plugin artifacts
2. **Choose an identity**: a managed identity with read access to the container, or the account key or connection string

### Example Configuration

```yaml
llm-gateway:
  config:
    plugins:
      enabled: true
      artifactStorage:
        provider: "azure"
        bucket: "your-plugin-artifact-container"
        prefix: "guardian-plugins"
        azure:
          accountName: "your-storage-account"
  secrets:
    pluginArtifactStorage:
      azure:
        name: "llm-gateway-azure"
```

### Secret Creation

```bash
kubectl create secret generic llm-gateway-azure \
  --from-literal=accountKey=YOUR_AZURE_STORAGE_ACCOUNT_KEY \
  --namespace guardian
```

## Shared Volume Configuration

### Required Setup

1. **Use the Control Plane's ReadWriteMany PersistentVolumeClaim**; the LLM Gateway mounts it read-only

### Example Configuration

```yaml
llm-gateway:
  config:
    plugins:
      enabled: true
      artifactStorage:
        provider: "file"
        bucket: "/var/lib/guardian/plugin-store"
        file:
          existingClaim: "guardian-plugin-store"
```

## Agent Registration and Plugin Secrets Configuration

Token registration needs the Control Plane's registration token secret and an Ed25519 credential signer seed, from which the LLM Gateway issues registration and renewal credentials. With `global.secrets.create`, set `global.secrets.llmGateway.values.credentialSignerSeed`; otherwise create the Secret yourself:

```bash
kubectl create secret generic platform-llm-gateway \
  --from-literal=credential-signer-seed="$(openssl rand -hex 32)" \
  --namespace guardian
```

With `config.registration.enabled`, the gateway also lets agents enroll with an Auth Service API key that has the **Register Agents** scope. It checks the key with the Auth Service at `config.authServiceBaseURL`, which defaults to `http://<release>-auth-service:8080`; set it when the Auth Service runs in another release. This path checks the key's scope, its owner's Register Agents permission and organization, but not the Control Plane's `config.auth.allowedEmailDomains`. If you rely on that list to limit who registers agents, set `config.registration.apiKeys: false` to accept only registration tokens.

Plugin secrets resolve from the Control Plane's encrypted store, from environment variables, or both, in `config.plugins.secrets.resolutionOrder` order. The store uses the Control Plane's plugin secrets key:

```yaml
llm-gateway:
  config:
    plugins:
      enabled: true
      secrets:
        resolutionOrder: ["store", "env"]
  secrets:
    pluginSecretsKey:
      name: "guardian-plugin-secrets-key"
```

Environment variables come from `global.secrets.llmGateway.values.pluginSecretEnvs`, or from a Secret named by `secrets.pluginSecretEnvs.name`, for example `GUARDIAN_SECRET__BUILTIN__INTENT_MONITOR__OPENAI_API_KEY`.

### Model Routing

From Guardian Platform 1.4, the LLM Gateway routes a `POST` model request on `/v1/anthropic_api/…` or `/v1/openai_api/…` that carries neither an `Authorization` nor an `x-api-key` header through the organization's model catalog, with the provider key the organization or project stored through the Control Plane. Any other request on those two routes without a key, such as `GET /v1/models`, is refused with `model_operation_unsupported`. A request that carries its own key, and any request on the ChatGPT backend, Gemini or Vertex AI routes, is forwarded as before.

The gateway opens stored keys with the plugin secrets key, and without it refuses requests it would route with `model_key_unavailable`. With the key set, routing reads the model catalog, provider keys and operating profiles through the gateway's one database pool, so it adds no connections of its own; see [Database Configuration](#database-configuration) for the connections to budget.

Routing needs project context, so set `config.projectContext.mode` to `observe` or `enforce`, which also needs `config.plugins.enabled: true`: the gateway then knows the agent's project, or that it has none. An agent in a project is routed by the names the project turns on, with the project's key or the organization's. An agent in no project at all is routed by the names its organization turns on for agents outside a project, with the organization's key; one with no organization recorded is refused with `model_project_required`. With project context `disabled`, the default, routing stays on and refuses requests with no key with `model_project_required`; they aren't forwarded.

If the configured upstreams add their own credential, such as a company LLM proxy, or need none, such as a local model server, turn routing off so requests with no key keep going to them, whatever the plugin secrets key and project context settings:

```yaml
llm-gateway:
  extraEnvVars:
    - name: LLM_GATEWAY_KEYLESS_ROUTING_ENABLED
      value: "false"
```

The gateway reaches a model catalog deployment at a private address, such as a model server in the cluster, only when `config.upstreams.approvedRanges` lists a range or address that covers it:

```yaml
llm-gateway:
  config:
    upstreams:
      approvedRanges: ["10.0.0.0/8"]
```

A deployment that keeps failing with a provider key is routed around for a while, for requests that would send it that key, by every replica. By default, 3 answers of `408`, `429`, `500`, `502`, `503`, `504` or `529` within 60 seconds cool a deployment down for that key for 60 seconds, or longer if a `429`'s `Retry-After` asks for it, up to 5 minutes. The gateway keeps cooldowns in its registry database (migrations 0071 and 0072; 0071 needs PostgreSQL 13 or later). To change the two numbers:

```yaml
llm-gateway:
  extraEnvVars:
    # The counting window and how long a cooldown lasts; at least 1s
    - name: LLM_GATEWAY_ROUTING_COOLDOWN
      value: "60s"
    # Failures within the window that cool a deployment down; 1 to 1000
    - name: LLM_GATEWAY_ROUTING_COOLDOWN_FAILURES
      value: "3"
```

The gateway refuses to start with a value out of range. Upgrading to the release with migration 0072, a replica still on the previous version can't count failures until the rollout finishes; it counts them in `gateway_routing_failures_uncounted_total{reason="write_error"}` and routes as before.

See [Model Routing](https://guardian.docs.eqtylab.io/llm-gateway/model-routing/) in the Guardian Platform docs.

## Operations Guides

- [Plugin runtime bootstrap](docs/plugin-runtime-bootstrap.md): signed baseline configuration, rollout, and signer rotation
- [Prometheus metrics](docs/prometheus-metrics.md): the metrics port and scraping it
- [Splunk HEC log forwarding](docs/splunk-hec-log-forwarding.md): OTLP log export through an OpenTelemetry Collector

## Upgrading to config.metricsListenAddr

The chart now sets the gateway's metrics address itself, from
`config.metricsListenAddr` (default `:10001`), and passes it as
`-metrics-listen`. If you set the address another way, move it to
`config.metricsListenAddr` before upgrading:

- `-metrics-listen` in `args`: the render fails unless it is
  `-metrics-listen=<the same address>`.
- `LLM_GATEWAY_METRICS_LISTEN` in `extraEnvVars`: the chart's flag would
  override it, so the render fails unless its `value` is the same address.

```yaml
config:
  metricsListenAddr: ":9090"
```

Then remove the old setting, and check that Prometheus scrapes the same port;
see [Prometheus metrics](docs/prometheus-metrics.md).

## Upgrading to 1.4.0

- **Valkey required above 1 replica.** Umbrella installs with
  `llm-gateway.enabled: true` inherit `llm-gateway.replicaCount: 2` and now fail
  `helm upgrade` unless Valkey is configured or replicas are lowered. Before
  upgrading, set one of:
  - `llm-gateway.secrets.valkey.name` to an external Valkey Secret (recommended
    for production);
  - `llm-gateway.valkey.enabled: true` for the bundled single-node Valkey
    (evaluations and demos only; not for production);
  - `llm-gateway.replicaCount: 1` to run a single replica without Valkey. With
    autoscaling on, set `llm-gateway.autoscaling.enabled: false` and
    `llm-gateway.replicaCount: 1`, or set both
    `llm-gateway.autoscaling.minReplicas: 1` and
    `llm-gateway.autoscaling.maxReplicas: 1` (the platform chart defaults
    `minReplicas` to 2).
- **Retired disk-queue values.** `config.audit.queueDir`,
  `config.audit.queueMaxBytes`, and `config.plugins.endQueueDir` are retired in
  1.4.0 and now fail render until removed from your values files. Audit records
  buffer in memory (tune with `config.audit.bufferMaxRows` and
  `config.audit.bufferMaxBytes`), and `request.end` plugin work queues in
  Postgres (`config.plugins.endQueueMaxBytes` remains supported).
- **API-key enrollment on by default.** With `config.registration.enabled`,
  the gateway now accepts Auth Service API keys that have the Register Agents
  scope, checked at `http://<release>-auth-service:8080` unless
  `config.authServiceBaseURL` says otherwise. Before, an empty
  `config.authServiceBaseURL` left API-key enrollment off. The gateway does not
  apply the Control Plane's `config.auth.allowedEmailDomains` to these keys, so
  if you set that list, set `config.registration.apiKeys: false` to keep
  accepting only registration tokens.
- **Probe defaults moved to the `metrics` port.** `readinessProbe` now checks
  `/ready` on `metrics` and `livenessProbe` checks `/health` on `metrics`. This
  chart requires Agent Gateway 1.4.0 or an image built from `main` at or after
  `sha-46e77cd`; for an older image, use the 1.3.0 chart.

## Upgrading from gateway-stack

Earlier releases ran the LLM Gateway in the `gateway-stack` chart, which this chart replaces. Its values moved from `gateway-stack.*` to `llm-gateway.*`, and the resource names and selector labels changed, so Helm replaces the Deployment on upgrade. The umbrella chart fails to render while a `gateway-stack` key remains.

| gateway-stack                                                                                                                                                                                    | llm-gateway                                                                                                                                               |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `llmGateway.{replicaCount,image,serviceAccount,podAnnotations,podLabels,podSecurityContext,securityContext,service,resources,autoscaling,podDisruptionBudget,nodeSelector,tolerations,affinity}` | The same keys at the top level                                                                                                                            |
| `llmGateway.probes.*`                                                                                                                                                                            | `startupProbe`, `livenessProbe`, `readinessProbe`                                                                                                         |
| `llmGateway.{listenAddr,deploymentEnvironment,upstreams,signature,authServiceBaseURL,audit,projectContext}`                                                                                      | `config.*`                                                                                                                                                |
| `llmGateway.registration.{enabled,tokenIssuer}`                                                                                                                                                  | `config.registration.{enabled,tokenIssuer}`                                                                                                               |
| `llmGateway.registration.credentialSigner.seed`                                                                                                                                                  | `global.secrets.llmGateway.values.credentialSignerSeed` (the umbrella creates `platform-llm-gateway`)                                                     |
| `llmGateway.registration.credentialSigner.existingSecret`                                                                                                                                        | `secrets.llmGateway.name` when `global.secrets.create` is true, so the umbrella chart doesn't create it; otherwise `global.secrets.llmGateway.secretName` |
| `llmGateway.registration.credentialSigner.secretKey`                                                                                                                                             | `global.secrets.llmGateway.keys.credentialSignerSeed`                                                                                                     |
| `llmGateway.plugins.{enabled,pollInterval,authorizerShadowEnabled,endQueueMaxBytes,artifactCacheDir,artifactStorage,trustedSignerKeys}`                                                          | `config.plugins.*` (`endQueueDir` was removed in 1.4; `request.end` work is queued in Postgres)                                                           |
| `llmGateway.plugins.secrets.resolutionOrder`                                                                                                                                                     | `config.plugins.secrets.resolutionOrder`                                                                                                                  |
| `llmGateway.plugins.secrets.encryptionKey.{existingSecret,secretKey}`                                                                                                                            | `secrets.pluginSecretsKey.{name,key}`                                                                                                                     |
| `llmGateway.plugins.secretEnvs`                                                                                                                                                                  | `global.secrets.llmGateway.values.pluginSecretEnvs`                                                                                                       |
| `llmGateway.plugins.secretEnvsSecret.name`                                                                                                                                                       | `secrets.pluginSecretEnvs.name`                                                                                                                           |
| `llmGateway.plugins.artifactStorage.<provider>.{existingSecret,secretKey,secretKeys}`                                                                                                            | `secrets.pluginArtifactStorage.<provider>.{name,key,keys}`                                                                                                |
| `llmGateway.extraArgs`                                                                                                                                                                           | `args`                                                                                                                                                    |
| `llmGateway.extraEnv`                                                                                                                                                                            | `extraEnvVars`                                                                                                                                            |
| `database.{existingSecret,secretKeys.dsn}`                                                                                                                                                       | `externalDatabase.dsnSecretKeyRef.{name,key}`                                                                                                             |
| `database.{host,port,sslMode,user,password,name}`                                                                                                                                                | Removed; supply the DSN in a Secret                                                                                                                       |
| `postgresql.*`                                                                                                                                                                                   | Removed; use the umbrella chart's PostgreSQL, which creates `guardian_gateway`, or an external database                                                   |
| `ingress.{enabled,className,annotations}`                                                                                                                                                        | `ingress.{enabled,className,annotations}`                                                                                                                 |
| `ingress.{hosts.llmGateway,llmGatewayAnnotations,tls}`                                                                                                                                           | `ingress.{hosts,annotations,tls}`                                                                                                                         |
| `ingress.certManager.{enabled,clusterIssuer}`                                                                                                                                                    | A `cert-manager.io/cluster-issuer` annotation in `ingress.annotations`                                                                                    |
| `ingress.certManager.{createClusterIssuer,acme}`                                                                                                                                                 | Removed; create the ClusterIssuer outside the chart                                                                                                       |
| `haproxyIngress.*`                                                                                                                                                                               | `haproxyIngress.*` in the umbrella chart                                                                                                                  |

When upgrading:

- Set `llm-gateway.enabled: true`. The umbrella chart leaves the LLM Gateway off by default, so moving the keys alone removes it
- The ServiceAccount is now `{Release.Name}-llm-gateway`. Move any Workload Identity binding to it before upgrading
- The Service is now `{Release.Name}-llm-gateway`. Update anything that calls the old `{Release.Name}-gateway-stack-llm-gateway` Service
- The credential signer seed's key is now `credential-signer-seed`. To keep an existing Secret, set `global.secrets.llmGateway.keys.credentialSignerSeed: seed`
- `ingress.tls` is empty by default. Set `ingress.tls`, and a `cert-manager.io/cluster-issuer` or `cert-manager.io/issuer` annotation, to keep HTTPS

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian` namespace. With another release name, a `nameOverride`, or a `fullnameOverride`, use the llm-gateway Deployment that `kubectl get deployment -n <namespace>` lists.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-llm-gateway -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=llm-gateway
kubectl describe pod <pod-name> -n guardian
```

### Verifying Configuration

View the container arguments in the running pod:

```bash
kubectl get deployment/guardian-platform-llm-gateway -n guardian -o jsonpath='{.spec.template.spec.containers[0].args}'
```

Test health endpoint:

```bash
kubectl exec -it deployment/guardian-platform-llm-gateway -n guardian -- curl -s localhost:10000/health
```

### Common Issues

**Application not accessible**

- Verify ingress is enabled and configured correctly
- Check DNS points to your ingress controller
- Verify TLS certificates are valid
- Model streams can pause for minutes; raise the ingress controller's server timeout, for example `haproxy.org/timeout-server: "600s"`

**Pod not becoming ready**

- The startup probe waits while migrations run; check the logs for migration progress
- Verify the DSN in the database Secret reaches the intended host and database

**Agent registration rejected**

- Verify the LLM Gateway and the Control Plane read the same registration token secret
- Confirm `config.registration.tokenIssuer` matches the Control Plane's `config.auth.registrationTokenIssuer`
- Confirm the credential signer seed is set

**Plugins not loading**

- Verify `config.plugins.artifactStorage` and `config.plugins.trustedSignerKeys` match the Control Plane's
- For GCS with Workload Identity, confirm `serviceAccount.annotations` binds an identity with read access to the bucket
- Confirm `secrets.pluginSecretsKey` names the Control Plane's Secret when plugin secrets come from the store

**Configuration not applying**

- Remember: service-level config overrides global config
- Check for typos in global value paths
- Restart pods if a Secret was updated: `kubectl rollout restart deployment/guardian-platform-llm-gateway -n guardian`

## Health Endpoints

| Endpoint      | Ports           | Description                                                                                                                      |
| ------------- | --------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `GET /health` | API and metrics | Answers `200` while the process is serving. Default startup probe uses it on `http`; default liveness probe uses it on `metrics` |
| `GET /ready`  | API and metrics | Answers `200` once the gateway serves, and `503` before that and from SIGTERM. Default readiness probe uses it on `metrics`      |

See [Health Checks](#health-checks) for probe defaults.

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
