# Architecture decision records

| # | Decision | Status |
|---|---|---|
| [0001](0001-k3s-two-nodes-on-ec2.md) | Two-node k3s on EC2, built by Terraform and cloud-init | Accepted |
| [0002](0002-logging-fluent-bit-cloudwatch.md) | Fluent Bit ships pod logs to CloudWatch Logs through a private endpoint | Accepted |
| [0003](0003-secrets-ssm-sync.md) | Secrets live in SSM SecureString and reach Pods through a sync step | Accepted |
| [0004](0004-postgres-backups-s3-systemd.md) | Daily `pg_dump` to S3 from a systemd timer, 7-day lifecycle | Accepted |
| [0005](0005-private-nodes-ecr-mirror.md) | Nodes without an Internet route; every image comes from private ECR | Accepted |
| [0006](0006-in-cluster-prometheus-grafana.md) | Plain-manifest Prometheus and Grafana inside the cluster | Accepted |
