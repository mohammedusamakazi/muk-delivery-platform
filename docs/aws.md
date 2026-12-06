# On AWS (optional)

Nothing in this repository needs AWS. CI proves everything on kind and only **validates** the Terraform
(`fmt`, `validate`, `tflint`, `checkov`); it never applies it. This page is for running a real
environment on EKS.

## Shape

- **One EKS cluster per environment** (`muk-dev`, `muk-stage`, `muk-prod`), each with its own VPC.
  A platform mistake in dev cannot touch prod.
- Each cluster runs its own Argo CD, bootstrapped with the **same** `scripts/bootstrap.sh <env>` as kind,
  and follows `gitops/envs/<env>`.
- The EBS CSI driver (with EKS Pod Identity, no node-wide credentials) provides a default `gp3`
  StorageClass for the CloudNativePG databases.
- stage and prod expose the gateway through a `LoadBalancer` Service (an AWS load balancer); dev keeps
  `ClusterIP`.
- Images stay in GHCR (public pulls). In production, mirror them to ECR; see [production.md](production.md).

## Steps

```bash
cd infra/aws
cp terraform.tfvars.example terraform.tfvars        # set environment = "dev" | "stage" | "prod"
terraform init
terraform apply                                     # VPC + EKS: about 15-20 minutes
$(terraform output -raw configure_kubectl)          # point kubectl at the new cluster
cd ../..
./scripts/bootstrap.sh prod                         # Argo CD + the root Application
./scripts/wait-healthy.sh
```

Use one Terraform workspace (or one state backend key) per environment:
`terraform workspace new prod && terraform apply -var environment=prod`.

The Rollouts Gateway API plugin is downloaded for `linux-amd64`; the node group uses x86 instances to
match. On Graviton nodes, switch to the `linux-arm64` binary and its checksum in
[`gitops/bootstrap/base/platform.yaml`](../gitops/bootstrap/base/platform.yaml).

## Cost (rough, ap-south-1, on demand)

| Item | Per cluster per month |
|---|---|
| EKS control plane | about $73 |
| 3 × t3.large nodes | about $180 |
| NAT gateway (1 in dev and stage, 3 in prod) plus data | $35 to $110 |
| EBS volumes and the load balancer | about $25 |

Roughly **$300 to $400 per environment per month**. Run `terraform destroy` when you are done; delete the
Argo CD Applications first so the load balancer and volumes are released cleanly.

## Clean up

```bash
kubectl -n argocd delete application root    # finalizers cascade: every child, then their resources
cd infra/aws && terraform destroy
```
