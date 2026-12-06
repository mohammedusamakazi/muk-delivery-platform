#!/usr/bin/env bash
# bootstrap.sh <env> [revision]
# The only imperative step on a new cluster: install Argo CD and hand it the root Application.
# From then on Git is the only way to change the cluster. `revision` defaults to main; CI passes
# the commit under test so a pull request is deployed exactly as written.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

ENVIRONMENT="${1:-dev}"
REVISION="${2:-main}"
[[ -f "$ROOT/gitops/clusters/$ENVIRONMENT.yaml" ]] || fail "unknown environment: $ENVIRONMENT"

log "Argo CD $ARGOCD_VERSION (chart $ARGOCD_CHART_VERSION)"
retry 4 helm repo add argo https://argoproj.github.io/argo-helm --force-update >/dev/null
retry 4 helm upgrade --install argocd argo/argo-cd \
  --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd --create-namespace \
  --values "$ROOT/gitops/platform/argocd-values.yaml" \
  --wait --timeout 10m

log "root Application for $ENVIRONMENT (revision $REVISION)"
if [[ "$REVISION" == "main" ]]; then
  kubectl apply -f "$ROOT/gitops/clusters/$ENVIRONMENT.yaml"
else
  # Create the root already pinned: applying it at main first would let Argo CD start a sync of a
  # different commit, which can block the pinned one behind its hooks.
  kubectl create --dry-run=client -o json -f "$ROOT/gitops/clusters/$ENVIRONMENT.yaml" |
    python3 -c 'import json, sys
app, patch = json.load(sys.stdin), json.loads(sys.argv[1])
app["spec"]["source"].update(patch["spec"]["source"])
print(json.dumps(app))' "$(root_patch "$REVISION")" |
    kubectl apply -f -
fi
kubectl -n argocd get applications
