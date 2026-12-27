#!/usr/bin/env python3
"""Vẽ banner động cho README từ chính lưới pixel của logo và linh thú: python3 tools/banner.py"""
import math, pathlib, re, runpy

ROOT = pathlib.Path(__file__).resolve().parent.parent
logo = runpy.run_path(str(ROOT / "tools/icon.py"))
swift = (ROOT / "Views/BeastForms.swift").read_text()
hexa = lambda v: f"#{v:06X}"

# Màu chế độ tối trong Views/Beasts.swift: thân, bóng, rồi vị trí hai cặp chân và độ dài chân.
BEASTS = {"phoenix": (0x9DBB73, 0x6E8F48, [(6, 0)], 2), "dragon": (0xE08A6A, 0xB55B3C, [(3, 0), (8, .35)], 2),
          "qilin": (0x74ACDE, 0x4580B4, [(2, 0), (9, .35)], 3), "turtle": (0xA5A0E6, 0x726CBE, [(2, 0), (9, .5)], 2)}
SHARED = {"L": 0xF0E4CC, "G": 0xF2C14E, "A": 0xDCD9CF, "E": 0x0F0F0E}
FONT = {"H": "X...X X...X X...X XXXXX X...X X...X X...X", "E": "XXXXX X.... X.... XXXX. X.... X.... XXXXX",
        "L": "X.... X.... X.... X.... X.... X.... XXXXX", "I": "XXX .X. .X. .X. .X. .X. XXX", "O": ".XXX. X...X X...X X...X X...X X...X .XXX.",
        "U": "X...X X...X X...X X...X X...X X...X .XXX.", "B": "XXXX. X...X X...X XXXX. X...X X...X XXXX."}


def cells(rows, colors, size, x0=0, y0=0, only=None):
    """Gộp các ô liền nhau cùng màu thành một hình chữ nhật cho nhẹ file."""
    out = []
    for y, row in enumerate(rows):
        for m in re.finditer(r"(.)\1*", row):
            c = m[1]
            if c in colors and (only is None or c in only):
                out.append(f'<rect x="{x0 + m.start() * size:g}" y="{y0 + y * size:g}" width="{len(m[0]) * size:g}" height="{size:g}" fill="{hexa(colors[c])}"/>')
    return "".join(out)


def beast(name, px):
    body, shade, legs, length = BEASTS[name]
    colors = {"B": body, "D": shade, **SHARED}
    rows = re.findall(r'"([^"]+)"', re.search(rf"case \(\.{name}, 3\): \[(.*?)\]", swift, re.S)[1])
    out, top = cells(rows, colors, px), len(rows) * px
    for f in range(4):  # bốn khung bước chân, cùng công thức với app
        feet = ""
        for x, phase in legs:
            for side, tint in ((.5, "D"), (0, "B")):
                swing = math.sin((f / 4 + phase + side) * 2 * math.pi)
                for i in range(length):
                    lx = x + side + swing * (1.2 if i == 0 else .5)
                    ly = length - 1 - i - max(0, swing) * .6
                    feet += f'<rect x="{lx * px:.1f}" y="{top + ly * px:.1f}" width="{px}" height="{px}" fill="{hexa(colors["G" if i == 0 else tint])}"/>'
        out += f'<g class="f f{f}">{feet}</g>'
    return out, top + length * px


def word(text, size, x, y, color):
    out = ""
    for ch in text:
        rows = FONT[ch].split()
        out += cells(rows, {"X": color}, size, x, y)
        x += (len(rows[0]) + 1) * size
    return out


STEP = """.f{opacity:0;animation:step .6s infinite step-end}.f1{animation-delay:-.45s}.f2{animation-delay:-.3s}.f3{animation-delay:-.15s}
@keyframes step{0%{opacity:1}25%{opacity:0}}"""
for name in BEASTS:
    drawing, height = beast(name, 5)
    (ROOT / f"docs/images/{name}.svg").write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="-6 {height - 78} 92 82" shape-rendering="crispEdges"><style>{STEP}
@media (prefers-reduced-motion:reduce){{.f{{animation:none}}.f0{{opacity:1}}}}</style>{drawing}</svg>
''')

W, H, GROUND = 1200, 440, 392
art, colors = logo["ART"], logo["COLORS"]
herd = ""
for i, name in enumerate(BEASTS):
    drawing, height = beast(name, 5)
    herd += f'<g transform="translate({i * 118} {GROUND - height})"><g class="hop" style="animation-delay:{-i * .7:.1f}s">{drawing}</g></g>'
beat = "h70l8 -5l8 5h16l5 6l8 -28l10 38l7 -16h18l9 -8l10 8h12" * 4
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" role="img" shape-rendering="crispEdges" aria-label="Helio Hub. Live well, and four pixel beasts evolve.">
<style>
{STEP}
.hop{{animation:hop 2.8s infinite cubic-bezier(.3,0,.5,1)}}@keyframes hop{{0%,76%,100%{{transform:none}}88%{{transform:translateY(-16px)}}}}
.herd{{animation:walk 22s -11s infinite linear}}@keyframes walk{{from{{transform:translateX(-520px)}}to{{transform:translateX({W + 20}px)}}}}
.sun{{animation:beat 1.1s infinite;transform-box:fill-box;transform-origin:center}}@keyframes beat{{0%,40%,100%{{transform:none}}12%{{transform:scale(1.16)}}26%{{transform:scale(1.04)}}}}
.ecg{{stroke-dasharray:150 850;animation:run 3.3s infinite linear}}@keyframes run{{from{{stroke-dashoffset:1000}}to{{stroke-dashoffset:0}}}}
text{{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif}}
@media (prefers-reduced-motion:reduce){{.f,.hop,.sun,.ecg,.herd{{animation:none}}.f0{{opacity:1}}.herd{{transform:translateX(620px)}}}}
</style>
<rect width="{W}" height="{H}" fill="{hexa(logo["INK"])}"/>
<rect x="10" y="10" width="{W - 20}" height="{H - 20}" fill="none" stroke="#FAF3E8" stroke-width="2"/><rect x="17" y="17" width="{W - 34}" height="{H - 34}" fill="none" stroke="#FAF3E8" stroke-opacity=".45"/>
<g transform="translate(40 42)">{cells(art, colors, 11, only=set(colors) - set("yrR"))}<g class="sun">{cells(art, colors, 11, only=set("yrR"))}</g></g>
{word("HELIO", 13, 400, 84, 0xFAF3E8)}{word("HUB", 13, 790, 84, 0xF6B82E)}
<text x="400" y="226" fill="#FAF3E8" font-size="33" font-weight="600">Live well, and four pixel beasts evolve.</text>
<text x="400" y="266" fill="#B3AAA0" font-size="24">An open-source iPhone app for the Amazfit Helio Strap</text>
<path d="M400 310{beat}" fill="none" stroke="#3D352D" stroke-width="3" shape-rendering="auto"/>
<path class="ecg" pathLength="1000" d="M400 310{beat}" fill="none" stroke="#F47BA8" stroke-width="3" shape-rendering="auto"/>
<path d="M18 {GROUND}H{W - 18}" stroke="#3D352D" stroke-width="2"/>
<clipPath id="c"><rect x="18" y="18" width="{W - 36}" height="{H - 36}"/></clipPath><g clip-path="url(#c)"><g class="herd">{herd}</g></g>
</svg>
'''
(ROOT / "docs/images/banner.svg").write_text(svg)
