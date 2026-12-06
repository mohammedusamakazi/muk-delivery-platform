# What I'd do in production

This repository optimises for being **cloneable, runnable in CI and readable in an hour**. A real
platform team would change the following.

## GitOps and Argo CD
- **Argo CD manages itself** (its own Application, upgraded by pull request) instead of a one-off Helm
  install, with HA mode (several application-controller shards, Redis HA).
- **SSO and RBAC:** sign-in through the company identity provider; teams can sync and view only their own
  Applications; nobody gets `admin`. AppProjects restrict which repositories and namespaces each team can use.
- **Notifications** to chat and the on-call tool for sync failures, degraded health and aborted rollouts.
- **ApplicationSets** generate the per-cluster Applications from a cluster list, instead of one root file
  per environment.
- **Pinned platform upgrades:** chart versions move by pull request, through dev and stage first, like
  application releases.

## Release pipeline
- **A GitHub App instead of `GITHUB_TOKEN`** for release and promotion pull requests, so their checks run
  without a manual close and reopen, with least-privilege permissions on this repository only.
- **SLSA provenance** (build-provenance attestations) alongside the SBOM, and the policy requires both.
- **Promotion rules in code:** a pull request to prod is only mergeable when the same digests have been
  `Healthy` in stage for a minimum time (a status check that asks the stage cluster's Argo CD).
- **Change windows and freezes** as branch-protection rules, not calendar reminders.
- **Base images pinned by digest** and updated by a bot (Renovate), so the daily security refresh is a
  reviewed change rather than whatever the mirror served that day.

## Progressive delivery
- **SLO-based analysis:** error-budget burn rate per route instead of fixed thresholds, plus business
  metrics (checkout success rate) for the services that matter most.
- **Background analysis after promotion:** keep watching for 30 minutes at 100% and roll back
  automatically if the burn rate spikes.
- **Header-based canaries** for internal users first (`x-canary: true`), then the percentage steps.
- **Database changes** shipped expand-then-contract in separate releases, so a rollback never meets an
  incompatible schema.
- **Real traffic, not only synthetic:** the synthetic shopper stays for low-traffic hours and for services
  with little organic traffic.

## Supply chain and admission
- **Pinned trust roots** or a private Sigstore instance (Fulcio, Rekor, TUF) for regulated environments;
  verification that works when the public instance is unreachable.
- **Audit mode first** for new policies (`validationActions: [Audit]`), with policy reports reviewed before
  switching to `Deny`.
- **Policy exceptions** as reviewed, expiring objects instead of editing the policy.
- **More rules:** non-root, read-only root filesystem, no privilege escalation and dropped capabilities
  (the storefront already does all four; the policy would enforce it), plus NetworkPolicies per namespace.
- **Mirror images into ECR** in the same region, and verify the signatures of the mirrored copies.

## Runtime
- **Managed data:** RDS (or Aurora) per service and Amazon MSK instead of in-cluster CloudNativePG and
  Redpanda, as described in muk-platform-modernization.
- **Secrets** from AWS Secrets Manager through the External Secrets Operator.
- **Several replicas with PodDisruptionBudgets**, topology spread across zones, and HPA on RED metrics.
- **Grafana dashboards and alerts** for Rollouts (aborts per day, time to promote) and for Argo CD (sync
  failures, drift).

## Cost and operations
- Dev and stage share a cluster (separate namespaces) and scale to zero at night; prod is its own cluster.
- One NAT gateway per availability zone only in prod (the Terraform already does this).
- Cluster upgrades are blue/green: build a new cluster, bootstrap it with the same root Application, move
  traffic, delete the old one.
