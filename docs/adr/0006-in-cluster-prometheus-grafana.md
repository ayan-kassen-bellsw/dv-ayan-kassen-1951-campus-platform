# 0006. Plain-manifest Prometheus and Grafana inside the cluster

- **Status:** Accepted, 2026-12-16
- **Variant:** `alert_error_rate_pct = 2`, `alert_p95_ms = 600`

## Context

Monitoring must scrape the app, the nodes and the database, show RED, pod, node and database panels, and alert on the variant thresholds. The cluster has about 4 GiB of RAM in total.

## Decision

- Use plain Kustomize manifests ([`k8s/monitoring/base`](../../k8s/monitoring/base)) instead of the kube-prometheus-stack Helm chart. Components: Prometheus with a namespaced Role, node-exporter, kube-state-metrics with namespaced resources only, postgres-exporter connecting as `app_ro`, and Grafana.
- Prometheus keeps 3 days of data in an `emptyDir` capped at 768 MB. Losing history on reschedule is acceptable, because logs (14 days) are the long-term record.
- Alert rules are unit-tested with `promtool test rules` in CI on both sides of each threshold.
- Grafana is served at `/grafana` on the existing Traefik address. The admin password comes from SSM, and anonymous access is off. A PostgreSQL datasource uses `app_ro` for reporting.

## Alternatives considered

| Option | Why not |
|---|---|
| kube-prometheus-stack (Helm) | The operator plus Alertmanager, CRDs and many images need well over 1 GiB |
| Amazon Managed Prometheus / Grafana | Not available in Learner Lab |
| CloudWatch Container Insights | Costs money per metric and does not provide the required RED dashboard JSON |

## Consequences

- There is no Alertmanager. Alerts are visible in Prometheus and Grafana, not delivered by mail or chat. That would be the next step.
- Upgrading a component means bumping its tag in the manifest and in the mirror list.
