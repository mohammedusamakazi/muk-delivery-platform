# The ideas behind this project, in plain English

You don't need to know Kubernetes delivery tooling to follow this repository. These are the six ideas
it is built on. Each has a one-line definition, an everyday analogy, a small diagram and a link to where
it lives in the code.

---

## 1. GitOps: the cluster copies Git, nobody pushes to it

> **Definition:** the desired state of each cluster lives in a Git repository. An agent inside the
> cluster (Argo CD) keeps pulling it and makes the cluster match. Nothing outside the cluster deploys.
>
> **Analogy:** a thermostat. You set the temperature (commit to Git); the thermostat keeps the room
> there, and puts it back if someone opens a window (drift).

```mermaid
flowchart LR
    E([Engineer]) -- "pull request" --> G[(Git)]
    A[Argo CD<br/>inside the cluster] -- "pulls every minute" --> G
    A -- "makes it match" --> K[Cluster]
    style A fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
    style G fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

Two things follow. CI never needs cluster credentials, so there is nothing to steal from CI. And
**merge = deploy, revert = roll back**, with the review and the audit trail Git already gives you.

**In this repo:** [`gitops/clusters`](../gitops/clusters) (one root Application per cluster) and
[`gitops/bootstrap`](../gitops/bootstrap). ADR [0001](adr/0001-gitops-pull-over-ci-push.md).

---

## 2. Promotion by pull request: move the exact same thing forward

> **Definition:** a release is a set of image digests. Promoting it to the next environment copies
> those digests, in a pull request. Nothing is rebuilt between dev and prod.
>
> **Analogy:** a sealed parcel with a tracking number. Each depot checks the number and passes the same
> parcel on; nobody repacks it on the way.

```mermaid
flowchart LR
    dev["dev<br/>sha256:4f1c…"] -- "PR: copy digests" --> stage["stage<br/>sha256:4f1c…"] -- "PR: copy digests" --> prod["prod<br/>sha256:4f1c…"]
    style prod fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
```

A tag like `:latest` or `:1.4` can be moved to different bytes after someone reviewed it. A digest is
the fingerprint of the bytes, so it cannot.

**In this repo:** the `images:` block at the end of each
[`gitops/envs/<env>/kustomization.yaml`](../gitops/envs), written only by
[`scripts/set-images.py`](../scripts/set-images.py). ADR [0003](adr/0003-promotion-by-pull-request-with-digests.md).

---

## 3. Canary release: let a few customers try it first

> **Definition:** run the new version next to the old one and send it a small share of real traffic
> (20%, then 50%), before it gets everything.
>
> **Analogy:** miners took a canary into the mine. If the air was bad, the canary showed it first and
> everyone else was still safe.

```mermaid
flowchart LR
    U([Customers]) --> GW[Gateway]
    GW -- "80%" --> S[stable version]
    GW -- "20%" --> C[canary version]
    style C fill:#E3F0EC,color:#121A2B,stroke:#0E7C6B
    style S fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

**In this repo:** each service is an Argo Rollout ([`catalog.yaml`](../gitops/apps/base/catalog.yaml)).
Rollouts sets the two weights on the service's Gateway API HTTPRoute. ADR [0004](adr/0004-argo-rollouts-with-gateway-api.md).

---

## 4. Automated analysis: let the metrics decide, not a person

> **Definition:** at each step, the platform queries the monitoring system about the canary only. If
> errors or latency cross a threshold, the release is aborted and all traffic returns to the old version.
>
> **Analogy:** a smoke detector. It does not wait for someone to notice the fire and decide what to do.

```mermaid
flowchart LR
    W["20% to canary"] --> Q{"canary 5xx ≤ 1%<br/>and p95 ≤ 0.5 s?"}
    Q -- yes --> N["50%, then 100%"]
    Q -- no --> R["abort: 100% back to stable"]
    style N fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
    style R fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

The important detail is **canary only**. At 20%, a canary failing 30% of its requests makes the
service-wide error rate only 6%, and averages hide even that. The queries select the canary's pods by
their pod-template hash.

**In this repo:** [`analysis.yaml`](../gitops/apps/base/analysis.yaml), proven by the
`demo-bad` and `demo-good` steps of CI. ADR [0005](adr/0005-canary-only-prometheus-analysis.md).

---

## 5. Signed images and SBOMs: know who built what

> **Definition:** the release pipeline signs every image it builds, and attaches a signed list of
> everything inside it (an SBOM, a *software bill of materials*). The signature says *which workflow, in
> which repository, on which branch* built it, with no secret key involved ("keyless").
>
> **Analogy:** a tamper-evident seal plus an ingredients label, both stamped by the factory.

```mermaid
flowchart LR
    B[release.yml on main] -- "short-lived certificate<br/>from GitHub's identity" --> S[signature + SBOM]
    S --> L[(public transparency log)]
    style B fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

**In this repo:** the "Sign the image and attest its SBOM" step in
[`release.yml`](../.github/workflows/release.yml). ADR [0006](adr/0006-keyless-signing-and-sbom-attestations.md).

---

## 6. Admission policies: a bouncer at the cluster door

> **Definition:** every new pod is checked by the cluster before it is created. Pods that break a rule
> are refused, whoever sent them.
>
> **Analogy:** a bouncer with a guest list. It does not matter how you got to the door.

```mermaid
flowchart LR
    P([new pod]) --> K{Kyverno}
    K -- "signed · digest · limits" --> OK([runs])
    K -- "anything else" --> NO([refused, with the reason])
    style OK fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
    style NO fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

This is what makes the rest trustworthy: even someone with cluster access cannot run an image that the
release pipeline did not build and sign.

**In this repo:** [`policies`](../policies), tested offline in `validate` and live in `make gate`.
ADR [0007](adr/0007-kyverno-cel-policies-over-gatekeeper.md).
