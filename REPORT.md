# CSS4003 — Final Project Report — Scholarship applications

| | |
|---|---|
| Student | Ayan Kassen, s23067358 |
| Repository | https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform |
| Final commit / tag | Production release [`v0.2.0`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases/tag/v0.2.0) → `29b5c05`; submitted commit: tag [`final`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/final) |
| Track | AWS — AWS Academy Learner Lab (`us-east-1`) |
| Demo video | [Google Drive](https://drive.google.com/drive/folders/1pnHi7D55RrjaAfFhXbkFyRjC3kntLhJo?usp=sharing) |
| Live URL | Offline since the teardown after the defence (section 15). It was http://52.91.19.194/, Grafana at `/grafana` |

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
- Schedule: systemd timer `04:56 UTC` with `Persistent=true` ([recorded next run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-backup-restore.json)). Live on 16 Dec 2026: timer enabled and active, next run `Thu 2026-12-17 04:56:00 UTC`. The last run uploaded `postgresql/campus-20261216T165225Z-….dump` and S3 acknowledged it. S3 lifecycle: 7 days on `postgresql/` ([agent-backup-and-keys.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/agent-backup-and-keys.txt)).
- VM bootstrap: [`infra/bootstrap/cloud-init.sh.tftpl`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/infra/bootstrap/cloud-init.sh.tftpl), user data rendered by Terraform.
- Troubleshooting: [README](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform#troubleshooting-the-app-is-down).

## 3. Git workflow

- Branch protection on `main`: PR required, 5 required checks (`test`, `secrets`, `dependencies`, `image`, `terraform`), branch must be up to date, rules apply to admins, no force-push or deletion. The `prod` environment requires a reviewer. [screenshot 1](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/branch-protection-1.png), [screenshot 2](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/branch-protection-2.png), [API output](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/branch-protection.txt).
- PRs: [closed PRs](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/pulls?q=is%3Apr+is%3Aclosed).
- Releases: [Releases](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases) + [CHANGELOG](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/CHANGELOG.md).
- gitleaks on full history: `secrets` job in every [CI run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/actions/workflows/ci.yml) (`gitleaks git --log-opts="--all HEAD"`).

## 4. Cloud & network

- VPC `10.56.0.0/16`, public `10.56.1.0/24`, private `10.56.2.0/24`. Asserted on every PR by [`check-network-plan.jq`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/check-network-plan.jq).
- Firewall rules: [README table](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform#aws-network). Only 80 and 443 are open from 0.0.0.0/0. SSH stays closed and is opened only as a temporary /32 rule when needed.
- DB not public: from the laptop, `nc -vz 32.202.14.79 5432` and port 22 time out and port 80 connects. The agent has no public IP (`10.56.2.10`, private subnet) ([db-not-public.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/db-not-public.txt)).
- No keys on VMs: neither node has a credentials file (`~/.aws` holds only the CLI cache) or AWS keys in its environment. Identity comes from IMDSv2: `instance-profile/LabInstanceProfile`, role `LabRole`. The agent's own request `s3:ListBucket` on the backup bucket is **denied** by the endpoint policy, because nodes may only write backups. App Pods cannot reach IMDS (hop limit 1, `TimeoutError`). STS has no VPC endpoint, so `aws sts get-caller-identity` cannot run on the nodes ([agent](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/agent-backup-and-keys.txt), [server](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/cluster-state.txt)).

## 5. Docker & registry

- [Dockerfile](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/Dockerfile): multi-stage, UID 10001. Size: **341 MB** on disk, 85 MB compressed (`docker image ls campus-app:dev`), user `app` ([image-size.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/image-size.txt)).
- ECR tags: full git SHA, `deploy-main-<run>-<sha>`, semver. [ECR guide](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/ecr.md), [private pull evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/ecr-private-agent.txt).

## 6. Orchestration

- Cluster: [k3s-ready.json](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/k3s-ready.json). Live: both nodes `Ready`, `v1.37.2+k3s1` ([cluster-state.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/cluster-state.txt)).
- Manifests: [`k8s/`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/main/k8s). Probes and limits are in [deployment.yaml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/deployment.yaml).
- Rolling update with zero errors and rollback: proven on every PR by [`test-k8s-app.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/test-k8s-app.sh). Live under load: during a `rollout restart`, 100 concurrent clients sent 98,224 requests with **0 errors** ([load-client.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/load-client.txt)).
- HPA 70 % under load: 2 → 4 replicas at 321 % CPU ([load-cluster.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/load-cluster.txt)). Node drill: `kubectl drain` of the agent moved the app, Grafana, kube-state-metrics and the exporter to the server. PostgreSQL stayed `Pending` because its local-path volume is pinned to the agent. Without the database the app is not ready, so the public probe saw **2 min 16 s** of 500/timeout/503. It returned to 200 **11 s** after `uncordon` ([drain-drill.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/drain-drill.txt), [drain-probe.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/drain-probe.txt)). The single database replica is the known single point of failure ([ADR 0001](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0001-k3s-two-nodes-on-ec2.md)). The drill also showed there was no PodDisruptionBudget. One now keeps at least one app replica during a drain ([pdb.yaml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/app/base/pdb.yaml)).

## 7. Database

- PostgreSQL 17 StatefulSet with a PVC on the private agent: [postgres.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/postgres.md), [evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-k3s.json).
- Roles: [`schema.sql`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/schema.sql). `app_ro` cannot INSERT and `app_rw` cannot DROP, both proven in [`test-k8s-postgres.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/test-k8s-postgres.sh).
- Password policy in the DB ([validator](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/postgres/validate-passwords.sh), SCRAM-SHA-256) and through `/api/admin/check-password` (CI: 15 characters rejected, 16 accepted).
- Backups and restore: [postgres-backups.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/postgres-backups.md), [restore evidence](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/postgres-backup-restore.json).

## 8. Secret management

- SSM SecureString `/dv-ayan-kassen-1951/platform/*` → [`sync-platform-secrets.py`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/sync-platform-secrets.py) → Kubernetes Secrets → `*_FILE` ([ADR 0003](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/adr/0003-secrets-ssm-sync.md)).
- Rotation, live: all six SecureStrings went from version 1 to 2 (values never printed). Then: sync, wait until the new revision is projected (about 45 s), `reconcile.sh` re-keys `postgres`, `admin`, `app_rw` and `app_ro`, and the app, Grafana and the exporter are restarted. Afterwards `/readyz` returned 200, Grafana login with the new password returned 200, the `app_ro` datasource reported `Database Connection OK`, and `pg_up` was 1 ([rotation.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/rotation.txt)).

## 9. Security checks (CI gates)

| Gate | Tool | Workflow file | Blocking? |
|---|---|---|---|
| Secrets | gitleaks 8.30.1 (full history) | [ci.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/ci.yml) `secrets` | yes |
| Image | Trivy, HIGH/CRITICAL | `image` | yes |
| Dependencies | pip-audit `--strict` | `dependencies` | yes |
| IaC | `trivy config` on Terraform (standard + Learner Lab) and rendered manifests | `terraform` | yes |
| Password policy | [compose-smoke.sh](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/compose-smoke.sh) + k3d test call `/api/admin/check-password` | `image` | yes |
| Alert thresholds | `promtool test rules` | `test` | yes |

Blocked PR: PR #9's [failed run](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/actions/runs/45122603455) and its fix.
Accepted exceptions: [`trivy-exceptions.rego`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/scripts/trivy-exceptions.rego). It covers bootstrap SQL placeholders, Grafana's `$__file{}` password reference, Fluent Bit hostNetwork (only path to the node role) and node-exporter's read-only host mounts.

## 10. Monitoring

[monitoring.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/monitoring.md), [dashboard JSON](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/base/dashboards/scholarship-platform.json), [alerts](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/k8s/monitoring/base/alerts.yml).
Live drills ([monitoring.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/monitoring.md#fire-an-alert-on-purpose)):

- Grafana dashboard after the rebuild, 30-minute window with a short load (≈40 req/s, 0 errors). Screenshots: [RED](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/grafana-1-red.jpg), [Kubernetes](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/grafana-2-kubernetes.jpg), [nodes](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/grafana-3-nodes.jpg), [PostgreSQL](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/grafana-4-postgres.jpg). The 5xx panel shows *No data* because no 5xx response occurred in that window. The p95 panel shows the server-side value (about 5 ms); the client measured about 200 ms, most of it network round trip.
- [Targets](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/prometheus-targets-during-rollout.jpg): all jobs up (`scholarship-app` 5/6 during a rolling update).
- `ScholarshipHighLatencyP95` **FIRING** under load at p95 800–900 ms ([screenshot](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/prometheus-alert-p95-firing.jpg)).
- `ScholarshipHighErrorRate` **FIRING** at 49 % 5xx after `INSERT` was revoked from `app_rw` ([screenshot](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/img/prometheus-alert-error-rate-firing.jpg), [timeline](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/error-drill.txt)).
- With PostgreSQL scaled to 0, `ScholarshipDatabaseDown` **FIRING**. The error-rate alert stays quiet because Traefik, not the app, answers 503 when no replica is ready. This is documented as a finding ([db-drill.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/db-drill.txt)).

## 11. Logging

Fluent Bit → CloudWatch Logs `/dv-ayan-kassen-1951/k3s/pods`, 14 days ([why](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/logging.md#retention-14-days)). The request_id query is in [logging.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/logging.md#follow-one-request_id). Live: a request sent with `X-Request-Id: report-20261216T171133-1945` came back as 2 records (`/api/items` on the server node, `/readyz` on the agent) with pod, node, status and duration ([logs-insights-request-id.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/logs-insights-request-id.txt)).

## 12. CI/CD

Workflows: [ci.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/ci.yml), [publish.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/publish.yml), [release-prod.yml](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/.github/workflows/release-prod.yml). Rollback: README. Cloud auth: a short-lived ECR password in the `ecr-publish` environment, renewed per lab session by [`refresh-ecr-publisher.sh`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/ops/refresh-ecr-publisher.sh). This is a documented Learner Lab limitation, because the lab cannot create an OIDC role. The cluster pulls with its instance role. Release `v0.2.0`: [GitHub Release](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases/tag/v0.2.0). The *ECR release tag* run succeeded. *Release to prod* waited for the required reviewer in the `prod` environment, was approved by the owner, and promoted `29b5c05`. Two prod Pods now answer on the `prod.scholarships.test` host with `version: v0.2.0` ([release-v0.2.0.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/release-v0.2.0.txt)).

## 13. Infrastructure as code

[`infra/`](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/tree/main/infra) (VPC, subnets, SGs, 2 EC2, ECR, VPC endpoints, S3 bootstrap and backups with lifecycle, KMS, CloudWatch log group). Offline plan and `terraform test` run on every PR. State is local, outside git (`.gitignore`), see [learner-lab.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/learner-lab.md#select-the-state-and-inputs). Live apply of the logging resources (log group, Logs endpoint), then `plan -detailed-exitcode` returned **No changes** ([terraform-apply.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/terraform-apply.txt)). Destroy and apply again, live: both nodes were destroyed by a targeted `terraform destroy` and recreated by `terraform apply` from the same code. The follow-up plan returned **No changes**. Everything was redeployed from the repository and the database restored from the S3 archive taken just before. Row and attachment fingerprints matched, and `healthcheck.sh --cluster` passed all 12 checks ([rebuild.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/rebuild.txt)). The ECR repository, the backup bucket and SSM are kept on purpose (`force_destroy = false`), because they hold the artifacts and backups the rebuild restores from.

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

[cost.md](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/cost.md): about $0.08/hour, about $10 for the actual Learner Lab usage. The platform ran until the project was defended and has since been removed. A check of the lab account on 22 December 2026 found no project EC2 instances, volumes, VPC, endpoints, S3 buckets (including the database backups), ECR repositories or log group. `terraform plan -destroy` against the project state refreshed to `0 to add, 0 to change, 2 to destroy`; the two entries are Terraform's own `terraform_data` records for buckets that no longer exist. The six SSM parameters, which live outside Terraform (ADR 0003), were deleted the same day. The node-level destroy and apply was already exercised live on 16 December 2026 ([rebuild.txt](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/blob/main/docs/evidence/live-2026-12-16/rebuild.txt)).

## 16. Reflection

- Hardest part: running a private cluster without NAT. Bootstrap files, images, backups and logs each needed their own VPC endpoint, plus a way to give log shipping credentials without exposing them to app Pods.
- Next with more time: Alertmanager with notifications, HTTPS through cert-manager, External Secrets Operator in a standard account with IRSA, and remote Terraform state in S3 with locking.
