# shellcheck shell=bash
# Shared helpers for the scripts in this folder and tests/e2e. Source it, don't run it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# versions.env holds only KEY=value lines and comments, so it can be sourced directly
# (process substitution would silently load nothing in the bash 3.2 that macOS ships).
set -a
# shellcheck disable=SC1091
source "$ROOT/versions.env"
set +a

# Used by the scripts that source this file.
# shellcheck disable=SC2034
{
  NS=muk
  GATEWAY_NS=envoy-gateway-system
  GATEWAY_SVC=muk-gateway # fixed name, set by the EnvoyProxy in gitops/apps/base/gateway.yaml
}
CLUSTER="${CLUSTER:-muk-delivery}"
PF_PIDS=()

log() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[31mFAIL: %s\033[0m\n' "$*" >&2; exit 1; }
pass() { printf '\033[32mPASS: %s\033[0m\n' "$*"; }

# retry <attempts> <command...>: for flaky network steps (chart downloads).
retry() {
  local attempts="$1" n=1
  shift
  until "$@"; do
    ((n >= attempts)) && return 1
    echo "retrying ($n/$attempts): $*" >&2
    sleep $((n * 5))
    ((n++))
  done
}

# port_forward <namespace> <service> <local-port> <remote-port>
port_forward() {
  kubectl -n "$1" port-forward "svc/$2" "$3:$4" >"${TMPDIR:-/tmp}/port-forward-$2.log" 2>&1 &
  PF_PIDS+=("$!")
}

stop_port_forwards() {
  if ((${#PF_PIDS[@]})); then kill "${PF_PIDS[@]}" 2>/dev/null || true; fi
}

# wait_http <url> [attempts]
wait_http() {
  local attempts="${2:-60}"
  for _ in $(seq 1 "$attempts"); do
    if curl -fsS -o /dev/null "$1"; then return 0; fi
    sleep 2
  done
  fail "timed out waiting for $1"
}

# root_patch <revision> [storefront-path]
# Prints a merge patch that points the root Application, and every child that reads this repository,
# at one Git revision (and optionally the storefront at another path).
root_patch() {
  python3 - "$1" "${2:-}" <<'PY'
import json, sys
revision, path = sys.argv[1], sys.argv[2]
patches = [{
    "target": {"kind": "Application", "labelSelector": "muk.dev/source=git"},
    "patch": f"- op: replace\n  path: /spec/source/targetRevision\n  value: {revision}",
}]
if path:
    patches.append({
        "target": {"kind": "Application", "name": "storefront"},
        "patch": f"- op: replace\n  path: /spec/source/path\n  value: {path}",
    })
print(json.dumps({"spec": {"source": {"targetRevision": revision, "kustomize": {"patches": patches}}}}))
PY
}

# pin_root <revision> [storefront-path]
# Re-points a running cluster's root Application (see root_patch). The demos use it to switch the
# storefront to a demo overlay. On a real cluster nothing calls this: everything follows `main`.
pin_root() {
  kubectl -n argocd patch application root --type merge -p "$(root_patch "$@")" >/dev/null
  # Ask Argo CD to look at Git now instead of at the next poll.
  kubectl -n argocd annotate application root argocd.argoproj.io/refresh=hard --overwrite >/dev/null
}

# rollout_field <rollout> <jsonpath>
rollout_field() {
  kubectl -n "$NS" get rollout "$1" -o "jsonpath=$2"
}
