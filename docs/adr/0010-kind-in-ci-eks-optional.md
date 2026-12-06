# 0010 · kind in CI as the source of truth; EKS optional

- **Status:** accepted
- **Date:** 2026-12-06

## Context
The platform must be provable by anyone, for free, on every change: Argo CD, Kyverno, Rollouts,
Prometheus, Envoy Gateway and the whole storefront. A shared cloud cluster costs money and drifts.

## Decision
- `e2e (kind)` creates a fresh kind cluster on the GitHub runner for every pull request and push to `main`,
  bootstraps it exactly as a real cluster (`scripts/bootstrap.sh dev <commit>`), and deletes it at the end.
- [`infra/aws`](../../infra/aws) describes one EKS cluster per environment in Terraform. CI runs `fmt`,
  `validate`, `tflint` and `checkov` on it and never applies it.

## Consequences
- Every claim in the README is checked on every change, including the signature check against the real
  public Sigstore and GHCR.
- kind has no load balancer: dev uses `ClusterIP` for the gateway, and stage and prod switch to `LoadBalancer`.
- The kind cluster runs one environment (dev). Stage and prod overlays are validated statically.

## Alternatives considered
- **A long-lived staging cluster:** costs money and is shared between pull requests.
- **k3d or minikube:** equivalent; kind matches muk-platform-modernization.
