# MUK delivery platform · Signed releases, GitOps promotion, self-healing canaries

[![e2e (kind)](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/e2e-kind.yml/badge.svg)](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/e2e-kind.yml)
[![validate](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/validate.yml/badge.svg)](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/validate.yml)
[![release](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/release.yml/badge.svg)](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-121A2B.svg)](LICENSE)

How the services of [muk-platform-modernization](https://github.com/mohammedusamakazi/muk-platform-modernization)
get to production safely, many times a day, without anyone watching each release. Every image is
scanned, given an SBOM and **signed**. Promotion from dev to stage to prod is a **pull request**. Every
release goes out as a **canary** that is judged on live metrics and **rolled back on its own** if it
misbehaves. CI proves all of it on a throwaway cluster, including a deliberately broken release.

![Release, propose, reconcile, admit, release safely: a canary that is promoted or aborted on live metrics](docs/diagrams/hero.svg)

**New to these ideas?** Start with [the concepts in plain English](docs/concepts.md): six short
explanations with analogies and diagrams.

## In 60 seconds

1. **The problem:** the four services work, but releasing them is manual and risky. CI scripts hold
   cluster-admin credentials, nobody can tell from Git what is running, and a bad release reaches every
   customer before anyone notices.
2. **Guardrails first:** a release pipeline builds, scans, signs and attests every image. The cluster
   admits only images that pipeline signed, pinned by digest, with resource limits. Anything else is
   denied at the door.
3. **Then autonomy:** Argo CD makes each cluster match Git, so merging a pull request *is* the deploy.
   Argo Rollouts sends 20% and then 50% of traffic to the new version, checks its error rate and latency
   in Prometheus, and promotes it, or aborts and returns all traffic to the old version. No human is needed.
4. **The proof:** on every change, GitHub Actions builds a cluster, deploys the commit through Argo CD,
   shows that unsigned and `:latest` images are refused, ships a broken canary and checks that it was rolled
   back, and ships a healthy one and checks that it promoted itself.

---

## Why this exists

[MUK Goods](https://github.com/mohammedusamakazi/muk-platform-modernization) (a made-up online store) has
four services after its migration. Shipping them is the next problem:

- **CI pushes to the cluster with admin credentials.** A leaked token or a compromised CI job can change
  production directly, and what is running can drift from what anyone reviewed.
- **A bad release reaches 100% of customers at once.** Kubernetes only checks that pods start and pass
  health checks. A version that returns errors for 30% of requests passes both.
- **Rolling back is a manual scramble,** often at night, under pressure.
- **Nothing stops an unscanned, unsigned or `:latest` image** from reaching production.

The platform turns that around: **Git is the only way into a cluster**, the cluster checks **who built
every image**, and **every release has to prove itself on real traffic** before it gets all of it.

## Architecture

![Container view: GitHub builds, signs and proposes; each cluster's Argo CD pulls from Git; Kyverno admits only signed images; Argo Rollouts shifts Gateway API weights and judges canaries on Prometheus](docs/diagrams/architecture.svg)

| Part | What it does | Where |
|---|---|---|
| **release pipeline** | build → Trivy gate → push by digest → SPDX SBOM → cosign keyless sign + attest → verify → PR to dev | [`.github/workflows/release.yml`](.github/workflows/release.yml) |
| **promotion** | copies the exact digests from dev to stage, or from stage to prod, as a pull request | [`.github/workflows/promote.yml`](.github/workflows/promote.yml), [`scripts/set-images.py`](scripts/set-images.py) |
| **Argo CD** | app-of-apps per cluster; sync waves bring up the platform, then the policies, then the storefront | [`gitops/bootstrap`](gitops/bootstrap), [`gitops/clusters`](gitops/clusters) |
| **Kyverno** | admission: signed by `release.yml` on `main` with a signed SBOM, pinned by digest, limits declared | [`policies`](policies) |
| **Argo Rollouts** | canary 20% → analysis → 50% → analysis → 100%, with weights set on Gateway API HTTPRoutes | [`gitops/apps/base`](gitops/apps/base) |
| **analysis** | Prometheus queries on the **canary's pods only**: 5xx rate ≤ 1%, p95 latency ≤ 0.5 s | [`gitops/apps/base/analysis.yaml`](gitops/apps/base/analysis.yaml) |
| **synthetic shopper** | steady k6 traffic through the gateway, so every canary gets measured | [`gitops/apps/base/shopper.js`](gitops/apps/base/shopper.js) |
| **environments** | dev, stage and prod overlays; they differ in size and image digests, never in the canary plan | [`gitops/envs`](gitops/envs) |

The storefront itself (catalog, inventory, orders, payments, their databases and Redpanda) is the system
built in muk-platform-modernization, consumed here as signed images. Namespaces, sync waves, the request
path, how a canary is judged and what happens when each part fails: **[docs/architecture.md](docs/architecture.md)**.

## Tech stack, and why

| Layer | Chosen | Why this | Why not the usual alternative |
|---|---|---|---|
| Deployment model | **GitOps (pull)** with **Argo CD** | the cluster pulls; CI never holds cluster credentials; drift is visible and corrected | CI `kubectl apply` keeps admin keys in CI and leaves no record of intent; Flux is equally sound but has no built-in UI for demos |
| Environments | **Kustomize** overlays | plain YAML; a promotion diff shows exactly which digests change | Helm values add a templating layer to every review |
| Progressive delivery | **Argo Rollouts** + **Gateway API plugin** | real traffic weights through the same Envoy Gateway as project 1 | Flagger is solid but tied to a mesh or ingress choice; a service mesh is far more than canaries need |
| Canary judgement | **Prometheus**, canary pods only | the verdict is about the new version, not diluted by healthy stable pods | Datadog or New Relic need accounts; blended service-wide metrics hide a bad canary at 20% |
| Signing | **cosign keyless** (GitHub OIDC + Sigstore) + **SBOM attestation** | no private key to store, rotate or leak; the certificate names the exact workflow and branch | key pairs become secrets to manage; Notary v2 has less tooling around it today |
| Admission | **Kyverno** CEL policies (`ImageValidatingPolicy`, `ValidatingPolicy`) | YAML plus CEL, built-in Sigstore verification, offline tests with its CLI | OPA Gatekeeper needs Rego and extra work for image signatures |
| Registry | **GHCR**, deployed **by digest** | free, next to the code; a digest cannot be changed after review | Docker Hub has pull limits; tags can be moved |
| CI | **GitHub Actions** + **kind** | the whole platform on every change, for free | a shared staging cluster costs money and drifts |
| AWS (optional) | **Terraform** for EKS | one cluster per environment, bootstrapped by the same script | — |

The full comparison is in **[docs/tech-stack.md](docs/tech-stack.md)**.

## How a release flows

```mermaid
flowchart LR
    src["source commit<br/>pinned"] --> rel["release.yml<br/>scan · SBOM · sign"]
    rel -- "PR" --> dev["dev"]
    dev -- "promote PR" --> stage["stage"]
    stage -- "promote PR" --> prod["prod"]
    style rel fill:#121A2B,color:#F6F5F1,stroke:#121A2B
    style prod fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
```

Each arrow is a pull request; nothing is rebuilt after the release. In each cluster, Argo CD syncs the
merged change and every service goes out as a canary. The step-by-step version, with a sequence diagram,
is in [docs/release-flow.md](docs/release-flow.md).

## Quick start

**Prerequisites** (pinned in [`versions.env`](versions.env)): Docker, kind `v0.31.0`, kubectl `v1.34`,
helm `v3.22`, python3 ≥ 3.9, make. About 8 GB of free memory for the cluster. On an arm64 machine, use the
`linux-arm64` Rollouts plugin noted in [`gitops/bootstrap/base/platform.yaml`](gitops/bootstrap/base/platform.yaml).

```bash
git clone https://github.com/mohammedusamakazi/muk-delivery-platform.git
cd muk-delivery-platform

make cluster     # kind cluster that plays the dev cluster
make bootstrap   # install Argo CD and hand it the root Application: the only manual step
make wait        # platform → policies → storefront, all Synced and Healthy   (~10 min)

make gate        # signed + digest + limits admitted; unsigned, :latest, no limits denied
make smoke       # browse, check stock, place an order, see it paid
make demo-bad    # ship a broken catalog canary: watch it get rolled back on its own
make demo-good   # ship a healthy one: watch it promote itself to 100%
make argocd-ui   # Argo CD on http://localhost:8081
make down        # delete everything
```

`make validate` needs no cluster: it renders every overlay, checks every object against its schema and
runs the policy tests. **No local cluster?** You don't need one: every pull request runs these exact steps
in [GitHub Actions](.github/workflows/e2e-kind.yml).

## What to look at

| If you have… | Look at |
|---|---|
| 2 minutes | the last `e2e (kind)` run: "Broken canary is rolled back automatically" and the admission gate step |
| 5 minutes | how a canary is judged: [`gitops/apps/base/analysis.yaml`](gitops/apps/base/analysis.yaml) and the Rollout steps in [`catalog.yaml`](gitops/apps/base/catalog.yaml) |
| 5 minutes | the admission gate: [`policies/verify-image-signatures.yaml`](policies/verify-image-signatures.yaml) and its [test cases](policies/tests) |
| 5 minutes | the release pipeline, from source commit to signed digest: [`release.yml`](.github/workflows/release.yml) |
| 5 minutes | a promotion is only a digest change: `git log -p gitops/envs/prod/kustomization.yaml` |
| 10 minutes | the app-of-apps and its sync waves: [`gitops/bootstrap/base`](gitops/bootstrap/base) |
| 10 minutes | the end-to-end proof: [`tests/e2e`](tests/e2e) |

## Design decisions

| # | Decision |
|---|---|
| [0001](docs/adr/0001-gitops-pull-over-ci-push.md) | GitOps (pull) instead of CI push deploys |
| [0002](docs/adr/0002-argo-cd-app-of-apps-and-kustomize.md) | Argo CD app-of-apps with Kustomize environments |
| [0003](docs/adr/0003-promotion-by-pull-request-with-digests.md) | Promotion by pull request, pinned by digest |
| [0004](docs/adr/0004-argo-rollouts-with-gateway-api.md) | Argo Rollouts with the Gateway API plugin |
| [0005](docs/adr/0005-canary-only-prometheus-analysis.md) | Judge the canary's pods only, on Prometheus |
| [0006](docs/adr/0006-keyless-signing-and-sbom-attestations.md) | Keyless cosign signing and SBOM attestations |
| [0007](docs/adr/0007-kyverno-cel-policies-over-gatekeeper.md) | Kyverno CEL policies instead of Gatekeeper |
| [0008](docs/adr/0008-fault-flag-for-repeatable-demos.md) | A fault flag for repeatable rollback demos |
| [0009](docs/adr/0009-config-repo-separate-from-source.md) | Deployment repository separate from application source |
| [0010](docs/adr/0010-kind-in-ci-eks-optional.md) | kind in CI as the source of truth; EKS optional |

## Proven in CI

Every pull request and every push to `main` deploys the platform to a fresh cluster and checks it end to
end. From the run that took the first release to production (6 December 2026, `e2e (kind)` on PR #3):

| Check | Result |
|---|---|
| Platform from Git | 9 of 9 Argo CD Applications Synced and Healthy on a fresh kind cluster |
| Admission gate | signed + digest + limits **admitted**; unsigned, `:latest` and no-limits pods **denied**, each with its reason |
| Customer flow | 12 products listed, stock read, order **CONFIRMED** and payment **CAPTURED** through the gateway |
| Broken canary (`FAULT_ERROR_RATE=0.3`) | analysis failed at 20%; **aborted automatically within about a minute** of the canary getting traffic; 100/100 requests then returned 200 |
| Healthy canary | passed analysis at 20% and at 50%; **promoted to 100% automatically** in about 3½ minutes |
| Release pipeline | 5 images built, Trivy gate passed, SBOMs attached, keyless signatures and attestations verified |
| Promotion | dev → stage → prod by pull requests #1, #2 and #3; all three environments carry identical digests |

The latest results are always in the [`e2e (kind)` runs](https://github.com/mohammedusamakazi/muk-delivery-platform/actions/workflows/e2e-kind.yml);
each run's log shows every step above.

## CI

| Workflow | Trigger | What it proves |
|---|---|---|
| `validate` | every PR and push to `main` | every overlay renders; every object matches its schema (CRDs included); every environment pins images by digest; policy test cases pass; shellcheck |
| `e2e (kind)` | every PR and push to `main` | Argo CD deploys the commit under test; the admission gate admits and denies the right pods; checkout works; a broken canary is rolled back and a healthy one promoted, both automatically |
| `release` | `releases/source.yaml` changes on `main`, or manual | build, Trivy gate, push by digest, SBOM, keyless signature and attestation, verification, PR to dev |
| `promote` | manual (dev → stage, stage → prod) | a PR that copies the exact digests to the next environment |
| `terraform` | changes to `infra/` | `fmt`, `validate`, `tflint`, `checkov` (no AWS account needed, nothing applied) |
| `diagrams` | changes to `docs/diagrams/` | the Mermaid sources render |

Pull requests opened by a workflow do not start other workflows (a GitHub rule). For release and
promotion pull requests, close and reopen the PR once to run the checks.

## On AWS (optional)

One EKS cluster per environment, built by [`infra/aws`](infra/aws) and handed to Argo CD with the same
`scripts/bootstrap.sh <env>`. CI validates the Terraform but never applies it. Steps and costs:
[docs/aws.md](docs/aws.md).

## What I'd do in production

The short version (the full list is in [docs/production.md](docs/production.md)):
- Argo CD managing itself, with SSO, RBAC per team and notifications on sync failures and aborted rollouts.
- A GitHub App for the release bot, so its pull requests run checks without a manual reopen.
- SLO-based analysis (burn rate) per route, plus automated rollback on alerts after promotion.
- Signature verification with a private Sigstore instance or pinned trust roots, and SLSA provenance.
- Managed databases (RDS) and Kafka (MSK) instead of in-cluster ones; secrets from AWS Secrets Manager.

## Repository layout

```
├── releases/source.yaml      which commit of the application repository a release builds
├── gitops/
│   ├── clusters/             the root Application of each cluster (the only thing applied by hand)
│   ├── bootstrap/            app-of-apps: platform charts (wave -3), config + policies (-2), storefront (0)
│   ├── platform/             Argo CD install values, GatewayClass, Rollouts plugin RBAC
│   ├── apps/base/ apps/data/ Rollouts, Services, HTTPRoutes, analysis, shopper · databases, Redpanda
│   ├── envs/                 dev · stage · prod: sizing and image digests (the promotion surface)
│   └── demo/                 canary-good · canary-bad
├── policies/                 Kyverno admission policies + offline test cases
├── tests/e2e/                admission gate, smoke, canary rollback and promotion
├── scripts/ Makefile         one command per step
├── infra/aws/                Terraform: one EKS cluster per environment (optional, validated in CI)
└── docs/                     architecture, concepts, tech stack, release flow, runbook, production, AWS, ADRs, diagrams
```

---

Built by **Mohammed Usama Kazi** · Forward Deployed Engineer (AI) · DevOps and platform engineering ·
[LinkedIn](https://www.linkedin.com/in/mohammedusamakazi) · [GitHub](https://github.com/mohammedusamakazi)

Released under the [MIT License](LICENSE).
