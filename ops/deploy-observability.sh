#!/usr/bin/env bash
# Render or apply the monitoring (Prometheus, Grafana, exporters) and logging (Fluent Bit) stacks.
#   OBS_MODE=cloud (default): images from the project ECR mirror, pod logs to CloudWatch Logs.
#                             Requires ECR_REGISTRY=<account>.dkr.ecr.us-east-1.amazonaws.com
#   OBS_MODE=local:           upstream images and stdout log output, for k3d tests.
set +x
set -euo pipefail
umask 077

namespace=dv-ayan-kassen-1951
repository=dv-ayan-kassen-1951-scholarship-applications
if command -v kubectl >/dev/null 2>&1; then
  kube=(kubectl)
else
  kube=(/usr/local/bin/k3s kubectl)
fi
if [[ $# != 1 || ! $1 =~ ^(render|apply)$ ]]; then
  echo 'Usage: [OBS_MODE=cloud|local] [ECR_REGISTRY=...] ops/deploy-observability.sh render|apply' >&2
  exit 2
fi
mode=${OBS_MODE:-cloud}
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp -R "$repo/k8s/monitoring" "$work/monitoring"
cp -R "$repo/k8s/logging" "$work/logging"

case $mode in
  local)
    printf 'resources: [monitoring/base, logging/local]\n' > "$work/kustomization.yaml" ;;
  cloud)
    : "${ECR_REGISTRY:?Set ECR_REGISTRY to the registry hostname from the ecr_repository_url output}"
    if [[ ! $ECR_REGISTRY =~ ^[0-9]{12}\.dkr\.ecr\.us-east-1\.amazonaws\.com$ ]]; then
      echo 'ECR_REGISTRY must be the private ECR hostname in us-east-1' >&2
      exit 2
    fi
    {
      echo 'resources: [monitoring/base, logging/base]'
      echo 'patches:'
      for kind in Deployment DaemonSet; do
        # Only monitoring and logging objects are rendered here, so every workload needs the pull Secret.
        echo "  - target: {kind: $kind}"
        echo '    patch: |-'
        echo '      - op: add'
        echo '        path: /spec/template/spec/imagePullSecrets'
        echo '        value: [{name: dv-ayan-kassen-1951-ecr-pull}]'
      done
      echo 'images:'
      while read -r name upstream; do
        [[ -z $name || $name == \#* ]] && continue
        echo "  - {name: \"${upstream%:*}\", newName: \"$ECR_REGISTRY/$repository\", newTag: \"mirror-$name-${upstream##*:}\"}"
      done < "$repo/ops/observability-images.txt"
    } > "$work/kustomization.yaml" ;;
  *) echo 'OBS_MODE must be cloud or local' >&2; exit 2 ;;
esac

"${kube[@]}" kustomize "$work" > "$work/rendered.yaml"
if [[ $1 == render ]]; then
  cat "$work/rendered.yaml"
  exit 0
fi
"${kube[@]}" get secret -n "$namespace" dv-ayan-kassen-1951-grafana-credentials -o name >/dev/null ||
  { echo 'Run ops/sync-platform-secrets.py first: the Grafana Secret is missing' >&2; exit 1; }
"${kube[@]}" apply -f "$work/rendered.yaml"
for workload in deployment/dv-ayan-kassen-1951-prometheus deployment/dv-ayan-kassen-1951-grafana \
    deployment/dv-ayan-kassen-1951-kube-state-metrics deployment/dv-ayan-kassen-1951-postgres-exporter \
    daemonset/dv-ayan-kassen-1951-node-exporter daemonset/dv-ayan-kassen-1951-fluent-bit; do
  "${kube[@]}" -n "$namespace" rollout status "$workload" --timeout=5m
done
