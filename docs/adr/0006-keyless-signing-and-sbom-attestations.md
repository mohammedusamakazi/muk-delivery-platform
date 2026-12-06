# 0006 · Keyless cosign signing and SBOM attestations

- **Status:** accepted
- **Date:** 2026-12-06

## Context
The cluster should run only images that our release pipeline built: not an image someone pushed by hand,
not one built from a branch, not one from another repository. Classic signing needs a private key, which
then has to be stored, rotated and protected forever.

## Decision
- `release.yml` signs each image with **cosign keyless**: GitHub's OIDC token for the job is exchanged with
  Sigstore for a short-lived certificate whose identity is
  `https://github.com/mohammedusamakazi/muk-delivery-platform/.github/workflows/release.yml@refs/heads/main`.
  The signature is recorded in the public Rekor transparency log.
- It also creates an **SPDX SBOM** with Syft and attaches it as a signed attestation (`cosign attest`).
- It **verifies both** with the same identity the cluster requires before it proposes the release.
- cosign is pinned to the v2 line, whose signature format the pinned Kyverno release verifies.

## Consequences
- No signing keys exist anywhere. Releases signed from another branch or workflow are refused at admission.
- Signing depends on the public Sigstore service being available at release time.
- Anyone can verify an image with one `cosign verify` command (in every release pull request).

## Alternatives considered
- **cosign with a key pair:** a long-lived secret to protect and rotate. Rejected.
- **Notation (Notary v2):** a good standard; smaller ecosystem for keyless identities today.
