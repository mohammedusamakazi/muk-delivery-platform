# 0004 · Argo Rollouts with the Gateway API plugin

- **Status:** accepted
- **Date:** 2026-12-06

## Context
Kubernetes rolling updates replace pods as soon as they pass their readiness probe. A version that starts
and answers `/healthz` but fails 30% of real requests reaches every customer. We need a release that
gets a small, controlled share of real traffic first.

## Decision
Each first-party service (catalog, inventory, orders, payments) is an **Argo Rollout** with a canary
strategy: **20% → analysis → 50% → analysis → 100%**. Traffic is split by the **Gateway API plugin** for
Argo Rollouts, which sets the weights of the service's `stable` and `canary` backends on its HTTPRoute,
served by the same **Envoy Gateway** as muk-platform-modernization. Service-to-service calls use a third
Service that selects all pods and is not split.

## Consequences
- Real per-request weighting, independent of replica counts, with standard Gateway API objects.
- The plugin binary is downloaded by the controller at start-up, checksum-verified, for one architecture.
- Argo CD is told to ignore the weights and the selector hashes that Rollouts owns.
- LegacyPay stays a Deployment: it stands in for a third party we do not ship progressively.

## Alternatives considered
- **Flagger:** mature; tied to a mesh or supported ingress, and pairs with Flux.
- **A service mesh:** far more than weighted routing needs.
- **Replica-based canaries** (no traffic router): weights follow pod counts (1 of 5 = 20%) and cannot go
  finer; rejected.
