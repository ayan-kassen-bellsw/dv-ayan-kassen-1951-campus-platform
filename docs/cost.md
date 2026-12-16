# Cost estimate and teardown

On-demand prices in **us-east-1**, checked against the AWS pricing pages in December 2026. Confirm the totals in the [AWS Pricing Calculator](https://calculator.aws/#/) before relying on them. A month is 730 hours.

| Resource (Terraform) | Quantity | Unit price | Per hour | Per month (24/7) |
|---|---|---|---|---|
| EC2 `t3.small` server + agent (`aws_instance`) | 2 | $0.0208/h | $0.0416 | $30.37 |
| EBS gp3 root volumes, 16 GiB each | 32 GiB | $0.08/GiB-month | – | $2.56 |
| Public IPv4 on the server | 1 | $0.005/h | $0.0050 | $3.65 |
| Interface endpoints: ECR `api`, ECR `dkr`, CloudWatch `logs` (1 AZ) | 3 | $0.01/h | $0.0300 | $21.90 |
| Endpoint data processing | ~2 GB | $0.01/GB | – | $0.02 |
| S3 gateway endpoint | 1 | free | – | $0.00 |
| ECR storage (app releases + 6 mirrored images) | ~2 GB | $0.10/GB-month | – | $0.20 |
| S3 bootstrap + backups (7-day lifecycle) | < 1 GB | $0.023/GB-month | – | $0.03 |
| CloudWatch Logs ingest + storage (14 days) | ~3 GB | $0.50/GB ingest | – | $1.55 |
| KMS keys (standard account only; Learner Lab uses AWS-managed keys) | 2 | $1/month | – | $2.00 |
| SSM Parameter Store SecureString (standard tier) | 6 | free | – | $0.00 |
| **Total, 24/7** | | | **≈ $0.08** | **≈ $62** |

## How the project actually runs

- **Learner Lab sessions:** about 4 hours/day for 30 days is roughly 120 h × $0.08 ≈ **$10**. The two instances and the public IPv4 address bill only while the lab session is running.
- **What keeps billing while the lab is stopped:** the three interface endpoints ($0.72/day), EBS ($0.08/day) and storage. Leaving the platform idle for a month still costs about $25. This is why it gets destroyed after the defence.
- **Avoided costs:** a NAT gateway (≈ $33/month plus $0.045/GB), EKS (≈ $73/month control plane) and an ALB (≈ $16/month).

## Teardown

```bash
terraform -chdir=infra plan  -destroy -state="$STATE" -var-file="$VARS" -out=destroy.tfplan
terraform -chdir=infra apply -state="$STATE" destroy.tfplan
```

Terraform empties the bootstrap bucket itself (`force_destroy = true`). The backup bucket (`force_destroy = false`) and the ECR repository refuse to delete while they hold objects. This protects real backups and releases from an accidental destroy. Empty them deliberately first: `aws s3 rm s3://$BUCKET --recursive`, and `aws ecr batch-delete-image` for the images. The SSM parameters stay outside Terraform on purpose (ADR 0003). Delete them with `aws ssm delete-parameters --names $(aws ssm get-parameters-by-path --path /dv-ayan-kassen-1951/platform/ --query 'Parameters[].Name' --output text)`.

Record the `terraform destroy` output and the date in the report (section 15).
