# 0009 · Deployment repository separate from application source

- **Status:** accepted
- **Date:** 2026-12-06

## Context
The services live in [muk-platform-modernization](https://github.com/mohammedusamakazi/muk-platform-modernization).
Their manifests and release state could live next to the code, or in a separate repository.

## Decision
This repository is the **deployment repository**: it decides *what* runs *where*. It names one source
commit to build ([`releases/source.yaml`](../../releases/source.yaml)), holds every environment's digests,
the platform and the policies. The application repository keeps its own CI (tests, contract tests, scans).

## Consequences
- Deployment history (who promoted what, when) is not mixed with code history, and it has its own reviewers
  and branch protection.
- Argo CD watches one small repository; application commits do not trigger syncs.
- A release is two steps (merge code, then pin it here). That is deliberate: building is not deploying.

## Alternatives considered
- **Manifests in the application repository:** simpler for one team, but every code commit touches the
  deployment history, and production access is tied to code access.
- **One repository per environment:** stronger separation for regulated prods; harder to promote by a
  simple diff.
