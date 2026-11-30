# Skill Scanner

A Helm chart for deploying Skill Scanner on Kubernetes.

## Description

Skill Scanner scans each agent skill version that Governance Service publishes
with [NVIDIA SkillSpector](https://github.com/NVIDIA/SkillSpector), static
analysis only, and returns SkillSpector's report. Governance Service decides
the verdict from that report.

It runs as its own Deployment so that a skill that breaks a parser lands in a
pod with no database and no secret but its own bearer token, never in a pod
holding Governance Service's credentials.

Key properties:

- **One scan per pod**: a second request meanwhile gets `503` with
  `Retry-After`; throughput comes from replicas and the HPA
- **Bearer token**: Governance Service sends a shared token, read from a file
- **One outbound call**: the dependency lookup to `api.osv.dev`; no LLM provider
- **Scratch on `/tmp`**: each scan unpacks into its own folder, removed
  afterwards

## Prerequisites

- Kubernetes 1.29+
- Helm 3.20+
- Container registry access to `ghcr.io/eqtylab/eqty-skill-scanner`
- Governance Service with `config.skillScanner.enabled: true`
- A Secret holding the bearer token (at least 16 characters)

## Deployment

When deployed via the `guardian-platform` umbrella chart, Skill Scanner
inherits image registry settings and the token Secret from global values. It
is **enabled by default**, and Governance Service is wired to it by default
(`governance-service.config.skillScanner.enabled: true`). The umbrella fails the
render when the two settings differ.

The chart creates only an internal ClusterIP Service and does not render an
Ingress.

### Quick Start

Minimum configuration in your umbrella chart values:

```yaml
global:
  secrets:
    create: true
    skillScanner:
      values:
        token: "<openssl rand -hex 32>"

eqty-skill-scanner:
  enabled: true

governance-service:
  config:
    skillScanner:
      enabled: true
```

With `global.secrets.create: false`, create the Secret yourself before
installing:

```bash
kubectl -n guardian create secret generic platform-skill-scanner \
  --from-literal=token="$(openssl rand -hex 32)"
```

Governance Service calls the scanner at:

```text
http://{Release.Name}-eqty-skill-scanner:8080
```

Set `governance-service.config.skillScanner.url` if you change the scanner's
`nameOverride`, `fullnameOverride` or `service.port`.

### Upgrading

On an existing install, the token must exist before `helm upgrade`:

- With `global.secrets.create: true`, set
  `global.secrets.skillScanner.values.token`; the render fails with a message
  naming it otherwise.
- With `global.secrets.create: false`, create `platform-skill-scanner` (key
  `token`) first. Without it the Governance Service and Skill Scanner pods stay
  in `ContainerCreating`.

To leave scanning off, set both `eqty-skill-scanner.enabled` and
`governance-service.config.skillScanner.enabled` to `false`. Published skill
versions then wait in scanning, since Governance runs no scan worker.

### Token Rotation

The scanner and Governance Service read the token once, at startup. With
`global.secrets.create: true`, changing `global.secrets.skillScanner.values.token`
and running `helm upgrade` rolls both Deployments through their
`checksum/platform-secrets` annotation. For a Secret managed outside Helm,
restart both after changing it:

```bash
kubectl -n guardian rollout restart \
  deployment/guardian-platform-eqty-skill-scanner \
  deployment/guardian-platform-governance-service
```

Until both Deployments run the new token, the scanner refuses Governance's
requests with `401`.

### Scratch Space

The image runs with a read-only root filesystem and writes only to `/tmp`
(`SKILL_SCANNER_SCRATCH_DIR` and `HOME`), an `emptyDir` with
`scratch.sizeLimit`, `256Mi` by default. One scan holds an upload of up to
about 27 MiB and up to 10 MiB of unpacked files, plus SkillSpector's report;
the default leaves several times that for folders a failed cleanup could keep.
A pod that exceeds the limit is evicted.

### Process Model

Do not override the container's `command` or `args`, add a shell wrapper or
`tini`, or set `shareProcessNamespace`. The server must be PID 1: after each
scan it kills every other process of its UID that the scan left running. For
the same reason the probes are HTTP only (`/health/live`, `/health/ready`); an
exec probe would be killed mid-check.

## Network Access

Skill Scanner's only outbound call is SkillSpector's dependency lookup to
`api.osv.dev` over HTTPS. Only dependency names and versions leave the
cluster. When the lookup fails (blocked, unreachable, timed out or an error
answer) the scan is marked incomplete, and Governance Service treats it as
inconclusive: the skill's dependency versions go to review as `unknown`, never
as clean.

### Restricted Egress

Where outbound HTTPS is blocked, scans still run but every one is incomplete.
To allow the lookup, either:

- Allow HTTPS to `api.osv.dev` in your egress firewall, or
- Route it through a proxy with `extraEnvVars`:

  ```yaml
  eqty-skill-scanner:
    extraEnvVars:
      - name: HTTPS_PROXY
        value: http://proxy.internal:3128
      - name: NO_PROXY
        value: .svc,.cluster.local
  ```

  With `networkPolicy.enabled`, the OSV.dev rule allows only TCP 443 outside
  `exceptCidrs`, so a proxy on another port or inside the VPC is blocked. Add a
  rule for the proxy's address and port to `networkPolicy.egress`, and keep the
  default kube-dns rule in that list: a list you set replaces the default.

`SKILLSPECTOR_OSV_TIMEOUT` (seconds, default `30`) sets the lookup timeout.

### NetworkPolicy

`networkPolicy.enabled: true` renders a policy that admits only Governance
Service pods of the same release on the `http` port, and allows egress to
kube-dns and, through `networkPolicy.osvEgress`, TCP 443 to `0.0.0.0/0`.
NetworkPolicy cannot name a host, so that rule excludes the cluster's own
ranges instead: list the pod, Service and VPC CIDRs in
`networkPolicy.osvEgress.exceptCidrs`. The render fails if the policy is
enabled with empty `ingress` or `egress` rules, or with OSV.dev egress on and
no excluded CIDRs.

```yaml
eqty-skill-scanner:
  networkPolicy:
    enabled: true
    osvEgress:
      exceptCidrs:
        - 10.0.0.0/14 # pods
        - 10.4.0.0/19 # Services
        - 10.128.0.0/9 # VPC
```

Set `networkPolicy.osvEgress.enabled: false` to block the lookup entirely; scans
are then always incomplete. `ingress` and `egress` are rendered with `tpl`; if
Governance Service runs with a `nameOverride`, change the ingress
`app.kubernetes.io/name` to match. The policy only takes effect where the
cluster's network plugin enforces NetworkPolicy.

The OSV.dev rule covers IPv4 only. On IPv6 or dual-stack clusters, add a
`networkPolicy.egress` rule for TCP 443 to `::/0` that excludes the cluster's
IPv6 ranges, and keep the default kube-dns rule in that list: a list you set
replaces the default.

## Monitoring and Alerting

Skill Scanner exposes no metrics yet. Failures appear only in its JSON logs,
so alert on these log messages:

| Message                                       | Meaning                                                            |
| --------------------------------------------- | ------------------------------------------------------------------ |
| `skillspector failed`                         | A scan failed (`500 SCAN_FAILED`)                                  |
| `scratch folder not removed`                  | A scan's folder stayed on `/tmp`; repeated, it fills scratch space |
| `killed processes the scan left running`      | A scan left processes behind                                       |
| `scan abandoned: the request was dropped ...` | The client disconnected mid-scan                                   |
| `Skill Scanner exited`                        | The server stopped on an error                                     |

Also alert on the pods' ephemeral storage use against `scratch.sizeLimit`, and
on evictions. An incomplete scan, usually a failed OSV.dev lookup, comes back to
Governance Service as `complete: false`.

Set OpenTelemetry export with `extraEnvVars` (`OTEL_EXPORTER_OTLP_ENDPOINT`,
`OTEL_*`).

## Values

### Global Parameters (Umbrella Chart)

| Key                                     | Type   | Description                                                                       |
| --------------------------------------- | ------ | --------------------------------------------------------------------------------- |
| global.imageRegistryOverride            | string | Replace only the image registry host (e.g., `registry.customer.example`)          |
| global.imageRepositoryPrefixOverride    | string | Replace the full EQTY Lab image repository prefix (e.g., `registry.example/eqty`) |
| global.imagePullPolicy                  | string | Default image pull policy for platform installs                                   |
| global.imagePullSecrets                 | list   | Image pull secrets when global.secrets.imageRegistry.secretName is empty          |
| global.secrets.imageRegistry.secretName | string | Name of image pull secret                                                         |
| global.secrets.skillScanner.secretName  | string | Bearer token Secret name (default `platform-skill-scanner`)                       |
| global.secrets.skillScanner.keys.token  | string | Key of the token in that Secret (default `token`)                                 |

### Chart-Specific Parameters

| Key                           | Type   | Default                                | Description                                                                                                           |
| ----------------------------- | ------ | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| enabled                       | bool   | `false`                                | Enable this chart (`true` in the umbrella chart)                                                                      |
| replicaCount                  | int    | `2`                                    | Number of replicas; each runs one scan at a time                                                                      |
| image.repository              | string | `"ghcr.io/eqtylab/eqty-skill-scanner"` | Container image repository                                                                                            |
| image.pullPolicy              | string | `""`                                   | Image pull policy (auto-configured from global.imagePullPolicy, defaults to `IfNotPresent`)                           |
| image.tag                     | string | `""`                                   | Overrides the image tag (default is chart appVersion)                                                                 |
| image.digest                  | string | `""`                                   | Immutable sha256 digest; takes precedence over image.tag                                                              |
| imagePullSecrets              | list   | `[]`                                   | Image pull secrets, used only when global.secrets.imageRegistry.secretName and global.imagePullSecrets are both empty |
| nameOverride                  | string | `""`                                   | Override the chart name used for resource naming                                                                      |
| fullnameOverride              | string | `""`                                   | Override the fully qualified resource name                                                                            |
| terminationGracePeriodSeconds | int    | `360`                                  | Lets an in-flight scan finish on rollout (body read, scan deadline and kill margin)                                   |

### Service Account

| Key                        | Type   | Default | Description                                                                  |
| -------------------------- | ------ | ------- | ---------------------------------------------------------------------------- |
| serviceAccount.create      | bool   | `false` | Specifies whether a service account should be created                        |
| serviceAccount.automount   | bool   | `false` | Mount the ServiceAccount's API credentials (the scanner never needs them)    |
| serviceAccount.annotations | object | `{}`    | Annotations to add to the service account                                    |
| serviceAccount.name        | string | `""`    | The name of the service account (generated if serviceAccount.create is true) |

### Security

| Key                                      | Type   | Default          | Description                                                                     |
| ---------------------------------------- | ------ | ---------------- | ------------------------------------------------------------------------------- |
| podAnnotations                           | object | `{}`             | Annotations to add to pods                                                      |
| podLabels                                | object | `{}`             | Labels to add to pods                                                           |
| podSecurityContext.runAsNonRoot          | bool   | `true`           | Run pod as non-root user                                                        |
| podSecurityContext.runAsUser             | int    | `1001`           | User ID to run the pod                                                          |
| podSecurityContext.runAsGroup            | int    | `1001`           | Group ID to run the pod                                                         |
| podSecurityContext.fsGroup               | int    | `1001`           | Filesystem group                                                                |
| podSecurityContext.fsGroupChangePolicy   | string | `OnRootMismatch` | Filesystem group change policy                                                  |
| podSecurityContext.seccompProfile.type   | string | `RuntimeDefault` | Pod seccomp profile                                                             |
| securityContext.runAsNonRoot             | bool   | `true`           | Run container as non-root user                                                  |
| securityContext.allowPrivilegeEscalation | bool   | `false`          | Prevent privilege escalation                                                    |
| securityContext.readOnlyRootFilesystem   | bool   | `true`           | Read-only root filesystem                                                       |
| securityContext.capabilities.drop        | list   | `[ALL]`          | Drop all capabilities                                                           |
| securityContext.seccompProfile.type      | string | `RuntimeDefault` | Container seccomp profile                                                       |
| secrets.skillScanner.name                | string | `""`             | Token Secret name (auto-configured from global.secrets.skillScanner.secretName) |

### Service

| Key             | Type   | Default       | Description                         |
| --------------- | ------ | ------------- | ----------------------------------- |
| service.enabled | bool   | `true`        | Create a Service resource           |
| service.type    | string | `"ClusterIP"` | Kubernetes service type             |
| service.port    | int    | `8080`        | Service and container port (`PORT`) |

### Resources

| Key                                           | Type   | Default    | Description                                               |
| --------------------------------------------- | ------ | ---------- | --------------------------------------------------------- |
| resources                                     | object | See values | Requests cpu 250m, memory 256Mi; limits cpu 1, memory 1Gi |
| scratch.sizeLimit                             | string | `256Mi`    | Size limit of the `/tmp` scratch `emptyDir` (required)    |
| autoscaling.enabled                           | bool   | `false`    | Enable horizontal pod autoscaling                         |
| autoscaling.minReplicas                       | int    | `2`        | Minimum number of replicas                                |
| autoscaling.maxReplicas                       | int    | `10`       | Maximum number of replicas                                |
| autoscaling.targetCPUUtilizationPercentage    | int    | `70`       | Target CPU utilization percentage                         |
| autoscaling.targetMemoryUtilizationPercentage | int    | `""`       | Target memory utilization percentage (not used)           |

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

| Key                             | Type   | Default           | Description                 |
| ------------------------------- | ------ | ----------------- | --------------------------- |
| startupProbe.httpGet.path       | string | `"/health/ready"` | Startup probe HTTP path     |
| startupProbe.periodSeconds      | int    | `5`               | Startup probe period        |
| startupProbe.failureThreshold   | int    | `30`              | Startup failure threshold   |
| livenessProbe.httpGet.path      | string | `"/health/live"`  | Liveness probe HTTP path    |
| livenessProbe.periodSeconds     | int    | `10`              | Liveness probe period       |
| livenessProbe.timeoutSeconds    | int    | `3`               | Liveness probe timeout      |
| livenessProbe.failureThreshold  | int    | `3`               | Liveness failure threshold  |
| readinessProbe.httpGet.path     | string | `"/health/ready"` | Readiness probe HTTP path   |
| readinessProbe.periodSeconds    | int    | `10`              | Readiness probe period      |
| readinessProbe.timeoutSeconds   | int    | `3`               | Readiness probe timeout     |
| readinessProbe.failureThreshold | int    | `2`               | Readiness failure threshold |

### Application Configuration

| Key                       | Type   | Default  | Description                                                                           |
| ------------------------- | ------ | -------- | ------------------------------------------------------------------------------------- |
| config.maxWorkflowSeconds | int    | `300`    | Scan deadline (`SKILLSPECTOR_MAX_WORKFLOW_SECONDS`); killed 15 seconds past it        |
| config.bodyReadSeconds    | int    | `30`     | Upload deadline once a scan slot is taken (`SKILL_SCANNER_BODY_READ_SECONDS`)         |
| config.retryAfterSeconds  | int    | `10`     | `Retry-After` sent with `503` while a scan runs (`SKILL_SCANNER_RETRY_AFTER_SECONDS`) |
| config.logLevel           | string | `"INFO"` | `DEBUG`, `INFO`, `WARNING` or `ERROR` (`LOG_LEVEL`)                                   |

### Advanced: Network Policy Configuration

| Key                                 | Type | Default         | Description                                                                           |
| ----------------------------------- | ---- | --------------- | ------------------------------------------------------------------------------------- |
| networkPolicy.enabled               | bool | `false`         | Enable NetworkPolicy                                                                  |
| networkPolicy.ingress               | list | Governance pods | Ingress rules, rendered with `tpl` (**required** when `networkPolicy.enabled`)        |
| networkPolicy.egress                | list | DNS to kube-dns | Egress rules, rendered with `tpl` (**required** when `networkPolicy.enabled`)         |
| networkPolicy.osvEgress.enabled     | bool | `true`          | Add TCP 443 to `0.0.0.0/0` minus `exceptCidrs`, for `api.osv.dev`                     |
| networkPolicy.osvEgress.exceptCidrs | list | `[]`            | Pod, Service and VPC CIDRs (**required** when the policy and `osvEgress` are enabled) |

### Advanced: Extra Configuration

| Key                   | Type   | Default | Description                                                                 |
| --------------------- | ------ | ------- | --------------------------------------------------------------------------- |
| extraEnvVars          | list   | `[]`    | Additional environment variables (`OTEL_*`, `HTTPS_PROXY`, `NO_PROXY`, ...) |
| extraEnvVarsSecret    | string | `""`    | Secret referenced with `envFrom`                                            |
| extraEnvVarsConfigMap | string | `""`    | ConfigMap referenced with `envFrom`                                         |

## Configuration Inheritance

When deployed via the umbrella chart, configuration follows this precedence (highest to lowest):

1. **Service-level values** - Explicitly set in `eqty-skill-scanner.config.*`
   and `eqty-skill-scanner.secrets.skillScanner.name`
2. **Global values** - Set in `global.*` (umbrella chart), such as
   `global.secrets.skillScanner`
3. **Chart defaults** - Default values from `values.yaml`

## Troubleshooting

These commands assume the release name `guardian-platform` and the `guardian`
namespace.

### Viewing Logs

```bash
kubectl logs -f deployment/guardian-platform-eqty-skill-scanner -n guardian
```

### Checking Pod Status

```bash
kubectl get pods -n guardian -l app.kubernetes.io/name=eqty-skill-scanner
kubectl describe pod <pod-name> -n guardian
```

`/health/ready` checks that the installed SkillSpector is the pinned version
and that `/tmp` is writable:

```bash
kubectl port-forward deployment/guardian-platform-eqty-skill-scanner 8080:8080 -n guardian
curl -s localhost:8080/health/ready
```

### Verifying Configuration

List the Deployment's environment variables without `kubectl exec` (see
[Process Model](#process-model)):

```bash
kubectl set env deployment/guardian-platform-eqty-skill-scanner -n guardian --list
```

Check that Governance Service points at the scanner:

```bash
kubectl set env deployment/guardian-platform-governance-service -n guardian --list | grep SKILL_SCANNER
```

### Common Issues

**Pods stuck in `ContainerCreating`**

- The token Secret is missing: create `platform-skill-scanner` with key `token`

**Pods crash at startup**

- The token is shorter than 16 characters, or the key name doesn't match
  `global.secrets.skillScanner.keys.token`

**Governance Service fails at startup**

- It reads `SKILL_SCANNER_TOKEN_FILE` whenever `SKILL_SCANNER_URL` is set;
  check the same Secret is mounted in both

**Every scan is incomplete**

- Outbound HTTPS to `api.osv.dev` is blocked; see [Restricted Egress](#restricted-egress)

## Health Endpoints

| Endpoint            | Description                                         |
| ------------------- | --------------------------------------------------- |
| `GET /health/live`  | Liveness                                            |
| `GET /health/ready` | Readiness: pinned SkillSpector and writable scratch |

## Support

For issues and questions:

- Email: support@eqtylab.io
- Documentation: https://guardian.docs.eqtylab.io
- GitHub: https://github.com/eqtylab/guardian-infrastructure
