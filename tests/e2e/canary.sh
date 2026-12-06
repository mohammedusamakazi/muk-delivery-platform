#!/usr/bin/env bash
# canary.sh bad|good|reset [revision]
# Points the storefront at gitops/demo/canary-<kind> (through Argo CD, like any other change),
# then checks what Argo Rollouts did with the new catalog version, with no human in the loop:
#   bad:  analysis fails at 20%, the rollout is aborted, 100% of traffic is back on stable
#   good: analysis passes at 20% and 50%, the new version becomes stable at 100%
# shellcheck source=../../scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
trap stop_port_forwards EXIT

KIND="${1:?usage: canary.sh bad|good|reset [revision]}"
REVISION="${2:-main}"
if [[ "$KIND" == reset ]]; then
  pin_root "$REVISION"
  pass "storefront points at its environment again (revision $REVISION)"
  exit 0
fi
[[ "$KIND" == bad || "$KIND" == good ]] || fail "usage: canary.sh bad|good|reset [revision]"
TIMEOUT="${TIMEOUT:-900}"

show() {
  if command -v kubectl-argo-rollouts >/dev/null; then
    kubectl argo rollouts -n "$NS" get rollout catalog --no-color | head -40
  else
    kubectl -n "$NS" get rollout catalog -o wide
  fi
}

weights() {
  kubectl -n "$NS" get httproute catalog \
    -o jsonpath='{range .spec.rules[0].backendRefs[*]}{.name}={.weight} {end}'
}

stable_before="$(rollout_field catalog '{.status.stableRS}')"
# The canary to wait for must be new: different from stable and from any earlier (aborted) canary.
previous="$(rollout_field catalog '{.status.currentPodHash}')"
log "catalog stable revision before: $stable_before (route: $(weights))"

log "pointing the storefront at gitops/demo/canary-$KIND (revision $REVISION)"
pin_root "$REVISION" "gitops/demo/canary-$KIND"

log "waiting for Argo CD to sync and Argo Rollouts to start a canary"
deadline=$((SECONDS + 300))
until current="$(rollout_field catalog '{.status.currentPodHash}')" &&
  [[ "$current" != "$stable_before" && "$current" != "$previous" ]]; do
  ((SECONDS > deadline)) && { show; fail "no canary started within 300s"; }
  sleep 5
done
canary="$(rollout_field catalog '{.status.currentPodHash}')"
log "canary $canary started"

deadline=$((SECONDS + TIMEOUT))
while true; do
  phase="$(rollout_field catalog '{.status.phase}')"
  aborted="$(rollout_field catalog '{.status.abort}')"
  stable="$(rollout_field catalog '{.status.stableRS}')"
  printf '%s  phase=%-12s abort=%-5s step=%s route: %s\n' "$(date +%T)" "$phase" "${aborted:-false}" \
    "$(rollout_field catalog '{.status.currentStepIndex}')" "$(weights)"
  if [[ "$KIND" == bad && "$aborted" == true ]]; then break; fi
  if [[ "$KIND" == good && "$phase" == Healthy && "$stable" == "$canary" ]]; then break; fi
  if [[ "$KIND" == good && "$aborted" == true ]]; then show; fail "the healthy canary was aborted"; fi
  if [[ "$KIND" == bad && "$phase" == Healthy && "$stable" == "$canary" ]]; then
    show
    fail "the broken canary was promoted"
  fi
  ((SECONDS > deadline)) && { show; fail "no verdict within ${TIMEOUT}s"; }
  sleep 15
done
show

log "analysis runs (newest last)"
kubectl -n "$NS" get analysisruns --sort-by=.metadata.creationTimestamp \
  -o custom-columns='NAME:.metadata.name,PHASE:.status.phase,MESSAGE:.status.message'

if [[ "$KIND" == bad ]]; then
  # Give the controller a moment to finish moving traffic back, then check route and real requests.
  sleep 10
  [[ "$(rollout_field catalog '{.status.stableRS}')" == "$stable_before" ]] || fail "stable revision changed"
  route="$(weights)"
  [[ "$route" == *"catalog-canary=0"* ]] || fail "canary still receives traffic: $route"
  pass "rollout aborted automatically; route back to stable ($route)"

  port_forward "$GATEWAY_NS" "$GATEWAY_SVC" 18081 80
  wait_http http://localhost:18081/api/products
  errors=0
  for _ in $(seq 1 100); do
    code="$(curl -s -o /dev/null -w '%{http_code}' http://localhost:18081/api/products)"
    [[ "$code" == 200 ]] || ((errors += 1))
  done
  ((errors == 0)) || fail "$errors/100 requests did not return 200 after the rollback"
  pass "100/100 customer requests succeed after the rollback (the faulty version served none)"
else
  route="$(weights)"
  [[ "$route" == *"catalog-stable=100"* ]] || fail "unexpected route after promotion: $route"
  pass "canary $canary promoted to stable after passing analysis at 20% and 50% ($route)"
fi
