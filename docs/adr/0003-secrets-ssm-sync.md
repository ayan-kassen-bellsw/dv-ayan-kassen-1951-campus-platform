# 0003. Secrets live in SSM SecureString and reach Pods through a sync step

- **Status:** Accepted, 2026-11-23 (Grafana added 2026-12-16)

## Context

Database passwords, the app `SECRET_KEY` and the Grafana admin password must live in a cloud secret manager. They must never be in git, images, Terraform state or CI logs. They must also be rotatable. Learner Lab cannot create IAM roles for service accounts (IRSA), and the cluster is k3s, not EKS.

## Decision

- Store every value as an **SSM Parameter Store SecureString** under `/dv-ayan-kassen-1951/platform/`. The keys are `postgres-password`, `admin-password`, `rw-password`, `ro-password`, `secret-key` and `grafana-admin-password`.
- [`ops/sync-platform-secrets.py`](../../ops/sync-platform-secrets.py) reads them with the operator's AWS session. It validates the password policy (16 or more characters, upper, lower and a digit; symbols optional, per the variant). It then server-side-applies three Kubernetes Secrets, each with only the keys its workload mounts. `--initialize` creates missing values once and never overwrites existing ones.
- Workloads read Secrets as files (`DB_PASSWORD_FILE`, `SECRET_KEY_FILE`, `GF_SECURITY_ADMIN_PASSWORD__FILE`, `DATA_SOURCE_PASS_FILE`, and `$__file{}` in the Grafana datasource).
- kubectl output is discarded, so API errors that echo request bodies never reach a terminal or CI log.

## Alternatives considered

| Option | Why not |
|---|---|
| External Secrets Operator | Needs AWS credentials inside the cluster: IRSA is unavailable, and static keys are forbidden |
| Values in Terraform variables | They would land in Terraform state |
| Sealed Secrets in git | The secret manager would no longer be the source of truth |

## Consequences

- Rotation: change the parameter, rerun the sync, then reconcile roles in the database Pod and restart the consumer. The steps are in [postgres.md](../postgres.md#roles-schema-and-rotation).
- The sync is a manual (or scheduled) step, not a controller. A rotated value reaches the cluster only when the sync runs, and the runbook says when.
