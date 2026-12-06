# 0002 · Argo CD app-of-apps with Kustomize environments

- **Status:** accepted
- **Date:** 2026-12-06

## Context
A cluster needs more than the application: a PostgreSQL operator, Envoy Gateway, Prometheus, Argo
Rollouts, Kyverno, cluster configuration and policies. They have to come up in order (CRDs before the
objects that use them, policies before workloads), identically on every cluster.

## Decision
- One **root Application per cluster** ([`gitops/clusters/<env>.yaml`](../../gitops/clusters)) points at
  [`gitops/bootstrap/<env>`](../../gitops/bootstrap), which renders the child Applications.
- **Sync waves** order them: platform charts (-3), platform config and policies (-2), storefront (0). A
  custom health check makes Argo CD wait for each wave to be *Healthy*, not just applied.
- Third-party components are **pinned Helm charts with inline values**, so the whole platform reads top
  to bottom in one file. Our own manifests are **Kustomize**: a base plus three overlays (`dev`, `stage`,
  `prod`) that differ only in size and image digests.
- Children that read this repository carry the label `muk.dev/source=git`, so CI can point all of them at
  the commit under test with one patch on the root.

## Consequences
- A new cluster is one command away from a complete platform.
- The canary plan, the analysis and the policies are identical in every environment, so dev rehearses prod.
- Argo CD itself is installed by Helm once, not managed by Argo CD (see [production.md](../production.md)).

## Alternatives considered
- **ApplicationSets:** better for many clusters (a generator per cluster list); the plain app-of-apps is
  easier to read for three. It is the next step listed in production.md.
- **Helm for our own apps:** rejected; templating hides what a promotion changes.
