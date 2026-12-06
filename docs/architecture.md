# Architecture

How the delivery platform is put together: what runs where, how a request reaches a canary, how a
release gets from a commit to a cluster, and what happens when something fails. For the reasons behind
each choice, see [tech-stack.md](tech-stack.md) and the [ADRs](adr/README.md).

![Container view: GitHub builds, signs and proposes; each cluster's Argo CD pulls from Git; Kyverno admits only signed images; Argo Rollouts shifts Gateway API weights and judges canaries on Prometheus](diagrams/architecture.svg)

## 1. Two sides, one direction of trust

| Side | Holds | Can change a cluster? |
|---|---|---|
| **GitHub** (this repository, the application repository, GHCR, Actions) | source, desired state, signed images | **No.** It holds no cluster credentials. It can only open pull requests. |
| **Each cluster** (dev, stage, prod) | Argo CD, the platform, the storefront | **Yes, from inside.** Argo CD pulls Git and applies it; Kyverno checks every pod. |

Everything flows one way: GitHub produces signed artefacts and pull requests, and the clusters pull. A
compromised CI job can open a pull request, but it cannot deploy, and it cannot produce an image that the
clusters accept unless it runs as `release.yml` on `main`.

## 2. Inside a cluster

| Namespace | What runs there | Installed by | Sync wave |
|---|---|---|---|
| `argocd` | Argo CD (server, repo server, application controller, Redis) | `scripts/bootstrap.sh` (Helm), once | — |
| `cnpg-system` | CloudNativePG operator | Argo CD, Helm chart | -3 |
| `envoy-gateway-system` | Envoy Gateway controller and the `muk-gateway` Envoy proxy | Argo CD, Helm chart (OCI) | -3 |
| `monitoring` | Prometheus and its operator, kube-state-metrics | Argo CD, kube-prometheus-stack | -3 |
| `argo-rollouts` | Argo Rollouts controller with the Gateway API plugin | Argo CD, Helm chart | -3 |
| `kyverno` | Kyverno admission and background controllers | Argo CD, Helm chart | -3 |
| cluster-wide | GatewayClass `muk`, plugin RBAC ([`gitops/platform/config`](../gitops/platform/config)) | Argo CD, this repo | -2 |
| cluster-wide | three admission policies ([`policies`](../policies)) | Argo CD, this repo | -2 |
| `muk` | the storefront: four Rollouts, LegacyPay, four PostgreSQL clusters, Redpanda, seed and topic jobs, the synthetic shopper | Argo CD, `gitops/envs/<env>` | 0 |

The root Application ([`gitops/clusters/<env>.yaml`](../gitops/clusters)) is the only object applied by
hand. Its children come from [`gitops/bootstrap/<env>`](../gitops/bootstrap). A custom health check makes
each sync wave wait until the previous one is **Healthy**, so CRDs exist before the objects that use them,
and the admission policies are in force before any workload is created.

## 3. The request path, and where a canary sits

```mermaid
flowchart LR
    C([Customer]) --> E["Envoy proxy<br/>muk-gateway"]
    E --> R{"HTTPRoute catalog<br/>weights set by Rollouts"}
    R -- "80%" --> S["catalog-stable<br/>Service"] --> SP["stable pods"]
    R -- "20%" --> K["catalog-canary<br/>Service"] --> KP["canary pods"]
    O["orders"] -- "service-to-service<br/>(not split)" --> A["catalog<br/>Service: all pods"]
    style KP fill:#E3F0EC,color:#121A2B,stroke:#0E7C6B
    style SP fill:#121A2B,color:#F6F5F1,stroke:#121A2B
```

Each service has three Services. `<svc>-stable` and `<svc>-canary` carry the public traffic split: Argo
Rollouts adds the pod-template hash to their selectors, and the Gateway API plugin writes the two weights
on the service's HTTPRoute. The plain `<svc>` Service selects every pod and is used for calls between
services, which are not split. Argo CD is told to ignore exactly the fields that Rollouts owns (route
weights and selector hashes), so it does not undo a canary halfway through.

## 4. How a canary is judged

```mermaid
flowchart LR
    P["pods carry<br/>rollouts-pod-template-hash"] --> M["PodMonitor keeps it<br/>as a metric label"]
    M --> Q["Prometheus"]
    Q --> A["AnalysisRun<br/>canary hash only"]
    A -- "5xx ≤ 1%<br/>p95 ≤ 0.5 s" --> N["next step"]
    A -- "any failure" --> X["abort: 100% stable"]
    style X fill:#121A2B,color:#F6F5F1,stroke:#121A2B
    style N fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
```

The analysis ([`analysis.yaml`](../gitops/apps/base/analysis.yaml)) runs at 20% and again at 50%: a
45-second warm-up, then four measurements 20 seconds apart. One failed measurement aborts the release.
No traffic at all is an error, never a pass, and a [synthetic shopper](../gitops/apps/base/shopper.js)
keeps every route busy so that a canary is always measured.

## 5. The admission gate

```mermaid
flowchart LR
    pod([first-party pod]) --> d{"digest?"}
    d -- no --> x1["denied"]
    d -- yes --> s{"signed + SBOM by<br/>release.yml on main?"}
    s -- no --> x2["denied"]
    s -- yes --> l{"requests +<br/>memory limit?"}
    l -- no --> x3["denied"]
    l -- yes --> ok([admitted])
    style ok fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
```

"First-party" means pods labelled `app.kubernetes.io/part-of` `muk` or `muk-bootstrap`. Third-party
platform components and the synthetic shopper are outside the gate. Signature checks go to GHCR and the
public Sigstore services at admission time.

## 6. From commit to cluster

The full walkthrough is in [release-flow.md](release-flow.md). In short:
1. A pull request pins a commit of the application repository in [`releases/source.yaml`](../releases/source.yaml).
2. `release.yml` builds, scans, pushes by digest, creates the SBOM, signs, attests, verifies, and opens a
   pull request that changes the digests in `gitops/envs/dev`.
3. After the merge, Argo CD in dev syncs, the gate admits the signed pods, and each service goes out as a
   canary.
4. `promote.yml` opens pull requests that copy the same digests to stage, then to prod.

## 7. What CI deploys

`e2e (kind)` builds this exact architecture on one kind node, playing the dev cluster. Argo CD fetches the
commit under test from GitHub (the root Application is created already pinned to it), and the run then
proves the gate, the customer flow, the automatic rollback and the automatic promotion. Stage and prod
differ only in replicas, a `LoadBalancer` gateway and their digests; they are rendered and schema-checked by
`validate` on every change.

## 8. Failure modes

| What fails | What happens | Recovery |
|---|---|---|
| A new version returns errors or is slow | the analysis fails at 20%; traffic goes back to 100% stable automatically | fix forward, or revert the release PR |
| An image is unsigned, tagged, or signed from a branch | the gate refuses the pod; the Rollout shows the denial in its events | release through `release.yml` on `main` |
| Argo CD is down | nothing changes in the cluster; running workloads are unaffected | it resumes from Git when it is back |
| Kyverno is down | first-party pods cannot be created (fail closed); running pods keep running | restore Kyverno; nothing unverified got in |
| Prometheus is down | analyses error out, so in-flight canaries are aborted, not promoted | restore Prometheus, retry the rollout |
| Someone edits the cluster by hand | Argo CD reverts it within a minute (self-heal) | change Git instead |
| GitHub or Sigstore is unavailable | no new releases or syncs; running workloads are unaffected | wait; nothing depends on them at runtime except admission of new pods |
