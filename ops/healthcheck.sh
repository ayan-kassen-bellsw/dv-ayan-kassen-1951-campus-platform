#!/usr/bin/env bash
# Health check for the scholarship applications platform.
#   ops/healthcheck.sh http://<server-public-ip>            HTTP checks through the public Ingress
#   ops/healthcheck.sh --cluster http://<server-public-ip>  plus kubectl checks (run on the k3s server)
# Exit codes: 0 healthy, 1 at least one check failed, 2 usage error.
set -euo pipefail

usage() {
  echo 'Usage: ops/healthcheck.sh [--cluster] BASE_URL' >&2
  echo '  BASE_URL  public Ingress origin, e.g. http://203.0.113.10 (no trailing slash)' >&2
  echo '  --cluster also check nodes, Deployments, PostgreSQL and monitoring with kubectl' >&2
  exit 2
}
cluster=false
if [[ ${1:-} == --cluster ]]; then cluster=true; shift; fi
(( $# == 1 )) || usage
base=${1%/}
[[ $base =~ ^https?://[^/[:space:]]+$ ]] || usage
for tool in curl jq; do
  command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 2; }
done

namespace=dv-ayan-kassen-1951
failures=0
check() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then
    printf 'OK    %s\n' "$name"
  else
    printf 'FAIL  %s\n' "$name"
    failures=$((failures + 1))
  fi
}
http_json() { curl -fsS --max-time 5 "$base$1"; }

check 'liveness  GET /healthz returns 200' http_json /healthz
check 'readiness GET /readyz: database and storage reachable' \
  bash -c "curl -fsS --max-time 5 '$base/readyz' | jq -e '.ready and .checks.db and .checks.storage'"
check 'info      GET /info reports a git SHA and PostgreSQL' \
  bash -c "curl -fsS --max-time 5 '$base/info' | jq -e '(.git_sha | length) == 40 and .db_engine == \"postgresql\"'"
check 'policy    a 15-character password is rejected (minimum 16)' \
  bash -c "curl -fsS --max-time 5 --json '{\"password\":\"Abcdefgh1234567\"}' '$base/api/admin/check-password' | jq -e '.ok == false'"
check 'metrics   GET /metrics exposes http_requests_total' \
  bash -c "curl -fsS --max-time 5 '$base/metrics' | grep -q '^http_requests_total'"

if $cluster; then
  if command -v kubectl >/dev/null 2>&1; then kube=(kubectl); else kube=(sudo /usr/local/bin/k3s kubectl); fi
  k=("${kube[@]}" -n "$namespace")
  check 'cluster   both k3s nodes are Ready' bash -c \
    "$(printf '%q ' "${kube[@]}") get nodes -o json | jq -e '[.items[] | select(any(.status.conditions[]; .type == \"Ready\" and .status == \"True\"))] | length == 2'"
  check 'cluster   app Deployment has >= 2 available replicas' bash -c \
    "$(printf '%q ' "${k[@]}") get deployment $namespace-app -o json | jq -e '.status.availableReplicas >= 2'"
  check 'cluster   PostgreSQL StatefulSet is ready' bash -c \
    "$(printf '%q ' "${k[@]}") get statefulset $namespace-postgres -o json | jq -e '.status.readyReplicas == 1'"
  # Monitoring and logging are checked once they are deployed (ops/deploy-observability.sh).
  for workload in deployment/$namespace-prometheus deployment/$namespace-grafana daemonset/$namespace-fluent-bit; do
    if "${k[@]}" get "$workload" -o name >/dev/null 2>&1; then
      check "cluster   $workload rolled out" "${k[@]}" rollout status "$workload" --timeout=10s
    else
      printf 'SKIP  cluster   %s is not deployed\n' "$workload"
    fi
  done
  if "${k[@]}" get "deployment/$namespace-grafana" -o name >/dev/null 2>&1; then
    check 'grafana   GET /grafana/api/health reports its database ok' \
      bash -c "curl -fsS --max-time 5 '$base/grafana/api/health' | jq -e '.database == \"ok\"'"
  fi
fi

if (( failures )); then
  echo "$failures check(s) failed. See the Troubleshooting section in README.md." >&2
  exit 1
fi
echo 'All checks passed.'
