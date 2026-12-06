#!/usr/bin/env python3
"""Reads and writes the image digests of an environment (gitops/envs/<env>/kustomization.yaml).

The digests are the promotion surface of this repository: a release changes them in dev, a
promotion copies them from one environment to the next. Everything below the marker line in
the kustomization is owned by this script, so every change has the same shape and reviews well.

    set-images.py set dev catalog=sha256:... orders=sha256:...   # after a release
    set-images.py copy dev stage                                 # promote dev -> stage
    set-images.py show prod                                      # print the digests
    set-images.py check                                          # validate every environment

Standard library only, so it runs anywhere Python 3.9+ does.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENVS = ("dev", "stage", "prod")
SERVICES = ("catalog", "inventory", "orders", "payments", "legacypay")
REGISTRY = "ghcr.io/mohammedusamakazi/muk-delivery"
MARKER = "# --- images: managed by scripts/set-images.py"
DIGEST = re.compile(r"^sha256:[0-9a-f]{64}$")
PLACEHOLDER = "sha256:" + "0" * 64
ENTRY = re.compile(
    r"- name: muk-delivery/(?P<name>[a-z]+)\n\s+newName: (?P<repo>\S+)\n\s+digest: (?P<digest>\S+)"
)


def path(env: str) -> Path:
    if env not in ENVS:
        sys.exit(f"unknown environment {env!r} (want one of {', '.join(ENVS)})")
    return ROOT / "gitops" / "envs" / env / "kustomization.yaml"


def read(env: str) -> dict[str, str]:
    text = path(env).read_text()
    if MARKER not in text:
        sys.exit(f"{path(env)}: marker line not found")
    block = text[text.index(MARKER):]
    if "newTag" in block:
        sys.exit(f"{env}: images must be pinned by digest, found newTag")
    return {m["name"]: m["digest"] for m in ENTRY.finditer(block)}


def write(env: str, digests: dict[str, str]) -> None:
    for name, digest in digests.items():
        if name not in SERVICES:
            sys.exit(f"unknown service {name!r}")
        if not DIGEST.match(digest):
            sys.exit(f"{name}: {digest!r} is not a sha256 digest")
    text = path(env).read_text()
    head = text[: text.index(MARKER)]
    lines = [f"{MARKER} (release and promote pipelines). Digests only. ---", "images:"]
    for name in SERVICES:
        lines += [
            f"  - name: muk-delivery/{name}",
            f"    newName: {REGISTRY}/{name}",
            f"    digest: {digests[name]}",
        ]
    path(env).write_text(head + "\n".join(lines) + "\n")


def cmd_set(env: str, pairs: list[str]) -> None:
    digests = read(env)
    for pair in pairs:
        name, _, digest = pair.partition("=")
        digests[name] = digest
    write(env, digests)
    print(f"{env}: updated {', '.join(p.partition('=')[0] for p in pairs)}")


def cmd_copy(source: str, target: str) -> None:
    order = list(ENVS)
    if order.index(target) != order.index(source) + 1:
        sys.exit(f"promotion goes one step at a time (dev -> stage -> prod), not {source} -> {target}")
    digests = read(source)
    if PLACEHOLDER in digests.values():
        sys.exit(f"{source} has no release yet; nothing to promote")
    changed = [n for n in SERVICES if read(target).get(n) != digests[n]]
    write(target, digests)
    print(f"{source} -> {target}: {', '.join(changed) if changed else 'already identical'}")


def cmd_show(env: str) -> None:
    for name, digest in read(env).items():
        print(f"{name:10} {REGISTRY}/{name}@{digest}")


def cmd_check() -> None:
    problems = []
    for env in ENVS:
        digests = read(env)
        missing = sorted(set(SERVICES) - set(digests))
        if missing:
            problems.append(f"{env}: missing {', '.join(missing)}")
        for name, digest in digests.items():
            if not DIGEST.match(digest):
                problems.append(f"{env}: {name} digest {digest!r} is not sha256:<64 hex>")
        placeholders = [n for n, d in digests.items() if d == PLACEHOLDER]
        if placeholders:
            print(f"note: {env} still has placeholder digests (no release promoted yet)")
    if problems:
        sys.exit("\n".join(problems))
    print(f"ok: {len(ENVS)} environments, every image pinned by digest")


def main(argv: list[str]) -> None:
    if len(argv) >= 3 and argv[0] == "set":
        cmd_set(argv[1], argv[2:])
    elif len(argv) == 3 and argv[0] == "copy":
        cmd_copy(argv[1], argv[2])
    elif len(argv) == 2 and argv[0] == "show":
        cmd_show(argv[1])
    elif argv == ["check"]:
        cmd_check()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
