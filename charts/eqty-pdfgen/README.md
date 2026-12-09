# PDFGen

A Helm chart for deploying the PDFGen service on Kubernetes.

## Description

PDFGen renders governance manifests into PDF files or ZIP bundles for the Guardian Platform. When a request includes an authorization bearer token, the service can delegate PDF signing to Auth Service.

Key capabilities:

- **Manifest Rendering**: Render governance manifests through `POST /manifest`
- **ZIP Bundles**: Return `report.pdf`, `manifest.json`, parsed manifest data, and attachments in a single archive
- **Plain PDF Output**: Return a standalone PDF with `POST /manifest?format=pdf`
- **Remote Signing**: Optionally delegate PDF signing to Auth Service

## Configuration Model

PDFGen uses runtime configuration injected via environment variables. Application configuration is provided through Helm values and injected into the container at startup.

This allows:

- A single immutable container image across environments
- Configuration changes without rebuilding images
- Clear separation of infrastructure and application settings
- Automatic configuration inheritance from umbrella chart globals

## Prerequisites

- Kubernetes 1.29+
- Helm 3.20+
- Container registry access to `ghcr.io/eqtylab/eqty-pdfgen`
- Auth Service (only required when signed PDFs are needed)

For `config.signingBound: true`, select **both** a PDFgen image implementing the version-bound client and an Auth Service image implementing `GET <signingUrl>/certificate` plus signing-key reference validation/echo ([guardian#234](https://github.com/eqtylab/guardian/pull/234)). Auth also needs the curve-correct PDF certificates from [guardian#233](https://github.com/eqtylab/guardian/pull/233), included in #234's dependency chain. Chart defaults and image tags alone do not establish these capabilities; verify the selected builds before opting in. A compatible PDFgen client fails closed if Auth lacks the bound contract.

Signing without a timestamp token also requires the PDFgen implementation from #234: [`sign_pdf` in P2's `_signer.py`](https://github.com/eqtylab/guardian/blob/0cb3d484cc0ec7febbab381e86a55b9c392c11c8/services/pdfgen/eqty_pdfgen/_signer.py#L308) supplies no timestamper when the URL is empty. This applies to both legacy and bound signing; Helm only passes the configured URL to the image.

Bound signing is independent of the key-management provider; it is not inherently OpenBao-only. OpenBao remains optional.

## Deployment

When deployed via the `guardian-platform` umbrella chart, PDFGen automatically inherits image registry settings and the default signing URL from global values. The service is **enabled by default**; set `eqty-pdfgen.enabled: false` to omit it.

The chart creates only an internal ClusterIP Service and intentionally does not render an Ingress; PDF generation is an internal capability consumed by other platform services.

### Quick Start

Minimum configuration required in your umbrella chart values:

```yaml
eqty-pdfgen:
  enabled: true
  image:
    tag: ""
  service:
    type: ClusterIP
    port: 8080
```

The default signing URL is generated as:

```text
http://{Release.Name}-auth-service:8080/api/v1/protected/sign-pdf
```

### Required Configuration

Beyond what is auto-configured, no values are strictly required to start the service. Set the following only when the defaults do not fit your environment:

- `config.signingUrl` - Override the signing endpoint, only needed when Auth Service is exposed under a different internal address than the generated default
- `config.timestampUrl` - Override the timestamp authority (defaults to `http://timestamp.digicert.com`)
- `config.signingBound` - `true` binds each PDF signature to the certificate's key version through `<signingUrl>/certificate` (requires compatible Auth **and PDFgen** images; defaults to `false`, the legacy path)
- Set `config.timestampUrl` to `""` to sign without an RFC 3161 timestamp token where no timestamp authority is reachable, using a PDFgen image with the [empty-URL behavior described above](#prerequisites)

The chart renders `EQTY_SIGNING_BOUND="0"` for default/false and `"1"` for true. P2's [`signing.py`](https://github.com/eqtylab/guardian/blob/0cb3d484cc0ec7febbab381e86a55b9c392c11c8/services/pdfgen/eqty_pdfgen/signing.py#L19) recognizes only `1`, `true`, `yes`, and `on` as true (ignoring case and surrounding whitespace); unset, `0`, and `false` keep legacy mode.

**What gets auto-configured:**

From global values (umbrella chart):

- Image repository/registry (from `global.imageRegistryOverride` and `global.imageRepositoryPrefixOverride`)
- Image pull policy (from `global.imagePullPolicy`)
- Image pull secrets (from `global.secrets.imageRegistry.secretName`, then `global.imagePullSecrets`)

Generated defaults:

- Signing URL defaults to `http://{Release.Name}-auth-service:8080/api/v1/protected/sign-pdf` (co-deployed Auth Service)
- Image tag defaults to the chart `appVersion`

## Values

### Global Parameters (Umbrella Chart)

When deployed via the umbrella chart, these global values are automatically used:

| Key                                     | Type   | Description                                                                        |
| --------------------------------------- | ------ | ---------------------------------------------------------------------------------- |
| global.imageRegistryOverride            | string | Replace only the image registry host (e.g., `registry.customer.example`)           |
| global.imageRepositoryPrefixOverride    | string | Replace the full EQTY Lab image repository prefix (e.g., `registry.example/eqty`)  |
| global.imagePullPolicy                  | string | Default image pull policy for platform installs                                    |
| global.imagePullSecrets                 | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty           |
| global.secrets.imageRegistry.secretName | string | Name of image pull secret                                                          |
| global.secrets.relay.secretName         | string | Relay secret Secret name (standalone default `platform-relay`, key `relay-secret`) |

### Secret Configuration

#### Relay Secret

| Key                | Type   | Description                                                                                                                                                                                   |
| ------------------ | ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| secrets.relay.name | string | Secret holding the relay secret, read into `EQTY_RELAY_SECRET` if it exists; without it, Auth Service checks each connection's address (auto-configured from global.secrets.relay.secretName) |

### Chart-Specific Parameters

| Key              | Type   | Default                         | Description                                                                                                           |
| ---------------- | ------ | ------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| enabled          | bool   | `true`                          | Enable this subchart (umbrella chart only)                                                                            |
| replicaCount     | int    | `2`                             | Number of replicas to deploy                                                                                          |
| image.repository | string | `"ghcr.io/eqtylab/eqty-pdfgen"` | Container image repository                                                                                            |
| image.pullPolicy | string | `""`                            | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                           |
| image.tag        | string | `""`                            | Overrides the image tag (default is chart appVersion)                                                                 |
| image.digest     | string | `""`                            | Immutable sha256 digest; takes precedence over image.tag                                                              |
| imagePullSecrets | list   | `[]`                            | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty |
| nameOverride     | string | `""`                            | Override the chart name used for resource naming                                                                      |
| fullnameOverride | string | `""`                            | Override the fully qualified resource name                                                                            |

### Service Account

| Key                        | Type   | Default | Description                                                                  |
| -------------------------- | ------ | ------- | ---------------------------------------------------------------------------- |
| serviceAccount.create      | bool   | `false` | Specifies whether a service account should be created                        |
| serviceAccount.automount   | bool   | `true`  | Automatically mount the ServiceAccount's API credentials                     |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account                                    |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if serviceAccount.create is true) |

### Security

| Key                                      | Type   | Default          | Description                    |
| ---------------------------------------- | ------ | ---------------- | ------------------------------ |
| podAnnotations                           | object | `{}`             | Annotations to add to pods     |
| podLabels                                | object | `{}`             | Labels to add to pods          |
| podSecurityContext.runAsNonRoot          | bool   | `true`           | Run pod as non-root user       |
| podSecurityContext.runAsUser             | int    | `1001`           | User ID to run the pod         |
| podSecurityContext.runAsGroup            | int    | `0`              | Group ID to run the pod        |
| podSecurityContext.fsGroup               | int    | `0`              | Filesystem group               |
| podSecurityContext.fsGroupChangePolicy   | string | `OnRootMismatch` | Filesystem group change policy |
| securityContext.runAsNonRoot             | bool   | `true`           | Run container as non-root user |
| securityContext.allowPrivilegeEscalation | bool   | `false`          | Prevent privilege escalation   |
| securityContext.readOnlyRootFilesystem   | bool   | `true`           | Read-only root filesystem      |
| securityContext.capabilities.drop        | list   | `[ALL]`          | Drop all capabilities          |

### Service

| Key             | Type   | Default       | Description                                    |
| --------------- | ------ | ------------- | ---------------------------------------------- |
| service.enabled | bool   | `true`        | Create a Service resource                      |
| service.type    | string | `"ClusterIP"` | Kubernetes service type                        |
| service.port    | int    | `8080`        | Service port exposed by the Kubernetes Service |

### Resources

| Key                                           | Type   | Default | Description                          |
| --------------------------------------------- | ------ | ------- | ------------------------------------ |
| resources                                     | object | `{}`    | CPU/Memory resource requests/limits  |
| autoscaling.enabled                           | bool   | `false` | Enable horizontal pod autoscaling    |
| autoscaling.minReplicas                       | int    | `1`     | Minimum number of replicas           |
| autoscaling.maxReplicas                       | int    | `10`    | Maximum number of replicas           |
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

| Key          | Type   | Default | Description                       |
| ------------ | ------ | ------- | --------------------------------- |
| nodeSelector | object | `{}`    | Node labels for pod assignment    |
| tolerations  | list   | `[]`    | Tolerations for pod assignment    |
| affinity     | object | `{}`    | Affinity rules for pod assignment |

### Health Checks

| Key                                | Type   | Default           | Description                   |
| ---------------------------------- | ------ | ----------------- | ----------------------------- |
| startupProbe.httpGet.path          | string | `"/health/ready"` | Startup probe HTTP path       |
| startupProbe.httpGet.port          | string | `"http"`          | Startup probe port            |
| startupProbe.periodSeconds         | int    | `10`              | Startup probe period          |
| startupProbe.failureThreshold      | int    | `30`              | Startup failure threshold     |
| livenessProbe.httpGet.path         | string | `"/health/live"`  | Liveness probe HTTP path      |
| livenessProbe.httpGet.port         | string | `"http"`          | Liveness probe port           |
| livenessProbe.initialDelaySeconds  | int    | `10`              | Liveness probe initial delay  |
| livenessProbe.periodSeconds        | int    | `10`              | Liveness probe period         |
| livenessProbe.failureThreshold     | int    | `3`               | Liveness failure threshold    |
| readinessProbe.httpGet.path        | string | `"/health/ready"` | Readiness probe HTTP path     |
| readinessProbe.httpGet.port        | string | `"http"`          | Readiness probe port          |
| readinessProbe.initialDelaySeconds | int    | `5`               | Readiness probe initial delay |
| readinessProbe.periodSeconds       | int    | `5`               | Readiness probe period        |
| readinessProbe.failureThreshold    | int    | `2`               | Readiness failure threshold   |

### Application Configuration

| Key                          | Type   | Default                                     | Description                                                                                                                                                   |
| ---------------------------- | ------ | ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| config.host                  | string | `"0.0.0.0"`                                 | Bind address for the HTTP server                                                                                                                              |
| config.port                  | int    | `8080`                                      | Container port for the HTTP server (defaults to service.port when unset)                                                                                      |
| config.tmpDir                | string | `"tmp"`                                     | Writable render directory under the app working directory                                                                                                     |
| config.typstFontPaths        | string | `"/usr/share/fonts"`                        | Font search paths for the Typst renderer                                                                                                                      |
| config.typstPackageCachePath | string | `"/opt/app-root/src/.cache/typst/packages"` | Typst package cache directory                                                                                                                                 |
| config.timestampUrl          | string | `"http://timestamp.digicert.com"`           | Timestamp authority URL; `""` omits the timestamp token with a compatible PDFgen image (see [prerequisites](#prerequisites))                                  |
| config.signingUrl            | string | `""`                                        | Signing endpoint override (auto-generated as `http://{Release.Name}-auth-service:8080/api/v1/protected/sign-pdf`)                                             |
| config.signingBound          | bool   | `false`                                     | Version-bound signing via `<signingUrl>/certificate` (`EQTY_SIGNING_BOUND`); requires compatible Auth and PDFgen images (see [prerequisites](#prerequisites)) |

### Advanced: Network Policy Configuration

| Key                   | Type | Default | Description                                                       |
| --------------------- | ---- | ------- | ----------------------------------------------------------------- |
| networkPolicy.enabled | bool | `false` | Enable NetworkPolicy                                              |
| networkPolicy.ingress | list | `[]`    | Ingress rules (**required** when `networkPolicy.enabled` is true) |
| networkPolicy.egress  | list | `[]`    | Egress rules (**required** when `networkPolicy.enabled` is true)  |

### Advanced: Extra Configuration

| Key                   | Type   | Default | Description                                |
| --------------------- | ------ | ------- | ------------------------------------------ |
| extraEnvVars          | list   | `[]`    | Additional container environment variables |
| extraEnvVarsSecret    | string | `""`    | Secret referenced with `envFrom`           |
| extraEnvVarsConfigMap | string | `""`    | ConfigMap referenced with `envFrom`        |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level config values** - Explicitly set in `eqty-pdfgen.config.*`
2. **Global values** - Set in `global.*` (umbrella chart)
3. **Chart defaults** - Default values from `values.yaml`

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian` namespace. With another release name, a `nameOverride`, or a `fullnameOverride`, use the eqty-pdfgen Deployment that `kubectl get deployment -n <namespace>` lists.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-eqty-pdfgen -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=eqty-pdfgen
kubectl describe pod <pod-name> -n guardian
```

### Verifying Configuration

View key environment variables in the running pod:

```bash
kubectl exec -it deployment/guardian-platform-eqty-pdfgen -n guardian -- env | grep -E 'PDFGEN|TYPST|EQTY_'
```

View all environment variables:

```bash
kubectl exec -it deployment/guardian-platform-eqty-pdfgen -n guardian -- env | sort
```

Test health endpoint:

```bash
kubectl exec -it deployment/guardian-platform-eqty-pdfgen -n guardian -- curl -s localhost:8080/health/ready
```

### Common Issues

**Pods not starting**

- Verify the image is pullable and `global.secrets.imageRegistry.secretName` references a valid pull secret
- Check pod events with `kubectl describe pod`
- Confirm the readiness probe path `/health/ready` is responding

**Signing failures**

- Verify Auth Service is running and reachable from PDFGen pods
- Check `config.signingUrl` resolves to the correct internal Auth Service address
- Confirm requests include a valid authorization bearer token (signing is skipped without one)

**Rendering errors**

- Confirm fonts are available under `config.typstFontPaths`
- Verify the render directory `config.tmpDir` is writable (mounted as an `emptyDir`)
- Check that the Typst package cache path is accessible

**Configuration not applying**

- Remember: service-level config overrides global config
- Check for typos in global value paths
- Restart pods if configuration was updated: `kubectl rollout restart deployment/guardian-platform-eqty-pdfgen -n guardian`

## Health Endpoints

| Endpoint            | Description                       |
| ------------------- | --------------------------------- |
| `GET /health/live`  | Liveness                          |
| `GET /health/ready` | Readiness                         |
| `GET /health`       | Readiness-compatible health check |

### API Documentation

The FastAPI Swagger UI is available at:

```
http://{service}:8080/docs
```

### API Endpoints

| Endpoint                    | Description         |
| --------------------------- | ------------------- |
| `POST /manifest`            | Render a ZIP bundle |
| `POST /manifest?format=pdf` | Render a plain PDF  |
| `GET /docs`                 | FastAPI Swagger UI  |

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
