# Release flow, step by step

From a commit in the application repository to 100% of production traffic. Every step is either a
pull request or something a controller does on its own; nobody runs a deploy command.

```mermaid
sequenceDiagram
    autonumber
    participant Dev as Engineer
    participant Rel as release.yml
    participant Reg as GHCR + Sigstore
    participant Repo as this repo (gitops/)
    participant CD as Argo CD (dev cluster)
    participant Ky as Kyverno
    participant Ro as Argo Rollouts
    Dev->>Repo: PR: pin a new source commit (releases/source.yaml)
    Repo->>Rel: merged to main: release starts
    Rel->>Rel: build · Trivy gate (fixable HIGH/CRITICAL stops here)
    Rel->>Reg: push by digest · SBOM · keyless sign + attest · verify
    Rel->>Repo: PR: bump gitops/envs/dev digests
    Dev->>Repo: review and merge
    CD->>Repo: pull (every minute)
    CD->>Ky: apply (each new pod is admitted or denied)
    Ky->>Reg: signed by release.yml on main, with a signed SBOM?
    CD->>Ro: new pod template: canary
    Ro->>Ro: 20% → analysis → 50% → analysis → 100% (or abort)
```

## 1. Pick what to release

[`releases/source.yaml`](../releases/source.yaml) names one commit of
[muk-platform-modernization](https://github.com/mohammedusamakazi/muk-platform-modernization) and the
services to build from it. Changing that commit, by pull request, is how a release starts. The
application repository keeps its own CI (tests, contract tests, scans); this repository decides what
ships.

## 2. Build, gate, sign: `release.yml`

For each service, in parallel:

| Step | Why |
|---|---|
| Check out the pinned commit | the release is reproducible: same commit, same Dockerfile |
| Build with `SECURITY_REFRESH=<today>` | the OS-upgrade layer is rebuilt daily, so new Debian security fixes are always included |
| **Trivy gate**: any fixable HIGH or CRITICAL stops the release | an image that would be refused later is not worth publishing |
| Push, record the **digest** | the digest, not the tag, is what environments reference |
| SPDX **SBOM** (Syft) | what is inside, for audits and incident response |
| **cosign sign** and **cosign attest** (keyless) | GitHub's OIDC token gets a short-lived certificate from Sigstore that names `release.yml@refs/heads/main`; both records go to the public transparency log |
| **cosign verify** with the same identity the cluster requires | if it would fail at admission, it fails here first |

The workflow refuses to run from any branch other than `main`: an image signed from a branch would carry
a different identity and be refused by the cluster anyway.

## 3. Propose: the release pull request

The last job writes the new digests into `gitops/envs/dev` with
[`scripts/set-images.py`](../scripts/set-images.py) and opens a pull request with a table of images and a
`cosign verify` command. Reviewing it is reviewing exactly what will run.

> GitHub does not start other workflows for pull requests opened by a workflow. **Close and reopen** the
> release pull request once to run `validate` and `e2e (kind)` on it. (A GitHub App token removes this
> step; see [production.md](production.md).)

## 4. Reconcile and admit

After the merge, Argo CD in the dev cluster sees the new commit within a minute and syncs the
storefront. Every pod the change creates passes the admission gate:

```mermaid
flowchart LR
    pod([new pod]) --> d{"pinned by<br/>digest?"}
    d -- no --> x1["denied"]
    d -- yes --> s{"signed + SBOM by<br/>release.yml on main?"}
    s -- no --> x2["denied"]
    s -- yes --> l{"requests and<br/>memory limit?"}
    l -- no --> x3["denied"]
    l -- yes --> ok([admitted])
    style ok fill:#0E7C6B,color:#F6F5F1,stroke:#0E7C6B
```

## 5. Release safely: the canary

Each changed service is an Argo Rollout, so its new version starts as a canary:

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Canary20: new pod template
    Canary20 --> Analysis1: route 80/20
    Analysis1 --> Canary50: 5xx ≤ 1% and p95 ≤ 0.5 s
    Analysis1 --> Aborted: any check fails
    Canary50 --> Analysis2: route 50/50
    Analysis2 --> Promoted: checks pass
    Analysis2 --> Aborted: any check fails
    Promoted --> [*]: 100/0, new stable
    Aborted --> [*]: 100/0, old stable kept
```

- Weights are set on the service's HTTPRoute by the Gateway API plugin; Envoy Gateway applies them.
- Each analysis takes four measurements, 20 seconds apart, after a 45-second warm-up. One failed
  measurement fails the analysis. A canary that receives no traffic at all is treated as an error, never
  as a pass.
- On abort, Rollouts puts 100% back on the stable version and scales the canary down. The Rollout shows
  `Degraded` until the next change: fix forward with a new release, or revert the merge.

## 6. Promote: dev → stage → prod

Run **Actions → promote → Run workflow**, choose `dev` (to stage) or `stage` (to prod). It copies the
digests one step forward and opens a pull request. Nothing is rebuilt, so prod runs byte-for-byte what dev
and stage ran. Each cluster repeats steps 4 and 5 with its own traffic.

## Rolling back

| Situation | What to do |
|---|---|
| Canary fails its analysis | nothing: Rollouts already aborted it. Revert the release PR or ship a fix. |
| A problem shows up after promotion | `git revert` the release or promotion PR. Argo CD syncs the previous digests, which go out as a canary themselves. |
| Emergency, seconds count | `kubectl argo rollouts abort <name>` or `undo <name>` (see the [runbook](runbook.md)), then revert in Git so the cluster does not drift back. |

## First release on a fresh fork

The environments start with placeholder digests (`sha256:000…`), and `e2e (kind)` waits for a real
release. One-time setup:

1. **Settings → Actions → General → Workflow permissions:** enable "Allow GitHub Actions to create and
   approve pull requests" (the release and promote workflows open pull requests).
2. The first push to `main` runs `release` (or run it from the Actions tab). It opens the `release/dev`
   pull request; close and reopen it, check it is green, merge.
3. Run `promote` from `dev`, then from `stage`, merging each pull request.
4. If you forked: change `mohammedusamakazi` to your account in `releases/source.yaml` (if you also fork
   the source), the Argo CD `repoURL`s in `gitops/`, the image names in `gitops/envs` and
   `scripts/set-images.py`, and the signing identity in [`policies/verify-image-signatures.yaml`](../policies/verify-image-signatures.yaml).
