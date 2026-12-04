# Prometheus Metrics

The LLM Gateway exposes a native Prometheus metrics endpoint on a dedicated port (default `:10001`), separate from the main API port. No sidecar exporter is required.

## Metrics Reference

| Metric                              | Type    | Labels                    | Description            |
| ----------------------------------- | ------- | ------------------------- | ---------------------- |
| `gateway_http_requests_total`       | Counter | `agent_id`, `route`       | Total inbound requests |
| `gateway_http_request_errors_total` | Counter | `status_code`, `agent_id` | 4xx and 5xx responses  |

Standard Go runtime and process metrics (`go_*`, `process_*`) are also included.

For request-level observability beyond these counters — policy decisions, plugin invocation timings, and per-request lifecycle — use the OpenTelemetry exporter; see [`splunk-hec-log-forwarding.md`](./splunk-hec-log-forwarding.md) and the gateway's `observability.mdx` for lifecycle event names and OTLP wiring.

## 1. The Metrics Port

The chart passes `config.metricsListenAddr` (default `:10001`) to the gateway as
`-metrics-listen`, and exposes its port as the container port `metrics`. With a
gateway that serves `/ready`, the readiness and liveness probes can use the same
port; see the chart README's Health Checks section. To use another port, set it
there:

```yaml
llm-gateway:
  config:
    metricsListenAddr: ":9090"
```

Don't set `-metrics-listen` in `args` or `LLM_GATEWAY_METRICS_LISTEN` in
`extraEnvVars`. The chart refuses to render either one when it sets a different
address. If you set the port one of those ways before, see
[Upgrading to config.metricsListenAddr](../README.md#upgrading-to-configmetricslistenaddr).

## 2. Expose the Metrics Port

The default `llm-gateway` Service only exposes the API port. You need to make the metrics port reachable by Prometheus. There are two approaches.

### Option A - Pod Annotations (Prometheus Auto-Discovery)

This works with a Prometheus deployment that uses the standard annotation-based pod scrape config. No additional Service is required. Set `prometheus.io/port` to the port in `config.metricsListenAddr`.

```yaml
llm-gateway:
  podAnnotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "10001"
    prometheus.io/path: "/metrics"
```

### Option B - Dedicated Metrics Service and ServiceMonitor

Create a separate Service that targets the metrics port, then point a `ServiceMonitor` at it.

**Service** (apply alongside the chart, or add to a `templates/` override):

```yaml
apiVersion: v1
kind: Service
metadata:
  name: guardian-llm-gateway-metrics
  labels:
    app.kubernetes.io/name: llm-gateway-metrics
spec:
  selector:
    app.kubernetes.io/name: llm-gateway
  ports:
    - name: metrics
      port: 10001
      targetPort: metrics
      protocol: TCP
```

**ServiceMonitor:**

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: guardian-llm-gateway
  labels:
    release: prometheus # must match your Prometheus operator's serviceMonitorSelector
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: llm-gateway-metrics
  endpoints:
    - port: metrics
      path: /metrics
      interval: 15s
```

Adjust `release:` to match the label your Prometheus operator uses to discover `ServiceMonitor` resources (`kubectl get prometheus -o yaml | grep serviceMonitorSelector`).

## 3. Verify Scraping

After deploying, confirm the endpoint responds:

```bash
kubectl port-forward deploy/<release>-llm-gateway 10001:10001
curl -s http://localhost:10001/metrics | grep gateway_
```

With another `config.metricsListenAddr`, forward its port instead of `10001`.

Expected output includes lines like:

```
# HELP gateway_http_requests_total Total inbound gateway requests labeled by agent and route.
# TYPE gateway_http_requests_total counter
gateway_http_requests_total{agent_id="agent:did:key:z...",route="/v1/anthropic_api/*"} 42
```

In the Prometheus UI, check **Status → Targets** and confirm the `guardian-llm-gateway` job shows `UP`.

## 4. Example PromQL Queries

**Request rate by route (5m window):**

```promql
sum by (route) (rate(gateway_http_requests_total[5m]))
```

**Error rate by status code:**

```promql
sum by (status_code) (rate(gateway_http_request_errors_total[5m]))
```

**Per-agent error ratio:**

```promql
sum by (agent_id) (rate(gateway_http_request_errors_total[5m]))
  /
sum by (agent_id) (rate(gateway_http_requests_total[5m]))
```
