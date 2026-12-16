# 0002. Fluent Bit ships pod logs to CloudWatch Logs through a private endpoint

- **Status:** Accepted, 2026-12-16
- **Variant:** `logging_stack = cloud-logging-fluentbit`

## Context

Logs from every Pod must end up in one searchable place. Investigating one failed request should take one `request_id` query. The nodes have no Internet route (ADR 0005), and Pods must not get cloud credentials.

## Decision

- Run a **Fluent Bit `5.2.2` DaemonSet** that tails `/var/log/containers/*.log` with the CRI parser. The kubernetes filter adds Pod metadata, and `Merge_Log` turns the app's JSON fields (`request_id`, `path`, `status`, `duration_ms`) into top-level fields.
- Ship the logs to the **CloudWatch Logs group `/dv-ayan-kassen-1951/k3s/pods`**, with **14-day retention** set by Terraform. Fluent Bit cannot create groups.
- Send traffic through a **VPC interface endpoint for `logs`**. Its policy only allows `CreateLogStream`, `DescribeLogStreams` and `PutLogEvents` on that group.
- **Credentials:** keep IMDSv2 with hop limit 1. Only Fluent Bit runs with `hostNetwork: true`, so only it can reach the node role (`LabRole`). Ordinary Pods stay without credentials. Trivy KSV-0009 is an accepted, documented exception for this single DaemonSet.

## Alternatives considered

| Option | Why not |
|---|---|
| Loki + Alloy in the cluster | Another stateful service on 2 GiB nodes, and not my variant |
| Raising IMDS hop limit to 2 | Every Pod could then read the node role's credentials |
| Static IAM user keys in a Secret | Learner Lab cannot create users, and the rubric forbids keys in Pods |
| NAT gateway for Internet egress | About $33/month plus data charges, and the platform would gain Internet egress it does not need |

## Consequences

- The interface endpoint costs about $0.01/hour (see [cost](../cost.md)).
- Fluent Bit runs as UID 0 with every capability dropped, because log files are root-owned 0640. Its root filesystem is read-only, and only `/var/log` (read-only) and its own state directory are mounted.
- If CloudWatch cannot be reached, records stay in the filesystem buffer and are retried 5 times.
