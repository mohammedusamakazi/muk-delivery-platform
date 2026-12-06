#!/usr/bin/env bash
# Waits until Argo CD reports every Application Synced and Healthy (the app-of-apps sync waves
# bring the platform up first, then the policies, then the storefront).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

TIMEOUT="${TIMEOUT:-1500}"
EXPECTED=(root cloudnative-pg envoy-gateway kube-prometheus-stack argo-rollouts kyverno
  platform-config policies storefront)

log "waiting up to ${TIMEOUT}s for ${#EXPECTED[@]} Applications to be Synced and Healthy"
deadline=$((SECONDS + TIMEOUT))
while true; do
  ready=0
  for app in "${EXPECTED[@]}"; do
    state="$(kubectl -n argocd get application "$app" \
      -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null || true)"
    [[ "$state" == "Synced/Healthy" ]] && ((ready += 1))
  done
  if ((ready == ${#EXPECTED[@]})); then
    kubectl -n argocd get applications
    pass "all Applications Synced and Healthy"
    exit 0
  fi
  if ((SECONDS > deadline)); then
    kubectl -n argocd get applications
    fail "only $ready/${#EXPECTED[@]} Applications became Synced and Healthy"
  fi
  printf '%s  %d/%d ready\n' "$(date +%T)" "$ready" "${#EXPECTED[@]}"
  sleep 20
done
