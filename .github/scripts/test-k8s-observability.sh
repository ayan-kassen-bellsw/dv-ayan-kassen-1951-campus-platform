#!/usr/bin/env bash
# k3d acceptance test for monitoring and logging (runs after the PostgreSQL and app tests).
# Proves: Prometheus scrapes the app, both nodes, kube-state-metrics and PostgreSQL; the variant
# alert rules are loaded; Grafana serves the dashboard and both datasources through Ingress;
# Fluent Bit enriches app logs so one request_id can be followed.
set -euo pipefail
umask 077

[[ $(kubectl config current-context) == "k3d-${K3D_TEST_CLUSTER:?Run with test-k3s.sh}" ]]
: "${K3D_INGRESS_URL:?Test cluster must expose Traefik on loopback}"
ns=dv-ayan-kassen-1951
k=(kubectl --namespace "$ns")
work=$(mktemp -d)
forward=
cleanup() {
  if [[ -n $forward ]]; then kill "$forward" 2>/dev/null || true; fi
  rm -rf -- "$work"
}
trap cleanup EXIT

# The cloud deployment receives this Secret from SSM through ops/sync-platform-secrets.py.
openssl rand -hex 24 | tr -d '\n' > "$work/admin-password"
"${k[@]}" get secret "$ns-postgres-credentials" -o jsonpath='{.data.ro-password}' | base64 -d > "$work/ro-password"
"${k[@]}" create secret generic "$ns-grafana-credentials" \
  --from-file="admin-password=$work/admin-password" --from-file="ro-password=$work/ro-password"

OBS_MODE=local bash ops/deploy-observability.sh apply

"${k[@]}" port-forward "service/$ns-prometheus" 19090:9090 > "$work/forward.log" 2>&1 &
forward=$!
prom=http://127.0.0.1:19090
curl -fsS --retry 30 --retry-all-errors --retry-delay 1 "$prom/-/ready" > /dev/null

# Traffic with a known request id, through Traefik like a real user.
trace="ci-trace-$(openssl rand -hex 6)"
curl -fsS -H "X-Request-Id: $trace" "$K3D_INGRESS_URL/api/items" > /dev/null
for _ in $(seq 20); do curl -fsS "$K3D_INGRESS_URL/api/items" > /dev/null; done

query() { curl -fsS --get --data-urlencode "query=$1" "$prom/api/v1/query"; }
targets_up() {
  curl -fsS "$prom/api/v1/targets?state=active" | jq -e '
    [.data.activeTargets[] | select(.health == "up") | .labels.job] as $up
    | ($up | map(select(. == "scholarship-app")) | length) >= 2
      and ($up | map(select(. == "node")) | length) == 2
      and ($up | index("kube-state-metrics")) and ($up | index("postgres")) and ($up | index("prometheus"))' > /dev/null
}
for attempt in $(seq 40); do
  if targets_up; then break; fi
  if (( attempt == 40 )); then
    curl -fsS "$prom/api/v1/targets?state=active" | jq '.data.activeTargets[] | {job: .labels.job, health, lastError}'
    exit 1
  fi
  sleep 3
done
echo 'Prometheus: app replicas, both nodes, kube-state-metrics and PostgreSQL are up.'

query 'max(pg_up{job="postgres"})' | jq -e '.data.result[0].value[1] == "1"' > /dev/null
query 'count(node_memory_MemTotal_bytes{job="node"})' | jq -e '.data.result[0].value[1] == "2"' > /dev/null
query "kube_deployment_status_replicas_available{deployment=\"$ns-app\"}" | jq -e '(.data.result[0].value[1] | tonumber) >= 2' > /dev/null
for _ in $(seq 20); do
  if query 'sum(http_requests_total{job="scholarship-app",route="/api/items"})' |
      jq -e '(.data.result[0].value[1] // "0" | tonumber) >= 21' > /dev/null; then break; fi
  sleep 3
done
query 'sum(http_requests_total{job="scholarship-app",route="/api/items"})' | jq -e '(.data.result[0].value[1] | tonumber) >= 21' > /dev/null
curl -fsS "$prom/api/v1/rules" | jq -e '
  [.data.groups[].rules[] | {name, query}] as $rules
  | any($rules[]; .name == "ScholarshipHighErrorRate" and (.query | test("> 2$")))
    and any($rules[]; .name == "ScholarshipHighLatencyP95" and (.query | test("> 600$")))
    and ($rules | length) >= 3' > /dev/null
echo 'Prometheus: DB, node, pod and request metrics present; error (2%) and p95 (600 ms) rules loaded.'

# Grafana through the public Ingress path, with the admin password from the Secret.
grafana() { curl -fsS -u "admin:$(cat "$work/admin-password")" "$K3D_INGRESS_URL/grafana$1"; }
for attempt in $(seq 30); do
  if grafana /api/health | jq -e '.database == "ok"' > /dev/null 2>&1; then break; fi
  (( attempt < 30 )) || exit 1
  sleep 2
done
grafana '/api/search?query=Scholarship' | jq -e 'any(.[]; .uid == "dv-ayan-kassen-1951-platform")' > /dev/null
grafana /api/datasources/uid/prometheus/health | jq -e '.status == "OK"' > /dev/null
grafana /api/datasources/uid/scholarship-db/health | jq -e '.status == "OK"' > /dev/null
code=$(curl -s -o /dev/null -w '%{http_code}' "$K3D_INGRESS_URL/grafana/api/search")
[[ $code == 401 ]]
echo 'Grafana: dashboard provisioned, Prometheus and app_ro PostgreSQL datasources healthy, anonymous access refused.'

# Fluent Bit prints enriched records in local mode; find our request id with its Pod metadata.
for attempt in $(seq 30); do
  "${k[@]}" logs -l app.kubernetes.io/name=fluent-bit --tail=-1 --prefix=false 2>/dev/null |
    grep -F "$trace" | grep '^{' > "$work/trace.jsonl" || true
  if jq -se --arg id "$trace" --arg ns "$ns" 'any(.[];
      .request_id == $id and .path == "/api/items" and .status == 200
      and .kubernetes.namespace_name == $ns and (.kubernetes.pod_name | startswith("dv-ayan-kassen-1951-app-")))' \
      "$work/trace.jsonl" > /dev/null 2>&1; then
    break
  fi
  if (( attempt == 30 )); then
    "${k[@]}" logs -l app.kubernetes.io/name=fluent-bit --tail=20 || true
    exit 1
  fi
  sleep 2
done
echo "Fluent Bit: request $trace traced to $(jq -sr '.[0].kubernetes.pod_name' "$work/trace.jsonl")."

# The operator health check must pass against the healthy cluster and fail against a dead URL.
bash ops/healthcheck.sh --cluster "$K3D_INGRESS_URL"
if bash ops/healthcheck.sh http://127.0.0.1:9 > /dev/null 2>&1; then
  echo 'healthcheck.sh reported success for an unreachable URL' >&2
  exit 1
fi
