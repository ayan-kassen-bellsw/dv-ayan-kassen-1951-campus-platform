# 0005. Nodes without an Internet route; every image comes from private ECR

- **Status:** Accepted, 2026-11-23 (observability images added 2026-12-16)
- **Variant:** `vpc_cidr = 10.56.0.0/16`

## Context

The rubric asks for least-privilege networking and a database that is unreachable from the Internet. A NAT gateway costs more than the two nodes together.

## Decision

- The VPC `10.56.0.0/16` has a public subnet `10.56.1.0/24` (server, Traefik) and a private subnet `10.56.2.0/24` (agent, PostgreSQL). Security groups allow inbound traffic only on TCP 80 and 443 to the ingress group. SSH and 6443 are closed to the Internet.
- **No NAT and no egress to 0.0.0.0/0.** Nodes reach AWS only through VPC endpoints: S3 (gateway), ECR `api` and `dkr`, and CloudWatch `logs` (interface).
- The app image and every third-party image are stored in the project ECR repository. Third-party images are copied by [`ops/mirror-images.sh`](../../ops/mirror-images.sh) as immutable `mirror-<name>-<version>` tags, from the list in [`ops/observability-images.txt`](../../ops/observability-images.txt). Nothing deploys `latest`.

## Alternatives considered

| Option | Why not |
|---|---|
| NAT gateway | About $33/month plus data charges, and outbound access that nothing needs |
| Public IPs on all nodes | The database node would face the Internet |

## Consequences

- Adding a new image means adding a line to the mirror list and rerunning the mirror script.
- Interface endpoints bill per hour even while instances are stopped, so `terraform destroy` at the end matters (see [cost](../cost.md)).
