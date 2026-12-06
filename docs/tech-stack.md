# Tech stack: what was chosen, and what was not

Every layer below lists the choice, why it fits this problem, and the alternatives that were considered
and why they lost *here*. Most of the losers are good tools; they solve a different problem or cost more
than they return for this one. Versions are pinned in [`versions.env`](../versions.env).

## Deployment model

| Option | Verdict | Reasoning |
|---|---|---|
| **GitOps, pull-based (Argo CD)** ✅ | chosen | The cluster pulls from Git, so CI holds no cluster credentials. What runs is what is in Git, and drift is shown and undone. Merge is deploy, revert is rollback. |
| CI push (`kubectl apply`, `helm upgrade` from Actions) | rejected | Simple, but CI then holds admin credentials for every environment, and nothing corrects manual changes. A failed half-apply leaves the cluster in an unknown state. |
| Flux | strong alternative | The same pull model, and lighter. Argo CD wins here for its UI (useful when showing a rollout to someone) and its app-of-apps pattern. Either would be a defensible choice. |
| Spinnaker | rejected | Built for multi-cloud, VM-era pipelines; heavy to run, and pipelines live outside Git. |

## Environment configuration

| Option | Verdict | Reasoning |
|---|---|---|
| **Kustomize overlays** ✅ | chosen | Plain YAML that reviewers can read. An environment is "base + sizing + digests", so a promotion diff is a few digest lines. The same style as muk-platform-modernization. |
| Helm charts for our own apps | rejected | Templates add a layer between the reviewer and what will run. Helm stays where it shines: installing third-party platform charts. |
| Separate copies per environment | rejected | Copies drift; the canary plan must be identical everywhere so dev rehearses prod. |

## Progressive delivery

| Option | Verdict | Reasoning |
|---|---|---|
| **Argo Rollouts + Gateway API plugin** ✅ | chosen | Canary steps, analysis and abort are part of the workload spec. The plugin drives standard Gateway API weights on the same Envoy Gateway the platform already uses: no mesh, no vendor annotations. |
| Flagger | strong alternative | Also mature. It needs a mesh or a supported ingress, and pairs naturally with Flux. Rollouts fits Argo CD and keeps the strategy visible in the Rollout itself. |
| A service mesh (Istio, Linkerd) for traffic splitting | rejected | Powerful, but a large operational surface (sidecars or ambient, mTLS, upgrades) for what is only weighted routing here. |
| Kubernetes rolling update + readiness probes | rejected | Health checks cannot see a version that returns 500 for 30% of requests: it starts, it answers `/healthz`, it ships to everyone. |
| Feature flags | complementary | They switch behaviour inside one version. They do not protect against a bad build, a bad config or a crash. |

## Canary analysis

| Option | Verdict | Reasoning |
|---|---|---|
| **Prometheus, canary pods only** ✅ | chosen | Queries select the canary by its pod-template hash, so a bad canary at 20% cannot hide behind healthy stable pods. Prometheus is already the metrics system; nothing new to run. |
| Service-wide error rate | rejected | At 20% weight, a canary failing 30% of requests moves the service average to about 6%. Real outages hide in averages. |
| Datadog, New Relic, CloudWatch providers | rejected here | Rollouts supports them, but they need accounts and keys; this project must run for anyone for free. The template is easy to port. |
| Manual approval between steps | rejected | That is the "someone watching every release" this platform removes. A manual gate stays possible (`pause: {}`) where a change really needs a human. |

## Supply chain: signing and SBOM

| Option | Verdict | Reasoning |
|---|---|---|
| **cosign keyless (Sigstore + GitHub OIDC)** ✅ | chosen | No private key to store, rotate or leak. The signing certificate names the exact workflow, repository and branch, so the cluster can require "built by `release.yml` on `main`". Every signature is recorded in a public transparency log. |
| cosign with a key pair | rejected | Works, but the private key becomes the most valuable secret in the company, and rotating it is painful. |
| Notary v2 (Notation) | alternative | A sound standard with growing support. Its ecosystem (keyless identity, policy engines) is smaller today. |
| **Syft SBOM (SPDX), attested with cosign** ✅ | chosen | The SBOM is signed by the same identity and travels with the image, so admission can require it and incident response can query it. |
| Trivy-generated SBOM | equivalent | Fine too. Syft keeps "scan" (Trivy) and "inventory" (Syft) as separate concerns. |

## Admission control

| Option | Verdict | Reasoning |
|---|---|---|
| **Kyverno, CEL policy types** ✅ | chosen | `ImageValidatingPolicy` verifies Sigstore signatures and attestations natively; `ValidatingPolicy` covers digests and limits in a few lines of CEL. The CLI tests policies offline in CI. The older `ClusterPolicy` type is deprecated, so it is not used. |
| OPA Gatekeeper | rejected | Mature and flexible, but policies are Rego, and image-signature checks need an external data provider. |
| Kubernetes ValidatingAdmissionPolicy (built in) | partial | Good for simple rules like limits, but it cannot verify signatures. Kyverno's CEL policies use the same language and add image verification. |
| Sigstore policy-controller | alternative | Excellent for signatures only; a second engine would still be needed for the other rules. |

## Registry and image references

| Option | Verdict | Reasoning |
|---|---|---|
| **GHCR, deployed by digest** ✅ | chosen | Free, next to the code, public pulls without credentials. Signatures and SBOM attestations are stored next to each image. |
| Docker Hub | rejected | Anonymous pull limits break CI and clusters. |
| Amazon ECR | on AWS | The natural choice inside AWS (IAM, scanning, replication); a mirror step from GHCR is the production path. |

## CI and test environment

| Option | Verdict | Reasoning |
|---|---|---|
| **GitHub Actions + kind** ✅ | chosen | The whole platform (Argo CD, Kyverno, Rollouts, Prometheus, the storefront) on every pull request, free, from scratch, then deleted. |
| A shared staging cluster | rejected | Costs money, drifts between runs, and makes one PR's result depend on another's. |
| k3d or minikube | equivalent | Both would work; kind matches muk-platform-modernization. |

## Cloud (optional)

| Option | Verdict | Reasoning |
|---|---|---|
| **EKS via Terraform, one cluster per environment** ✅ | documented | Blast radius per environment, and the same bootstrap script as kind. CI validates the code and never applies it. |
| One cluster with a namespace per environment | rejected for prod | Cheaper, but a bad platform change (a CRD, a policy, an upgrade) hits every environment at once. Fine for dev and stage. |
