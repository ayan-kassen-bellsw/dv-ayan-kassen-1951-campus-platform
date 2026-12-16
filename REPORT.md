# CSS4003 — Final Project Report — Scholarship applications

> Draft kept in the repo. Items marked **TODO (live)** need a screenshot or command output from a running Learner Lab session. Export to PDF when complete.

| | |
|---|---|
| Student | Ayan Kassen, *student ID* |
| Repository | https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform |
| Final commit / tag | `final` → *SHA* |
| Track | AWS — AWS Academy Learner Lab (`us-east-1`) |
| Demo video | *link* |
| Live URL (if still running) | `http://<server_public_ip>/`, Grafana `/grafana` |

## 0. My variant

| Field | My value | Where it is applied (file / screenshot) |
|---|---|---|
| theme | Scholarship applications | [`k8s/app/base/kustomization.yaml`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/kustomization.yaml) `APP_NAME`, README title |
| resource_prefix | dv-ayan-kassen-1951 | [`infra/variables.tf`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/variables.tf), every k8s object name |
| vpc_cidr | 10.56.0.0/16 | [`infra/network.tf`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/network.tf), CI [plan check](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/check-network-plan.jq) |
| db_engine | postgresql | [`k8s/postgres/statefulset.yaml`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/statefulset.yaml) (PostgreSQL 17) |
| clickhouse_required | no | `CLICKHOUSE_URL` unset |
| cluster | k3s-2-nodes | [`infra/compute.tf`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/compute.tf), [nodes Ready](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/k3s-ready.json) |
| logging_stack | cloud-logging-fluentbit | [`k8s/logging`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/main/k8s/logging), [`infra/logging.tf`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/logging.tf) |
| password_min_length | 16 | [DB validator](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/validate-passwords.sh), app `PASSWORD_MIN_LENGTH`, CI password job |
| password_require_symbol | no | `PASSWORD_REQUIRE_SYMBOL=false` in [deployment.yaml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/deployment.yaml) |
| hpa_cpu_target | 70 | [`hpa.yaml`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/hpa.yaml) |
| alert_error_rate_pct | 2 | [`alerts.yml`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/base/alerts.yml) + [tests](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/alerts.test.yml) |
| alert_p95_ms | 600 | same |
| backup_cron_utc | 56 4 * * * | [backup timer](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/host/dv-ayan-kassen-1951-postgres-backup.timer) `OnCalendar=*-*-* 04:56:00 UTC` |
| backup_retention_days | 7 | [`infra/backups.tf`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/backups.tf) lifecycle `days = 7` |

## 1. Architecture

See the diagram in the [README](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform#architecture). Traefik on the k3s server (public subnet) is the only public entry point. Application replicas run on both nodes. PostgreSQL runs as a StatefulSet on the private agent. Nodes reach ECR, S3 and CloudWatch Logs only through VPC endpoints, with no NAT and no Internet route. CI builds and scans each change, publishes the tested image to ECR by SHA, and the server deploys it. Secrets come from SSM through a sync step.

## 2. Linux operations

- Scripts: [`ops/backup.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/backup.sh), [`ops/restore.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/restore.sh), [`ops/healthcheck.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/healthcheck.sh). All use `set -euo pipefail`, print usage and exit non-zero on failure. The healthcheck is exercised in CI against a healthy cluster and a dead URL.
- Schedule: systemd timer `04:56 UTC` with `Persistent=true` ([recorded next run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-backup-restore.json)). **TODO (live):** `systemctl list-timers` output.
- VM bootstrap: [`infra/bootstrap/cloud-init.sh.tftpl`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/bootstrap/cloud-init.sh.tftpl), user data rendered by Terraform.
- Troubleshooting: [README](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform#troubleshooting-the-app-is-down).

## 3. Git workflow

- Branch protection: **TODO (live):** screenshot of the `main` rule (PR required, required checks, no force-push).
- PRs: [closed PRs](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/pulls?q=is%3Apr+is%3Aclosed).
- Releases: [Releases](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases) + [CHANGELOG](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/CHANGELOG.md).
- gitleaks on full history: `secrets` job in every [CI run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/actions/workflows/ci.yml) (`gitleaks git --log-opts="--all HEAD"`).

## 4. Cloud & network

- VPC `10.56.0.0/16`, public `10.56.1.0/24`, private `10.56.2.0/24`. Asserted on every PR by [`check-network-plan.jq`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/check-network-plan.jq).
- Firewall rules: [README table](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform#aws-network). Only 80 and 443 are open from 0.0.0.0/0. SSH stays closed and is opened only as a temporary /32 rule when needed.
- DB not public: **TODO (live):** `psql -h <server_public_ip> -p 5432` and `nc -vz <ip> 5432` from the laptop time out.
- No keys on VMs: **TODO (live):** `aws sts get-caller-identity` on a node shows `assumed-role/LabRole/i-…`, and `ls ~/.aws` finds nothing.

## 5. Docker & registry

- [Dockerfile](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/Dockerfile): multi-stage, UID 10001. Size: **TODO** (`docker image ls campus-app:dev`).
- ECR tags: full git SHA, `deploy-main-<run>-<sha>`, semver. [ECR guide](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/ecr.md), [private pull evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/ecr-private-agent.txt).

## 6. Orchestration

- Cluster: [k3s-ready.json](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/k3s-ready.json). **TODO (live):** `kubectl get nodes -o wide`.
- Manifests: [`k8s/`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/main/k8s). Probes and limits are in [deployment.yaml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/deployment.yaml).
- Rolling update with zero errors and rollback: proven on every PR by [`test-k8s-app.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/test-k8s-app.sh). **TODO (live):** the same under `hey`.
- HPA 70 % under load, and the node drill (`kubectl drain` of the agent): **TODO (live)**, steps in [monitoring.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/monitoring.md#fire-an-alert-on-purpose).

## 7. Database

- PostgreSQL 17 StatefulSet with a PVC on the private agent: [postgres.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/postgres.md), [evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-k3s.json).
- Roles: [`schema.sql`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/schema.sql). `app_ro` cannot INSERT and `app_rw` cannot DROP, both proven in [`test-k8s-postgres.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/test-k8s-postgres.sh).
- Password policy in the DB ([validator](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/validate-passwords.sh), SCRAM-SHA-256) and through `/api/admin/check-password` (CI: 15 characters rejected, 16 accepted).
- Backups and restore: [postgres-backups.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/postgres-backups.md), [restore evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-backup-restore.json).

## 8. Secret management

- SSM SecureString `/dv-ayan-kassen-1951/platform/*` → [`sync-platform-secrets.py`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/sync-platform-secrets.py) → Kubernetes Secrets → `*_FILE` ([ADR 0003](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0003-secrets-ssm-sync.md)).
- Rotation: **TODO (live):** rotate `ro-password` (or `rw-password`), sync, reconcile, then show Grafana's app_ro datasource or the app still working.

## 9. Security checks (CI gates)

| Gate | Tool | Workflow file | Blocking? |
|---|---|---|---|
| Secrets | gitleaks 8.30.1 (full history) | [ci.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/ci.yml) `secrets` | yes |
| Image | Trivy, HIGH/CRITICAL | `image` | yes |
| Dependencies | pip-audit `--strict` | `dependencies` | yes |
| IaC | `trivy config` on Terraform (standard + Learner Lab) and rendered manifests | `terraform` | yes |
| Password policy | [compose-smoke.sh](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/compose-smoke.sh) + k3d test call `/api/admin/check-password` | `image` | yes |
| Alert thresholds | `promtool test rules` | `test` | yes |

Blocked PR: PR #9's [failed run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/actions/runs?query=branch%3Afeat%2Fpostgres-backups) and its fix.
Accepted exceptions: [`trivy-exceptions.rego`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/trivy-exceptions.rego). It covers bootstrap SQL placeholders, Grafana's `$__file{}` password reference, Fluent Bit hostNetwork (only path to the node role) and node-exporter's read-only host mounts.

## 10. Monitoring

[monitoring.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/monitoring.md), [dashboard JSON](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/base/dashboards/scholarship-platform.json), [alerts](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/base/alerts.yml).
**TODO (live):** Prometheus targets page, dashboard screenshot, `ScholarshipHighErrorRate` FIRING after scaling PostgreSQL to 0.

## 11. Logging

Fluent Bit → CloudWatch Logs `/dv-ayan-kassen-1951/k3s/pods`, 14 days ([why](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/logging.md#retention-14-days)). The request_id query is in [logging.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/logging.md#follow-one-request_id). **TODO (live):** Logs Insights result.

## 12. CI/CD

Workflows: [ci.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/ci.yml), [publish.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/publish.yml), [release-prod.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/release-prod.yml). Rollback: README. Cloud auth: a short-lived ECR password in the `ecr-publish` environment, renewed per lab session by [`refresh-ecr-publisher.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/refresh-ecr-publisher.sh). This is a documented Learner Lab limitation, because the lab cannot create an OIDC role. The cluster pulls with its instance role. **TODO (live):** a tag release run with approval.

## 13. Infrastructure as code

[`infra/`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/main/infra) (VPC, subnets, SGs, 2 EC2, ECR, VPC endpoints, S3 bootstrap and backups with lifecycle, KMS, CloudWatch log group). Offline plan and `terraform test` run on every PR. State is local, outside git (`.gitignore`), see [learner-lab.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/learner-lab.md#select-the-state-and-inputs). **TODO (live):** clean plan after apply, destroy and apply again.

## 14. Decisions (ADRs)

| # | Decision | Alternatives considered | Why |
|---|---|---|---|
| [0001](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0001-k3s-two-nodes-on-ec2.md) | k3s on two t3.small | EKS, single node, kubeadm | Learner Lab IAM limits and cost; real failover target |
| [0002](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0002-logging-fluent-bit-cloudwatch.md) | Fluent Bit → CloudWatch via endpoint | Loki, hop limit 2, static keys, NAT | Variant; no creds in app pods; no egress |
| [0003](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0003-secrets-ssm-sync.md) | SSM + sync script | ESO, TF vars, Sealed Secrets | No IRSA in Learner Lab; secrets not in state |
| [0004](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0004-postgres-backups-s3-systemd.md) | pg_dump → S3 by systemd timer | CronJob, EBS snapshots, PITR | No creds in pods; logical, verifiable restores |
| [0005](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0005-private-nodes-ecr-mirror.md) | No NAT, ECR mirror | NAT, public nodes | Least privilege; ~$33/month saved |
| [0006](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0006-in-cluster-prometheus-grafana.md) | Plain-manifest Prometheus and Grafana | kube-prometheus-stack, managed services | Fits in 2 GiB nodes; unit-tested rules |

## 15. Cost and teardown

[cost.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/cost.md): about $0.08/hour, about $10 for the actual Learner Lab usage. **TODO (live):** `terraform destroy` output and date.

## 16. Reflection

- Hardest part: running a private cluster without NAT. Bootstrap files, images, backups and logs each needed their own VPC endpoint, plus a way to give log shipping credentials without exposing them to app Pods.
- Next with more time: Alertmanager with notifications, HTTPS through cert-manager, External Secrets Operator in a standard account with IRSA, and remote Terraform state in S3 with locking.
