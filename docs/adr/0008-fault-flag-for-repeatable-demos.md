# 0008 · A fault flag for repeatable rollback demos

- **Status:** accepted
- **Date:** 2026-12-06

## Context
"Bad releases roll back automatically" is a claim that should be proven on every change, not shown once
in a recorded video. A realistic bad release is hard to produce on demand: the code would have to be
broken on purpose and rebuilt.

## Decision
- muk-platform-modernization's catalog service has an **off-by-default** `FAULT_ERROR_RATE` setting: that
  share of `/api/` requests returns HTTP 500. Health checks and metrics are never affected, so Kubernetes
  alone would happily ship it, which is exactly the failure a canary must catch.
- Two overlays on top of dev: [`canary-bad`](../../gitops/demo/canary-bad) sets `FAULT_ERROR_RATE=0.3`;
  [`canary-good`](../../gitops/demo/canary-good) makes a harmless change. Both change only the pod template,
  using the same signed image, which is enough to start a canary.
- `e2e (kind)` runs both through Argo CD and asserts: bad is aborted, the route is back to 100% stable and
  100 customer requests succeed; good is promoted after both analyses.

## Consequences
- The rollback is proven on every pull request, in about five minutes.
- The demo changes configuration, not code. The analysis cannot tell the difference: it sees real 500s
  from real requests.

## Alternatives considered
- **A deliberately broken image build:** a second release flow just for the demo, and an unsigned or
  unrealistic artefact. Rejected.
- **Chaos tooling** (fault injection in the proxy): realistic, but adds another system, and errors injected
  in Envoy would not come from the canary pods themselves.
