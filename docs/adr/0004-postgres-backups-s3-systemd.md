# 0004. Daily pg_dump to S3 from a systemd timer, 7-day lifecycle

- **Status:** Accepted, 2026-11-23
- **Variant:** `backup_cron_utc = 56 4 * * *`, `backup_retention_days = 7`

## Context

The self-hosted PostgreSQL 17 database (StatefulSet with a PVC on the private agent) must be backed up to object storage on the variant schedule. Old backups must expire automatically, and a restore must be proven.

## Decision

- A **systemd timer on the agent** (`OnCalendar=*-*-* 04:56:00 UTC`, `Persistent=true`) runs [`ops/backup.sh`](../../ops/backup.sh). The script runs `pg_dump --format=custom` inside the PostgreSQL container, as role `admin`. Before upload it checks that `pg_restore --list` can read the archive.
- The archive goes to a dedicated **S3 bucket** (SSE-KMS, public access blocked) through the S3 gateway endpoint, with a SHA-256 checksum that S3 has to confirm.
- An **S3 Lifecycle rule expires `postgresql/` objects after 7 days.**
- [`ops/restore.sh`](../../ops/restore.sh) restores into a fresh database. The drill compares row fingerprints and the attachment SHA-256 ([evidence](../evidence/postgres-backup-restore.json)).
- Attachments are stored in PostgreSQL, so one dump captures each application and its supporting document together.

## Alternatives considered

| Option | Why not |
|---|---|
| Kubernetes CronJob | It would need AWS credentials inside a Pod (ADR 0002 explains why Pods get none) |
| EBS snapshots | Crash-consistent only, cannot be restored per table, and add retention outside the variant |
| WAL archiving / PITR | More than a 7-day daily RPO needs at this scale |

## Consequences

- RPO is up to 24 hours. RTO is a few minutes for a database of this size.
- `Persistent=true` runs a missed backup after the lab session resumes, and failures retry every 15 minutes.
