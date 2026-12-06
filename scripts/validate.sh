#!/usr/bin/env bash
# Static checks that need no cluster (the validate workflow runs exactly this):
#   1. every overlay renders with Kustomize,
#   2. every rendered object matches its schema, including CRDs (Rollout, HTTPRoute, Application...),
#   3. every environment pins every image by digest,
#   4. the admission policies pass their offline test cases.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

KUSTOMIZE="${KUSTOMIZE:-kubectl kustomize}"
OUT="$ROOT/out/rendered"
TARGETS=(
  gitops/envs/dev gitops/envs/stage gitops/envs/prod
  gitops/demo/canary-good gitops/demo/canary-bad
  gitops/bootstrap/dev gitops/bootstrap/stage gitops/bootstrap/prod
  gitops/platform/config policies
)
CRD_SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

rm -rf "$OUT" && mkdir -p "$OUT"
log "render ${#TARGETS[@]} overlays"
for target in "${TARGETS[@]}"; do
  file="$OUT/${target//\//_}.yaml"
  $KUSTOMIZE "$ROOT/$target" >"$file"
  printf '  %-28s %3d objects\n' "$target" "$(grep -c '^kind:' "$file")"
done

log "schemas (kubeconform $KUBECONFORM_VERSION)"
# The rendered overlays, plus the root Applications that bootstrap.sh applies as plain files.
kubeconform -strict -summary -output text \
  -schema-location default -schema-location "$CRD_SCHEMAS" \
  -skip CustomResourceDefinition \
  -ignore-missing-schemas \
  "$OUT"/*.yaml "$ROOT"/gitops/clusters/*.yaml

log "image digests"
python3 "$ROOT/scripts/set-images.py" check
for env in dev stage prod; do
  if grep -E '^\s+image: ghcr.io/mohammedusamakazi/muk-delivery/' "$OUT/gitops_envs_$env.yaml" | grep -v '@sha256:'; then
    fail "$env renders a first-party image without a digest"
  fi
done
pass "every first-party image in every environment is pinned by digest"

log "admission policies (kyverno test)"
kyverno test "$ROOT/policies/tests"
