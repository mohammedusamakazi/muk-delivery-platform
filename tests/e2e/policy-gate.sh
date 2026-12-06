#!/usr/bin/env bash
# Proves the admission gate on a live cluster with server-side dry runs (nothing is created):
#   admitted: signed by the release pipeline + pinned by digest + resource limits
#   denied:   an unsigned image, a :latest tag, and a pod without resource limits
# shellcheck source=../../scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

signed="$(python3 "$ROOT/scripts/set-images.py" show dev | awk '$1 == "catalog" { print $2 }')"
# An image that exists and is pinned by digest but was never signed by this pipeline:
# the same service as published, unsigned, by muk-platform-modernization.
unsigned_repo=mohammedusamakazi/muk-catalog
token="$(curl -fsS "https://ghcr.io/token?scope=repository:$unsigned_repo:pull" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')"
unsigned_digest="$(curl -fsSI -H "Authorization: Bearer $token" \
  -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
  "https://ghcr.io/v2/$unsigned_repo/manifests/main" | awk 'tolower($1) == "docker-content-digest:" { print $2 }' | tr -d '\r')"
unsigned="ghcr.io/$unsigned_repo@$unsigned_digest"

# pod_manifest <name> <image> <with-limits: yes|no>
pod_manifest() {
  cat <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: gate-$1
  namespace: $NS
  labels: { app.kubernetes.io/part-of: muk }
spec:
  securityContext: { runAsNonRoot: true, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: app
      image: $2
      securityContext: { allowPrivilegeEscalation: false, capabilities: { drop: ["ALL"] } }
YAML
  if [[ "$3" == yes ]]; then
    cat <<YAML
      resources:
        requests: { cpu: 10m, memory: 16Mi }
        limits: { memory: 64Mi }
YAML
  fi
}

# try <name> <image> <limits> -> prints the API server's answer, returns its exit code
try() { pod_manifest "$@" | kubectl apply --dry-run=server -f - 2>&1; }

# Policies take effect a few seconds after Argo CD applies them; give the webhook a minute.
log "waiting for the gate to be active"
for _ in $(seq 1 30); do
  if ! try probe "${signed%@*}:latest" yes >/dev/null; then break; fi
  sleep 2
done

log "admitted: signed image, pinned by digest, with limits"
out="$(try compliant "$signed" yes)" || fail "compliant pod was rejected: $out"
pass "$out"

expect_denied() { # <case> <image> <limits> <expected message fragment>
  log "denied: $1"
  local out
  if out="$(try "$1" "$2" "$3")"; then
    fail "$1 was admitted: $out"
  fi
  grep -q "$4" <<<"$out" || fail "$1 was rejected, but not for the expected reason: $out"
  pass "$(grep -o "$4.*" <<<"$out" | head -1)"
}

expect_denied unsigned "$unsigned" yes "not signed by the release pipeline"
expect_denied latest-tag "${signed%@*}:latest" yes "must be pinned by digest"
expect_denied no-limits "$signed" no "every container needs resources"

log "every first-party pod that is running passed the same gate"
kubectl -n "$NS" get pods -l 'app.kubernetes.io/part-of in (muk,muk-bootstrap)' \
  -o custom-columns='POD:.metadata.name,IMAGE:.spec.containers[0].image'
