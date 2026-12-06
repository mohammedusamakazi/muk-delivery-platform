# 0003 · Promotion by pull request, pinned by digest

- **Status:** accepted
- **Date:** 2026-12-06

## Context
"Promote to prod" often means rebuilding, re-tagging or re-running a pipeline with different parameters.
What reaches prod may then differ from what was tested. Tags such as `:latest` or `:1.4` can be moved
to different bytes after review.

## Decision
- An environment references every image by **digest** (`image@sha256:…`). The admission policy refuses
  anything else.
- The digests live in one block at the end of each environment's kustomization, written only by
  [`scripts/set-images.py`](../../scripts/set-images.py).
- A **release** changes dev's block (pull request from `release.yml`). A **promotion** copies one
  environment's block to the next one (pull request from `promote.yml`), one step at a time:
  dev → stage → prod. Nothing is rebuilt.

## Consequences
- What prod runs is byte-for-byte what dev and stage ran, and the review of a promotion is a few digest lines.
- Rollback is `git revert` of the promotion pull request.
- Pull requests opened with `GITHUB_TOKEN` do not trigger workflows; they are closed and reopened once to
  run checks. A GitHub App removes that step.

## Alternatives considered
- **Tags per environment** (`:dev`, `:prod`): mutable and invisible in Git. Rejected.
- **Rebuild per environment:** different bytes in every environment. Rejected.
- **Argo CD Image Updater** writing back to Git: useful for dev, but a human-reviewed pull request is the
  point of the promotion step.
