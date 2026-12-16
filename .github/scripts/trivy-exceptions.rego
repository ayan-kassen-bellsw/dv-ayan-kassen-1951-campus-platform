package trivy

import rego.v1

# KSV-0109 flags the name of the validator and the ALTER ROLE ... PASSWORD
# statements in this reviewed script bundle. Values come from a mounted Secret.
# The Kustomize content hash changes when any bootstrap file changes.
ignore if {
    input.ID == "KSV-0109"
    startswith(input.Message, "ConfigMap 'dv-ayan-kassen-1951-postgres-bootstrap-kk8bbb26k8' in 'dv-ayan-kassen-1951' namespace ")
}

# KSV-0109 flags the Grafana datasource key "password". Its value is the reference
# $__file{/run/grafana/ro-password}; Grafana reads the real password from the mounted Secret.
ignore if {
    input.ID == "KSV-0109"
    startswith(input.Message, "ConfigMap 'dv-ayan-kassen-1951-grafana-datasources-")
}

# KSV-0009: Fluent Bit uses the host network so that only this log shipper can reach the
# node's instance metadata (IMDSv2 hop limit 1) and sign CloudWatch Logs requests with the
# node role. Application pods still cannot obtain cloud credentials. No other workload may.
ignore if {
    input.ID == "KSV-0009"
    input.Message == "DaemonSet 'dv-ayan-kassen-1951-fluent-bit' should not set 'spec.template.spec.hostNetwork' to true"
}

# KSV-0121: node-exporter needs read-only host /proc, /sys and / to report node CPU, memory
# and root-disk usage. The container runs as nobody, drops all capabilities and mounts them read-only.
ignore if {
    input.ID == "KSV-0121"
    startswith(input.Message, "daemonset dv-ayan-kassen-1951-node-exporter in dv-ayan-kassen-1951 namespace ")
}
