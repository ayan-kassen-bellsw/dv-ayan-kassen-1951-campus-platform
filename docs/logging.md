# Central logging: Fluent Bit → CloudWatch Logs

Variant `logging_stack = cloud-logging-fluentbit`.

```
app / postgres / traefik / … containers ──stdout──▶ /var/log/containers/*.log (each node)
        Fluent Bit DaemonSet (tail + cri parser + kubernetes filter, Merge_Log)
        ──HTTPS via VPC interface endpoint com.amazonaws.us-east-1.logs──▶
CloudWatch Logs group /dv-ayan-kassen-1951/k3s/pods (retention 14 days, Terraform)
```

- **Every Pod's logs on both nodes**, including the app, PostgreSQL, Traefik, CoreDNS, the exporters and Grafana, go to one log group. Each container gets its own stream, `node-<namespace>.<pod>.<container>`.
- **Structured fields.** The app logs one JSON line per request. Fluent Bit's `Merge_Log` turns `request_id`, `method`, `path`, `status` and `duration_ms` into top-level fields, next to `kubernetes.pod_name`, `kubernetes.host` and labels.
- **No keys and no Internet.** The nodes keep IMDSv2 with hop limit 1. Fluent Bit runs on the host network, so it alone can sign requests with the node role (`LabRole` in Learner Lab). Application Pods still cannot reach instance credentials. The interface endpoint policy only allows writes to this one log group. This is the accepted Trivy exception KSV-0009, see [ADR 0002](adr/0002-logging-fluent-bit-cloudwatch.md).
- **Terraform** ([`infra/logging.tf`](../infra/logging.tf)) creates the log group, its retention, the endpoint and, in standard accounts, the node-role permissions. Fluent Bit has `auto_create_group Off`, so retention cannot be bypassed.

## Retention: 14 days

`log_retention_days = 14` (allowed: 1, 3, 5, 7, 14, 30). Fourteen days covers:
- two weekly reviews of an incident and its follow-up;
- the 7-day PostgreSQL backup window (`backup_retention_days = 7`), so the logs from before the oldest restorable backup are still there during a restore;
- a small Learner Lab budget: about 100 MB/day of logs is roughly $0.05/day ingest plus cents of storage.

Prometheus keeps metrics for 3 days, because metrics are for live alerting and logs are for investigation.

## Follow one request_id

Every response carries `x-request-id`. A client can also send its own:

```bash
curl -s -D - -H 'X-Request-Id: demo-trace-0001' "http://$IP/api/items" -o /dev/null | grep -i x-request-id
```

**CloudWatch Logs Insights** (log group `/dv-ayan-kassen-1951/k3s/pods`):

```
fields @timestamp, kubernetes.pod_name, kubernetes.host, method, path, status, duration_ms
| filter request_id = "demo-trace-0001"
| sort @timestamp asc
```

The same query from the CLI:

```bash
q=$(aws logs start-query --region us-east-1 --log-group-name /dv-ayan-kassen-1951/k3s/pods \
  --start-time $(( $(date +%s) - 3600 )) --end-time $(date +%s) \
  --query-string 'fields @timestamp, kubernetes.pod_name, path, status, duration_ms | filter request_id = "demo-trace-0001"' \
  --query queryId --output text)
sleep 5; aws logs get-query-results --region us-east-1 --query-id "$q"
```

Errors of all kinds can be listed with `filter status >= 500 | stats count() by kubernetes.pod_name, path`.

## Deploy and verify

`ops/deploy-observability.sh apply` deploys Fluent Bit together with monitoring (see [monitoring](monitoring.md#deploy)). Check it on the server with:

```bash
sudo k3s kubectl -n dv-ayan-kassen-1951 rollout status daemonset/dv-ayan-kassen-1951-fluent-bit
sudo k3s kubectl -n dv-ayan-kassen-1951 logs -l app.kubernetes.io/name=fluent-bit --tail=20
aws logs describe-log-streams --region us-east-1 --log-group-name /dv-ayan-kassen-1951/k3s/pods \
  --order-by LastEventTime --descending --max-items 5
```

In CI, the k3d test uses the [local overlay](../k8s/logging/local). It runs the same tail, parser and kubernetes filter, but prints records to stdout instead of CloudWatch. It sends a request with a random `X-Request-Id` and checks that Fluent Bit emitted the record with that `request_id`, path, status and the app Pod's namespace and name.
