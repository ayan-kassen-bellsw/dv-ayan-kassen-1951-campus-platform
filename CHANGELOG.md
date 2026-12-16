# Changelog

## Unreleased

- Documented how to promote a restored database after losing the worker, and recorded the destroy-and-apply rebuild drill.

## [v0.2.0](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases/tag/v0.2.0) — 2026-12-16

- Provision a two-node k3s cluster, private image registry and S3 backups in AWS. Run scholarship applications and PostgreSQL on the cluster, with SSM-backed credentials and a tested restore procedure.
- Deploy successful main builds by their ECR digest. Version tags request a separate production rollout through a required GitHub Environment review.
- Added in-cluster monitoring: Prometheus with unit-tested alert rules (5xx above 2 %, p95 above 600 ms, database down, restarts, disk, targets), node-exporter, kube-state-metrics, postgres-exporter as `app_ro`, and a provisioned Grafana dashboard at `/grafana`.
- Added central logging: a Fluent Bit DaemonSet ships every Pod's logs to CloudWatch Logs `/dv-ayan-kassen-1951/k3s/pods` (14-day retention) through a private VPC endpoint, with `request_id` as a queryable field.
- Added a PodDisruptionBudget for the app, found missing during the live node drain.
- Fixed postgres-exporter, which could not read its root-owned password file without `fsGroup`.
- Recorded the live drills (load, HPA, alerts, rotation, node drain, Logs Insights, branch protection) in `docs/evidence/live-2026-12-16` and corrected the database-down drill: Traefik answers 503 itself when no replica is ready, so the database alert covers that case.
- Added `ops/healthcheck.sh`, the image mirror script, a Grafana admin password in SSM, README troubleshooting, an architecture diagram, six ADRs, a cost estimate and a report draft.

## [v0.1.0](https://github.com/ayan-kassen-bellsw/dv-ayan-kassen-1951-campus-platform/releases/tag/v0.1.0) — 2026-11-23

- Added scholarship applications with PostgreSQL persistence and a configurable 16-character password policy with optional punctuation.
- Added required CI checks for tests, secrets, dependency vulnerabilities, the application image and a Docker Compose persistence check.
