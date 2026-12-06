# 0001 · GitOps (pull) instead of CI push deploys

- **Status:** accepted
- **Date:** 2026-12-06

## Context
Releases of the MUK services were applied by CI scripts that held cluster-admin credentials for every
environment. Anyone who compromised CI, or a leaked token, could change production directly. Manual
`kubectl` changes drifted from what was reviewed, and nobody could answer "what is running in prod?" from Git.

## Decision
Each cluster runs **Argo CD**, which **pulls** its desired state from this repository and keeps the cluster
equal to it (automated sync with prune and self-heal). CI builds, signs and opens pull requests; it never
talks to a cluster. The only imperative step on a new cluster is `scripts/bootstrap.sh`, which installs
Argo CD and applies one root Application.

## Consequences
- No cluster credentials outside the cluster. Merge is deploy; revert is rollback; Git history is the audit log.
- Manual changes are reverted within a minute. Emergency actions must be followed by a Git change
  (see the [runbook](../runbook.md)).
- Deploy latency is up to the reconciliation interval (60 s here); a webhook from GitHub can remove it.
- Controllers that legitimately change live objects (Argo Rollouts setting route weights) must be declared
  to Argo CD with `ignoreDifferences` and server-side diff, or it would fight them.

## Alternatives considered
- **CI push** (`kubectl apply` / `helm upgrade` from Actions): rejected for the credential and drift reasons above.
- **Flux:** equally sound pull model. Argo CD was preferred for its UI and the app-of-apps pattern.
