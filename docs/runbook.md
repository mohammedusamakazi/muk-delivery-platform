# Runbook

Commands assume the repository root and a kubeconfig pointing at the cluster. On kind that is
`make cluster` (context `kind-muk-delivery`).

## Bring up a cluster

```bash
make cluster                       # kind only
make bootstrap ENV=dev             # Argo CD + the root Application for dev (stage, prod on their clusters)
make wait                          # every Application Synced and Healthy (about 10 minutes on kind)
make argocd-ui                     # http://localhost:8081, user admin, password printed
```

`bootstrap` is the only imperative step. After it, Argo CD reconciles everything from `main`:

| Sync wave | Applications | Why this order |
|---|---|---|
| -3 | cloudnative-pg, envoy-gateway, kube-prometheus-stack, argo-rollouts, kyverno | CRDs and controllers first |
| -2 | platform-config (GatewayClass, plugin RBAC), policies | the gate is up before any workload |
| 0 | storefront (`gitops/envs/<env>`) | the application, admitted by the gate |

Kyverno registers new policies within seconds of Argo CD applying them, so a pod created in that window
could slip past. On a fresh cluster the storefront comes later (wave 0), and `make gate` checks the policies
are active before it tests them.

## Watch a release

```bash
kubectl -n muk get rollouts                                   # phase, current step, weights
kubectl argo rollouts -n muk get rollout catalog --watch      # the tree view (kubectl plugin)
kubectl -n muk get analysisruns                               # one per analysis step
kubectl -n muk describe analysisrun <name>                    # every measurement and its value
kubectl -n muk get httproute catalog -o jsonpath='{.spec.rules[0].backendRefs}'
```

Ask Prometheus the same question as the analysis:

```bash
kubectl -n monitoring port-forward svc/kps-prometheus 9090:9090
# then, in the UI:
# sum by (rollouts_pod_template_hash, status) (rate(http_requests_total{service="catalog"}[1m]))
```

## Demos

```bash
make demo-bad     # catalog canary with FAULT_ERROR_RATE=0.3: aborted at the 20% analysis
make demo-good    # catalog canary with a harmless change: promoted after 20% and 50% analyses
```

Both point the storefront at `gitops/demo/canary-<kind>` through Argo CD (see `pin_root` in
[`scripts/lib.sh`](../scripts/lib.sh)), exactly like a merged change. To go back to the environment: `make demo-reset`.

## Manual controls (emergencies only)

Then put Git in line with what you did, or Argo CD will apply Git again at the next sync.

```bash
kubectl argo rollouts -n muk abort catalog      # stop now, all traffic to stable
kubectl argo rollouts -n muk promote catalog    # skip the remaining steps (you own the risk)
kubectl argo rollouts -n muk undo catalog       # roll back to the previous revision
kubectl argo rollouts -n muk retry rollout catalog   # retry after an abort
```

## Troubleshooting

| Symptom | Check | Likely cause / fix |
|---|---|---|
| An Application stuck `Progressing` or `OutOfSync` | `make diagnose`, Argo CD UI | a chart download failed (retries run automatically) or a CRD is not ready yet (the next wave waits for it) |
| Rollout `Degraded`, pods missing | `kubectl -n muk get events \| grep -i denied` | the admission gate refused the image: not signed by `release.yml` on `main`, not a digest, or no limits. Fix the release, not the policy. |
| Analysis `Error` instead of `Failed` | `kubectl -n muk describe analysisrun` | no data: the canary got no traffic (is the `synthetic-shopper` pod running?) or Prometheus is not scraping (check the `muk` PodMonitor) |
| Canary never starts after a merge | `kubectl -n argocd get app storefront` | Argo CD has not synced yet (up to a minute) or the sync failed; see its conditions |
| Weights flip back during a canary | storefront `ignoreDifferences` | Argo CD must not own HTTPRoute weights; see [`storefront.yaml`](../gitops/bootstrap/base/storefront.yaml) |
| `release` fails at the Trivy step | the job log lists the CVE and the fixed version | a new fixable vulnerability: rebuild after the base image or the package is updated in the source repository |
| Release PR shows no checks | — | pull requests opened by a workflow do not trigger workflows: close and reopen it |
| CI failed | the "Diagnose" step of the run | it prints Applications, pods, Rollouts, analysis runs, events and controller logs |
