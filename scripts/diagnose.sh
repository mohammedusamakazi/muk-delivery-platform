#!/usr/bin/env bash
# Dumps cluster state for a failed CI run. Never fails itself.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
set +e

log "Argo CD applications"
kubectl -n argocd get applications -o wide
for app in $(kubectl -n argocd get applications -o name); do
  state="$(kubectl -n argocd get "$app" -o jsonpath='{.status.sync.status}/{.status.health.status}')"
  if [[ "$state" != "Synced/Healthy" ]]; then
    log "$app is $state"
    kubectl -n argocd get "$app" -o jsonpath='{.status.conditions}{"\n"}{.status.operationState.message}{"\n"}'
    kubectl -n argocd get "$app" -o jsonpath='{range .status.resources[?(@.health.status!="Healthy")]}{.kind}/{.name}: {.health.status} {.health.message}{"\n"}{end}'
  fi
done
log "pods (all namespaces)"
kubectl get pods -A -o wide
log "rollouts, analysis runs and routes"
kubectl -n "$NS" get rollouts,analysisruns,httproutes -o wide
kubectl -n "$NS" describe rollouts
kubectl -n "$NS" describe analysisruns
log "admission policies"
kubectl get imagevalidatingpolicies,validatingpolicies -o wide
log "recent events in $NS"
kubectl -n "$NS" get events --sort-by=.lastTimestamp | tail -n 80
log "controller logs"
kubectl -n argo-rollouts logs deploy/argo-rollouts --tail=150
kubectl -n kyverno logs deploy/kyverno-admission-controller --tail=150
kubectl -n argocd logs statefulset/argocd-application-controller --tail=100
for workload in $(kubectl -n "$NS" get deployments -o name) $(kubectl -n "$NS" get jobs -o name); do
  log "logs: $workload"
  kubectl -n "$NS" logs "$workload" --all-containers --tail=100
done
for rollout in $(kubectl -n "$NS" get rollouts -o name); do
  log "logs: $rollout"
  kubectl -n "$NS" logs -l "app.kubernetes.io/name=${rollout#*/}" --all-containers --tail=60 --prefix
done
exit 0
