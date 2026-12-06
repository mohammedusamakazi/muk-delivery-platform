#!/usr/bin/env bash
# cluster.sh up|down: a throwaway kind cluster that plays the role of the dev cluster.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

case "${1:-}" in
  up)
    if kind get clusters | grep -qx "$CLUSTER"; then
      log "kind cluster $CLUSTER already exists"
    else
      log "creating kind cluster $CLUSTER ($KIND_NODE_IMAGE)"
      kind create cluster --name "$CLUSTER" --image "$KIND_NODE_IMAGE" \
        --config "$ROOT/scripts/kind-cluster.yaml" --wait 120s
    fi
    ;;
  down)
    kind delete cluster --name "$CLUSTER"
    ;;
  *)
    echo "usage: $0 up|down" >&2
    exit 2
    ;;
esac
