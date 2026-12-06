"""Generates hero.svg and architecture.svg: python3 docs/diagrams/generate.py docs/diagrams

Same visual language as muk-platform-modernization: navy #121A2B, teal #0E7C6B, off-white #F6F5F1,
Inter, thin strokes, no icons.
"""

import sys
from html import escape

NAVY, TEAL, OFF, WHITE, MINT = "#121A2B", "#0E7C6B", "#F6F5F1", "#FFFFFF", "#E3F0EC"
FONT = "Inter, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif"


class Svg:
    def __init__(self, w, h, title):
        self.w, self.h, self.parts = w, h, []
        self.head = (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
            f'font-family="{FONT}" role="img" aria-labelledby="title">'
            f'<title id="title">{escape(title)}</title>'
            '<defs>'
            f'<marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{TEAL}"/></marker>'
            f'<marker id="arrow-navy" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{NAVY}"/></marker>'
            '</defs>'
        )
        self.rect(0, 0, w, h, rx=16, fill=OFF, stroke="none")

    def add(self, s):
        self.parts.append(s)

    def rect(self, x, y, w, h, rx=10, fill=WHITE, stroke=NAVY, sw=1.5, dash=None, opacity=None):
        extra = f' stroke-dasharray="{dash}"' if dash else ""
        extra += f' fill-opacity="{opacity}"' if opacity else ""
        st = "" if stroke == "none" else f' stroke="{stroke}" stroke-width="{sw}"'
        self.add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}"{st}{extra}/>')

    def text(self, x, y, s, size=13, weight=400, fill=NAVY, anchor="middle", opacity=None, spacing=None):
        extra = f' fill-opacity="{opacity}"' if opacity else ""
        extra += f' letter-spacing="{spacing}"' if spacing else ""
        self.add(
            f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" fill="{fill}" '
            f'text-anchor="{anchor}"{extra}>{escape(s)}</text>'
        )

    def line(self, x1, y1, x2, y2, color=TEAL, sw=1.5, arrow=True, dash=None):
        marker = (' marker-end="url(#arrow)"' if color == TEAL else ' marker-end="url(#arrow-navy)"') if arrow else ""
        d = f' stroke-dasharray="{dash}"' if dash else ""
        self.add(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{sw}"{d}{marker}/>')

    def path(self, d, color=TEAL, sw=1.5, arrow=True, dash=None):
        marker = (' marker-end="url(#arrow)"' if color == TEAL else ' marker-end="url(#arrow-navy)"') if arrow else ""
        ds = f' stroke-dasharray="{dash}"' if dash else ""
        self.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{sw}"{ds}{marker}/>')

    def label(self, x, y, s):  # small caps section label
        self.text(x, y, s, size=12, weight=700, fill=TEAL, anchor="start", spacing=1.2)

    def pill(self, x, y, w, h, s, dark=True, size=13):
        self.rect(x, y, w, h, rx=h / 2, fill=NAVY if dark else WHITE, stroke=NAVY)
        self.text(x + w / 2, y + h / 2 + size * 0.36, s, size=size, weight=600, fill=OFF if dark else NAVY)

    def card(self, x, y, w, h, title, lines=(), fill=WHITE, title_size=15, accent=False):
        self.rect(x, y, w, h, fill=fill, stroke=TEAL if accent else NAVY, sw=2 if accent else 1.5)
        self.text(x + w / 2, y + 26, title, size=title_size, weight=700)
        for i, s in enumerate(lines):
            self.text(x + w / 2, y + 48 + i * 18, s, size=12, opacity=0.75)

    def db(self, cx, top, w, h, s, size=12):
        rx = w / 2
        self.add(
            f'<path d="M{cx - rx},{top} v{h} a{rx},6 0 0 0 {w},0 v-{h}" fill="{MINT}" stroke="{NAVY}" stroke-width="1.5"/>'
        )
        self.add(f'<ellipse cx="{cx}" cy="{top}" rx="{rx}" ry="6" fill="{MINT}" stroke="{NAVY}" stroke-width="1.5"/>')
        self.text(cx, top + h / 2 + 8, s, size=size, weight=500)

    def save(self, path):
        open(path, "w").write(self.head + "".join(self.parts) + "</svg>\n")


def hero(path):
    s = Svg(1200, 560, "MUK delivery platform: signed releases, promotion by pull request, and canaries "
                       "that are promoted or rolled back automatically on live metrics")
    s.text(48, 62, "MUK delivery platform", size=30, weight=700, anchor="start")
    s.text(48, 94, "Git is the only way into production. Bad releases roll themselves back.", size=16,
           anchor="start", opacity=0.72)

    # Five stages, left to right.
    stages = [
        ("RELEASE", "GitHub Actions", ["build · Trivy gate", "SPDX SBOM", "cosign keyless sign"]),
        ("PROPOSE", "Pull request", ["new digests for dev", "review = the only", "way to deploy"]),
        ("RECONCILE", "Argo CD", ["pulls from Git", "nothing pushes to", "the cluster"]),
        ("ADMIT", "Kyverno gate", ["signed by release.yml", "pinned by digest", "limits declared"]),
        ("RELEASE SAFELY", "Argo Rollouts", ["canary 20% → 50%", "judged on Prometheus", "canary pods only"]),
    ]
    x, y, w, h, gap = 48, 128, 200, 168, 26
    for i, (tag, title, lines) in enumerate(stages):
        cx = x + i * (w + gap)
        s.rect(cx, y, w, h, fill=WHITE, stroke=TEAL if i == 4 else NAVY, sw=2 if i == 4 else 1.5)
        s.text(cx + 18, y + 28, f"{i + 1}  ·  {tag}", size=11, weight=700, fill=TEAL, anchor="start", spacing=1.1)
        s.text(cx + 18, y + 60, title, size=18, weight=700, anchor="start")
        for j, line in enumerate(lines):
            s.text(cx + 18, y + 92 + j * 22, line, size=13, anchor="start", opacity=0.78)
        if i < 4:
            s.line(cx + w + 3, y + h / 2, cx + w + gap - 3, y + h / 2)

    # Canary timeline under stage 5 spanning the width.
    ty = 340
    s.rect(48, ty, 1104, 172, fill=WHITE)
    s.label(72, ty + 30, "EVERY RELEASE IS A CANARY  ·  NO HUMAN IN THE LOOP")
    steps = [("20%", "of traffic"), ("analysis", "5xx ≤ 1% · p95 ≤ 0.5 s"), ("50%", "of traffic"),
             ("analysis", "same checks"), ("100%", "promoted")]
    sx, sw_, sgap, sy = 72, 150, 20, ty + 52
    for i, (big, small) in enumerate(steps):
        bx = sx + i * (sw_ + sgap)
        is_analysis = big == "analysis"
        fill = MINT if is_analysis else (TEAL if i == 4 else OFF)
        s.rect(bx, sy, sw_, 56, rx=8, fill=fill, stroke=TEAL if i == 4 else NAVY)
        tc = OFF if i == 4 else NAVY
        s.text(bx + sw_ / 2, sy + 24, big, size=15, weight=700, fill=tc)
        s.text(bx + sw_ / 2, sy + 43, small, size=11, fill=tc, opacity=0.85 if i == 4 else 0.7)
        if i < 4:
            s.line(bx + sw_ + 2, sy + 28, bx + sw_ + sgap - 2, sy + 28)
    # Abort branch from the first analysis.
    ax = sx + (sw_ + sgap) + sw_ / 2
    s.path(f"M{ax},{sy + 56} V{sy + 86} H{ax + 236}", color=NAVY, dash="5 4")
    s.text(ax + 12, sy + 79, "any check fails", size=12, weight=600, anchor="start")
    s.pill(ax + 240, sy + 70, 330, 32, "abort: 100% back to stable · canary scaled down", dark=True, size=12)
    # Right side note
    s.text(940, sy + 24, "Proven in CI", size=13, weight=700, anchor="start")
    s.text(940, sy + 43, "a broken canary is", size=12, anchor="start", opacity=0.75)
    s.text(940, sy + 61, "rolled back; a good", size=12, anchor="start", opacity=0.75)
    s.text(940, sy + 79, "one promotes itself", size=12, anchor="start", opacity=0.75)
    s.save(path)


def architecture(path):
    s = Svg(1200, 760, "Container view: GitHub builds, signs and proposes; each cluster's Argo CD pulls Git; "
                       "Kyverno admits only signed, digest-pinned images; Argo Rollouts shifts Gateway API "
                       "weights and judges canaries on Prometheus")
    s.text(48, 56, "Architecture", size=26, weight=700, anchor="start")
    s.text(48, 84, "One cluster per environment. Nothing outside the cluster holds cluster credentials.",
           size=15, anchor="start", opacity=0.72)

    # GitHub column.
    gx, gy, gw = 48, 116, 300
    s.rect(gx, gy, gw, 600, fill=WHITE)
    s.label(gx + 20, gy + 30, "GITHUB")
    s.card(gx + 20, gy + 48, gw - 40, 70, "muk-platform-modernization", ["service source, pinned commit"],
           fill=OFF, title_size=13)
    s.line(gx + gw / 2, gy + 118, gx + gw / 2, gy + 146)
    s.card(gx + 20, gy + 148, gw - 40, 108, "release.yml",
           ["build → Trivy gate → push by digest", "Syft SBOM · cosign keyless", "sign + attest → verify"],
           fill=OFF, title_size=14, accent=True)
    s.line(gx + gw / 2, gy + 256, gx + gw / 2, gy + 284)
    s.card(gx + 20, gy + 286, gw - 40, 70, "GHCR", ["images · signatures · SBOMs"], fill=OFF, title_size=14)
    s.path(f"M{gx + 20},{gy + 202} H{gx + 8} V{gy + 432} H{gx + 18}", color=TEAL)
    s.card(gx + 20, gy + 388, gw - 40, 122, "this repository",
           ["gitops/envs/dev · stage · prod", "(image digests: the only", "thing a release changes)",
            "policies/ · gitops/bootstrap/"], fill=OFF, title_size=14)
    s.text(gx + gw / 2, gy + 534, "release PR → dev  ·  promote.yml PR → stage → prod", size=12, weight=600)
    s.text(gx + gw / 2, gy + 556, "merge = deploy; revert = roll back", size=12, opacity=0.75)

    # Cluster.
    cx, cy, cw, ch = 396, 116, 756, 600
    s.rect(cx, cy, cw, ch, fill=WHITE)
    s.label(cx + 20, cy + 30, "KUBERNETES CLUSTER  ·  ONE PER ENVIRONMENT")
    s.text(cx + cw - 20, cy + 30, "kind in CI  ·  EKS optional", size=12, anchor="end", opacity=0.7)

    # Top row: Argo CD, Kyverno, Prometheus.
    s.card(cx + 20, cy + 48, 220, 92, "Argo CD", ["app-of-apps, sync waves", "pulls Git every minute"],
           fill=OFF, accent=True)
    s.card(cx + 268, cy + 48, 220, 92, "Kyverno", ["admission: signed ·", "digest · limits"], fill=OFF, accent=True)
    s.card(cx + 516, cy + 48, 220, 92, "Prometheus", ["scrapes every pod,", "keeps the canary hash"], fill=OFF)

    # Git pull arrow from repo to Argo CD.
    s.path(f"M{gx + gw - 20},{gy + 450} H{cx - 14} V{cy + 94} H{cx + 18}", color=TEAL)
    s.text(gx + gw + 6, gy + 442, "pull", size=11, weight=600, anchor="start")
    # Kyverno verifies against GHCR + Sigstore.
    s.path(f"M{cx + 430},{cy + 48} V{cy - 10} H{gx + gw + 14} V{gy + 321} H{gx + gw - 22}", color=NAVY, dash="5 4")
    s.text(cx + 442, cy - 16, "verify signature + SBOM attestation (GHCR, Sigstore)", size=11, weight=600,
           anchor="start")

    # Middle: Argo Rollouts and Envoy Gateway.
    s.card(cx + 20, cy + 176, 220, 92, "Argo Rollouts", ["canary 20% → 50% → 100%", "Gateway API plugin"],
           fill=OFF, accent=True)
    s.card(cx + 268, cy + 176, 220, 92, "Envoy Gateway", ["muk-gateway · HTTPRoutes", "stable / canary weights"],
           fill=OFF)
    s.card(cx + 516, cy + 176, 220, 92, "synthetic shopper", ["k6, a few requests/s", "so canaries are measured"],
           fill=OFF)
    s.line(cx + 240, cy + 222, cx + 266, cy + 222)
    s.line(cx + 514, cy + 222, cx + 490, cy + 222)
    # Rollouts asks Prometheus.
    s.path(f"M{cx + 130},{cy + 176} V{cy + 162} H{cx + 626} V{cy + 142}", color=NAVY, dash="5 4")
    s.text(cx + 520, cy + 157, "analysis queries", size=11, weight=600)
    # Argo CD syncs the storefront.
    s.path(f"M{cx + 20},{cy + 120} H{cx + 8} V{cy + 340} H{cx + 18}", color=TEAL)

    # Storefront namespace.
    nx, ny, nw, nh = cx + 20, cy + 300, cw - 40, 280
    s.rect(nx, ny, nw, nh, fill=OFF, stroke=NAVY, dash="6 4")
    s.label(nx + 20, ny + 28, "NAMESPACE muk  ·  THE STOREFRONT (gitops/envs/<env>)")
    names = ["catalog", "inventory", "orders", "payments"]
    for i, n in enumerate(names):
        bx = nx + 20 + i * 172
        s.rect(bx, ny + 46, 156, 84, fill=WHITE)
        s.text(bx + 78, ny + 70, n, size=14, weight=700)
        s.text(bx + 78, ny + 90, "Rollout", size=11, opacity=0.7)
        s.rect(bx + 12, ny + 100, 62, 22, rx=11, fill=NAVY, stroke=NAVY)
        s.text(bx + 43, ny + 115, "stable", size=11, weight=600, fill=OFF)
        s.rect(bx + 82, ny + 100, 62, 22, rx=11, fill=MINT, stroke=TEAL)
        s.text(bx + 113, ny + 115, "canary", size=11, weight=600)
    # Data row.
    for i, n in enumerate(["catalog-db", "inventory-db", "orders-db", "payments-db"]):
        s.db(nx + 98 + i * 172, ny + 162, 120, 34, n, size=11)
    s.rect(nx + 20, ny + 226, 324, 36, rx=8, fill=WHITE)
    s.text(nx + 182, ny + 249, "Redpanda (Kafka API) · events between services", size=12, weight=500)
    s.rect(nx + 364, ny + 226, 172, 36, rx=8, fill=WHITE)
    s.text(nx + 450, ny + 249, "LegacyPay (simulated)", size=12, weight=500)
    s.rect(nx + 556, ny + 226, 140, 36, rx=8, fill=WHITE)
    s.text(nx + 626, ny + 249, "seed + topic jobs", size=12, weight=500)
    # Envoy routes to storefront.
    s.path(f"M{cx + 378},{cy + 268} V{cy + 298}", color=TEAL)
    s.save(path)


if __name__ == "__main__":
    out = sys.argv[1]
    hero(f"{out}/hero.svg")
    architecture(f"{out}/architecture.svg")
    print("ok")
