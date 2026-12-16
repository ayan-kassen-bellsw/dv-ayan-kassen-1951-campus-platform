# 0001. Two-node k3s on EC2, built by Terraform and cloud-init

- **Status:** Accepted, 2026-11-22
- **Variant:** `cluster = k3s-2-nodes`, AWS Academy Learner Lab (`us-east-1`)

## Context

The platform needs a real multi-node Kubernetes cluster for the node-failure drill and the HPA. Learner Lab cannot create IAM roles, has a small budget and stops instances when a session ends. EKS costs $0.10/hour for the control plane alone and needs roles that Learner Lab does not allow.

## Decision

Run **k3s `v1.37.2+k3s1`** on two `t3.small` instances created by Terraform ([`infra/compute.tf`](../../infra/compute.tf)):

- **Server** `10.56.1.10` in the public subnet runs the control plane and Traefik. It is the only machine with a public IPv4 address (TCP 80 and 443).
- **Agent** `10.56.2.10` in the private subnet runs PostgreSQL (node affinity) and application replicas.

Cloud-init installs the pinned binary and air-gap image bundle from a private S3 bucket and verifies them against SHA-256 values committed in git. The agent joins over private TCP 6443 with a token the server publishes to S3. Nobody types setup commands by hand.

## Alternatives considered

| Option | Why not |
|---|---|
| EKS | Control-plane cost, and IAM roles that Learner Lab cannot create |
| k3s on a single node | The variant requires two nodes, and the node-failure drill needs somewhere to reschedule Pods |
| kubeadm | More moving parts (etcd, CNI, certificates) for the same result on 2 GB machines |

## Consequences

- PostgreSQL has one replica on a local-path volume pinned to the agent. Draining or losing the agent stops the database, and with it the app's readiness. The live drill on 16 December 2026 measured 2 min 16 s of public errors during a drain, then recovery 11 s after `uncordon` ([evidence](../evidence/live-2026-12-16/drain-drill.txt)). Stateless workloads move to the server, and a PodDisruptionBudget keeps one app replica up during a drain. A replicated database (streaming replica or RDS) would remove this single point of failure.
- The single server keeps the k3s datastore on its root volume. Losing the server means rebuilding the cluster with `terraform apply` (accepted for a course project, documented in the README).
- `t3.small` (2 GiB) limits how much can run at once. All workloads declare requests and limits, and Prometheus keeps 3 days of data at most.
- Learner Lab stops the instances between sessions. k3s and all workloads start again automatically on the next session.
