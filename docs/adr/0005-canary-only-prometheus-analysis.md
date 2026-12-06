# 0005 · Judge the canary's pods only, on Prometheus

- **Status:** accepted
- **Date:** 2026-12-06

## Context
At 20% weight, a canary failing 30% of its requests raises the service-wide error rate to about 6%. A
service-level alert threshold or dashboard average can miss it, and the verdict would partly be about the
healthy stable version.

## Decision
- A PodMonitor keeps the `rollouts-pod-template-hash` pod label on every scraped metric.
- The [`canary-health`](../../gitops/apps/base/analysis.yaml) AnalysisTemplate receives the canary's hash
  (`podTemplateHashValue: Latest`) and queries only those pods:
  - **error rate:** share of 5xx responses over 1 minute must be **≤ 1%**;
  - **p95 latency** must be **≤ 0.5 s**.
- After a 45-second warm-up, four measurements, 20 seconds apart. **One failed measurement fails the step.**
- **No data is an error, never a pass:** a canary that receives no traffic cannot be promoted. A
  [synthetic shopper](../../gitops/apps/base/shopper.js) keeps steady traffic on every route.

## Consequences
- A bad canary is caught at 20% within about a minute, before most customers see it.
- Thresholds are fixed, not SLO burn rates; production would use error budgets (see production.md).
- Every service must expose the same RED metrics; muk-platform-modernization already does.

## Alternatives considered
- **Comparing canary and stable** (relative thresholds): stronger for latency regressions; more queries and
  more tuning. A natural next step.
- **Vendor metric providers** (Datadog, New Relic): need accounts; the template ports easily.
