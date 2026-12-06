# 0007 · Kyverno CEL policies instead of Gatekeeper

- **Status:** accepted
- **Date:** 2026-12-06

## Context
Signing is only useful if the cluster checks it. We also want two simple rules enforced at the door:
images by digest, and resource requests and memory limits on every container.

## Decision
Three **Kyverno** policies, using the current CEL-based policy types (the older `ClusterPolicy` is
deprecated and not used):

| Policy | Type | Rule |
|---|---|---|
| `verify-image-signatures` | `ImageValidatingPolicy` | digest-pinned images must be signed by `release.yml` on `main` and carry a signed SPDX SBOM |
| `require-image-digest` | `ValidatingPolicy` | every image is pinned with `@sha256:` (so no `:latest`) |
| `require-resource-limits` | `ValidatingPolicy` | CPU and memory requests and a memory limit on every container |

They apply to **first-party pods**: labelled `app.kubernetes.io/part-of` `muk` or `muk-bootstrap`.
Platform components and the synthetic shopper are out of scope. Each bad pod fails for exactly one reason:
the signature policy only looks at digest-pinned images, because the digest policy already refuses the rest.

## Consequences
- The digest and limits policies are tested offline with `kyverno test` in every `validate` run;
  signatures (which need the network) are tested live in `e2e (kind)`.
- Admission depends on the Kyverno webhook; it fails closed (`failurePolicy: Fail`) for matched pods.

## Alternatives considered
- **OPA Gatekeeper:** Rego, and image signatures need an external data provider.
- **Built-in ValidatingAdmissionPolicy:** fine for limits; cannot verify signatures.
- **Sigstore policy-controller:** signatures only; a second engine would still be needed.
