# Monitoring and alerts

Prometheus, Grafana and three exporters run inside the cluster, in the project namespace `dv-ayan-kassen-1951`. The manifests are in [`k8s/monitoring/base`](../k8s/monitoring/base).

| Component | What it measures | Where it runs |
|---|---|---|
| Prometheus `v3.17.0` | Scrapes every 15 s, evaluates the alert rules, keeps 3 days of data (768 MB cap) | Deployment, one replica, `emptyDir` |
| App `/metrics` | RED metrics: `http_requests_total`, `http_request_duration_seconds`, `db_up`, `items_total` | Every main and prod replica, discovered by Pod label |
| node-exporter `v1.13.1` | Node CPU, memory and root disk | DaemonSet on both k3s nodes |
| kube-state-metrics `v2.21.0` | Available replicas, HPA, restarts, Pod placement | Deployment |
| postgres-exporter `v0.21.1` | `pg_up`, connections, database size, connecting as the read-only `app_ro` | Deployment; the PostgreSQL NetworkPolicy admits it by label |
| Grafana `13.3.3` | Provisioned dashboard and datasources, served at `http://<server-ip>/grafana` | Deployment, admin password from SSM |

Prometheus discovers Pods through a namespaced Role, so it cannot see the rest of the cluster. kube-state-metrics has a read-only ClusterRole limited to the object kinds it reports.

## Dashboard

[`scholarship-platform.json`](../k8s/monitoring/base/dashboards/scholarship-platform.json) is provisioned read-only into the *Scholarship applications* folder and set as the home dashboard. It has these rows:

1. **RED.** Request rate by route, 5xx error rate with the 2 % line, and p95/p50 latency with the 600 ms line. Kubelet probes and scrapes are excluded.
2. **Kubernetes.** Available replicas next to HPA desired replicas, container restarts over 15 minutes, and Pods per node.
3. **Nodes.** CPU, memory and root disk usage on each node.
4. **Database.** `pg_up`, the app's own `db_up`, connections and size. It also shows the number of stored applications, read by SQL through the **Scholarship DB (app_ro)** datasource.
5. **Alerts.** Every pending and firing alert.

## Alert rules (variant thresholds)

[`alerts.yml`](../k8s/monitoring/base/alerts.yml), unit-tested by [`alerts.test.yml`](../k8s/monitoring/alerts.test.yml) in CI (`promtool test rules`):

| Alert | Expression (short) | For | Variant value |
|---|---|---|---|
| `ScholarshipHighErrorRate` | 5xx / all user requests over 5 min `> 2` % | 2m | `alert_error_rate_pct = 2` |
| `ScholarshipHighLatencyP95` | `histogram_quantile(0.95, …)` × 1000 `> 600` ms | 5m | `alert_p95_ms = 600` |
| `ScholarshipDatabaseDown` | `pg_up < 1` or the exporter is missing | 1m | – |
| `ScholarshipPodRestarting` | more than 2 restarts in 15 min | – | – |
| `NodeRootDiskAlmostFull` | root filesystem above 85 % | 10m | – |
| `ScrapeTargetDown` | any target `up == 0` | 5m | – |

The tests cover both sides of each threshold: 3 % errors fire and 1 % does not, and a p95 of 988 ms fires while 475 ms does not.

## Deploy

The nodes have no Internet route. Copy the six pinned images into the project ECR repository first. Run this from a workstation with Docker and an active lab session.

```bash
bash ops/mirror-images.sh "$(terraform -chdir=infra output -state="$STATE" -raw ecr_repository_url)"
```

Create the Grafana admin password in SSM and sync all Secrets. Existing values are kept, and a missing `grafana-admin-password` is created once.

```bash
python ops/sync-platform-secrets.py --initialize -- ssh -T "$SERVER" sudo /usr/local/bin/k3s kubectl
```

Then apply the stack on the server from the checkout. `ECR_REGISTRY` is the hostname part of `ecr_repository_url`.

```bash
sudo ECR_REGISTRY="$ECR_REGISTRY" bash ops/deploy-observability.sh apply
```

The same script applies Fluent Bit (see [logging](logging.md)). For local k3d use `OBS_MODE=local`, which uses the upstream images and prints logs to stdout.

## Access

- **Grafana:** `http://<server_public_ip>/grafana`, user `admin`. Read the password from SSM with `aws ssm get-parameter --with-decryption --name /dv-ayan-kassen-1951/platform/grafana-admin-password --query Parameter.Value --output text`.
- **Prometheus** has no public route. On the server, run `sudo k3s kubectl -n dv-ayan-kassen-1951 port-forward svc/dv-ayan-kassen-1951-prometheus 9090:9090`, then open the targets and alerts pages through an SSH tunnel (`ssh -L 9090:127.0.0.1:9090 …`).

## Fire an alert on purpose

All three drills below were run on the live cluster on 16 December 2026. The outputs are in [`docs/evidence/live-2026-12-16`](evidence/live-2026-12-16).

**Database down.** Scale PostgreSQL to 0 while generating traffic. `ScholarshipDatabaseDown` fires after 1 minute. `ScholarshipHighErrorRate` does **not** fire, and that is expected. `/readyz` checks the database, so every app replica turns unready and Traefik answers `503` itself. The requests never reach the app, so the app's own 5xx counter stays flat. `ScholarshipDatabaseDown` and `ScrapeTargetDown` cover this case ([db-drill.txt](evidence/live-2026-12-16/db-drill.txt)).

```bash
k="sudo /usr/local/bin/k3s kubectl -n dv-ayan-kassen-1951"
$k scale statefulset/dv-ayan-kassen-1951-postgres --replicas=0
# Prometheus → Alerts: ScholarshipDatabaseDown PENDING, then FIRING
$k scale statefulset/dv-ayan-kassen-1951-postgres --replicas=1
```

**Error rate above 2 %.** Make the app itself fail while it stays ready. Revoke `INSERT` on `items` from `app_rw`, then send a mix of `GET` and `POST /api/items`. Each POST returns 500, about half of the requests. `ScholarshipHighErrorRate` goes PENDING within 30 seconds and FIRING after its 2-minute `for`. `reconcile.sh` restores the declared grants ([error-drill.txt](evidence/live-2026-12-16/error-drill.txt)).

```bash
db="$k exec dv-ayan-kassen-1951-postgres-0 --"
$db psql -U postgres -d campus -c 'REVOKE INSERT ON items FROM app_rw;'
# GET and POST traffic for 4 minutes; every POST fails with 500
$db /opt/scholarship-db/reconcile.sh   # grants back; has_table_privilege(...) = t
```

**p95 above 600 ms and HPA at 70 %.** Saturate the 500m CPU limit with concurrent requests. p95 rises and the HPA (`averageUtilization: 70`) adds replicas up to 4. In the live run, 100 clients at about 230 requests/s took the HPA from 2 to 4 replicas at 321 % CPU. `ScholarshipHighLatencyP95` went FIRING with p95 between 800 and 900 ms. A `rollout restart` in the middle of the run produced no errors across 98,224 requests ([load-client.txt](evidence/live-2026-12-16/load-client.txt), [load-cluster.txt](evidence/live-2026-12-16/load-cluster.txt)).

```bash
hey -z 6m -c 60 "http://$IP/api/items?limit=100"
sudo k3s kubectl -n dv-ayan-kassen-1951 get hpa -w
```

## CI proof

- `test` job: `promtool check rules` and `promtool test rules alerts.test.yml`.
- `image` job: [`test-k8s-observability.sh`](../.github/scripts/test-k8s-observability.sh) deploys the stack on a two-node k3d cluster. It waits until Prometheus reports two or more app replicas, both nodes, kube-state-metrics and PostgreSQL as `up`. It checks that both variant rules are loaded and that Grafana serves the dashboard with healthy Prometheus and `app_ro` datasources. It also checks that anonymous Grafana access returns 401.
- `terraform` job: Trivy scans the rendered manifests. [Accepted exceptions](../.github/scripts/trivy-exceptions.rego) cover node-exporter's read-only host mounts and the Grafana datasource password reference (`$__file{…}`).
