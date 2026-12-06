# Architecture decision records

| # | Decision |
|---|---|
| [0001](0001-gitops-pull-over-ci-push.md) | GitOps (pull) instead of CI push deploys |
| [0002](0002-argo-cd-app-of-apps-and-kustomize.md) | Argo CD app-of-apps with Kustomize environments |
| [0003](0003-promotion-by-pull-request-with-digests.md) | Promotion by pull request, pinned by digest |
| [0004](0004-argo-rollouts-with-gateway-api.md) | Argo Rollouts with the Gateway API plugin |
| [0005](0005-canary-only-prometheus-analysis.md) | Judge the canary's pods only, on Prometheus |
| [0006](0006-keyless-signing-and-sbom-attestations.md) | Keyless cosign signing and SBOM attestations |
| [0007](0007-kyverno-cel-policies-over-gatekeeper.md) | Kyverno CEL policies instead of Gatekeeper |
| [0008](0008-fault-flag-for-repeatable-demos.md) | A fault flag for repeatable rollback demos |
| [0009](0009-config-repo-separate-from-source.md) | Deployment repository separate from application source |
| [0010](0010-kind-in-ci-eks-optional.md) | kind in CI as the source of truth; EKS optional |
