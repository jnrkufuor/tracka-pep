"""Build Touchline, Tracka's icon system (handbook ch. 9, workbook 77).

Touchline is Tracka's own icon language: 24x24 icons, ~1.75px lines, shapes
taken from pitch markings, and one signature: a small 45-degree diagonal cut
in each icon, at the same place in the outline and the solid version.

What this script does, and why:

1. IMPORT (once, `--import Touchline.zip`): the supplied SVGs draw curves as
   thousands of tiny segments (about 2.8 MB for 200 icons). We flatten each
   outline, then drop points that don't change the shape by more than
   ~0.03 px (the RAMER-DOUGLAS-PEUCKER algorithm) and round to 0.1 units.
   Same look, a fraction of the size, so the app stays fast on low-end
   Android. Results go to design/touchline/{outline,solid}/*.svg.
2. NEW ICONS: icons Tracka needs that the pack lacks (a football, a tick,
   a chevron...) are drawn here as simple lines, turned into filled shapes
   with Skia's path ops (the same geometry engine Flutter uses), and given
   the signature cut by subtracting a 45-degree band. Same grid, same
   weight, same cut.
3. GENERATE: everything becomes app/lib/widgets/touchline.g.dart: one map
   of outline paths and one of solid paths, all on a 256-unit grid.

Run: python3 scripts/build_touchline.py [--import path/to/Touchline.zip]
Never hand-edit the generated files; change this script and run it again.
"""

import json
import math
import os
import re
import sys
import zipfile
from pathlib import Path

import pathops
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.svgLib.path import parse_path

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESIGN = os.path.join(ROOT, "design", "touchline")
OUT = os.path.join(ROOT, "app", "lib", "widgets", "touchline.g.dart")
W = 18.67  # 1.75 px at 24 px, on the 256-unit grid
CUT = 20.0  # the signature cut's width (measured from the supplied set)

# ───────────────────────────── 1. import + optimise


def _flatten(d):
    """The supplied paths use absolute M/L/Q/C/Z. Return closed polylines."""
    toks = re.findall(r"[MLQCZ]|-?\d*\.?\d+(?:e-?\d+)?", d)
    subs, cur, i, pt = [], [], 0, (0.0, 0.0)

    def num():
        nonlocal i
        v = float(toks[i])
        i += 1
        return v

    while i < len(toks):
        c = toks[i]
        i += 1
        if c == "M":
            if cur:
                subs.append(cur)
            pt = (num(), num())
            cur = [pt]
        elif c == "L":
            pt = (num(), num())
            cur.append(pt)
        elif c == "Q":
            cx, cy, x, y = num(), num(), num(), num()
            x0, y0 = pt
            for k in (1, 2, 3, 4):
                t = k / 4
                cur.append(
                    (
                        (1 - t) ** 2 * x0 + 2 * (1 - t) * t * cx + t * t * x,
                        (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t * t * y,
                    )
                )
            pt = (x, y)
        elif c == "C":
            c1x, c1y, c2x, c2y, x, y = (num() for _ in range(6))
            x0, y0 = pt
            for k in range(1, 9):
                t = k / 8
                u = 1 - t
                cur.append(
                    (
                        u**3 * x0 + 3 * u * u * t * c1x + 3 * u * t * t * c2x + t**3 * x,
                        u**3 * y0 + 3 * u * u * t * c1y + 3 * u * t * t * c2y + t**3 * y,
                    )
                )
            pt = (x, y)
        elif c == "Z":
            if cur:
                subs.append(cur)
            cur = []
    if cur:
        subs.append(cur)
    return subs


def _rdp(pts, eps):
    """Ramer-Douglas-Peucker: keep only the points that matter to the shape."""
    if len(pts) < 3:
        return pts
    (x1, y1), (x2, y2) = pts[0], pts[-1]
    dx, dy = x2 - x1, y2 - y1
    n = math.hypot(dx, dy) or 1e-9
    far, idx = 0.0, 0
    for k in range(1, len(pts) - 1):
        x, y = pts[k]
        dist = abs(dy * x - dx * y + x2 * y1 - y2 * x1) / n
        if dist > far:
            far, idx = dist, k
    if far <= eps:
        return [pts[0], pts[-1]]
    return _rdp(pts[: idx + 1], eps)[:-1] + _rdp(pts[idx:], eps)


def _f(v):
    s = f"{v:.1f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def optimise(d, eps=0.32):
    out = []
    for sub in _flatten(d):
        # split the ring at its first point so RDP keeps a closed shape
        ring = sub + [sub[0]]
        mid = len(ring) // 2
        pts = _rdp(ring[: mid + 1], eps)[:-1] + _rdp(ring[mid:], eps)
        pts = pts[:-1]
        if len(pts) < 3:
            continue
        out.append("M" + " ".join(f"{_f(x)} {_f(y)}" for x, y in pts) + "Z")
    return "".join(out)


def slug(name):
    return name.lower().replace(" ", "-")


def import_zip(path):
    z = zipfile.ZipFile(path)
    names = z.namelist()
    manifest = json.loads(z.read("manifest.json"))
    for v in ("outline", "solid"):
        os.makedirs(os.path.join(DESIGN, v), exist_ok=True)
    for e in manifest:
        for v in ("outline", "solid"):
            raw = z.read(f"{v}/{slug(e['name'])}.svg").decode()
            d = re.search(r' d="([^"]+)"', raw).group(1)
            write_svg(v, slug(e["name"]), optimise(d))
    for extra in ("manifest.json", "Phosphor-LICENSE.txt", "README.txt"):
        if extra in names:
            Path(DESIGN, extra).write_bytes(z.read(extra))


def write_svg(variant, name, d):
    Path(DESIGN, variant, f"{name}.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><path fill="currentColor" fill-rule="evenodd" d="{d}"/></svg>\n'
    )


def read_svg(variant, name):
    return re.search(r' d="([^"]+)"', open(os.path.join(DESIGN, variant, f"{name}.svg")).read()).group(1)


# ───────────────────────────── 2. new Touchline icons


def P(d):
    p = pathops.Path()
    parse_path(d, p.getPen())
    return p


def stroke(d, w=W, cap=pathops.LineCap.BUTT_CAP, join=pathops.LineJoin.MITER_JOIN):
    p = P(d)
    p.stroke(w, cap, join, 4)
    p.convertConicsToQuads()
    return p


def union(*ps):
    out = ps[0]
    for p in ps[1:]:
        out = pathops.op(out, p, pathops.PathOp.UNION)
    return out


def minus(a, b):
    return pathops.op(a, b, pathops.PathOp.DIFFERENCE)


def circ(cx, cy, r):
    return f"M{cx - r} {cy}A{r} {r} 0 1 0 {cx + r} {cy}A{r} {r} 0 1 0 {cx - r} {cy}Z"


def cut(cx, cy, length=64):
    """The signature: a 45-degree band, CUT wide, centred on (cx, cy)."""
    h, w = length / 2, CUT / 2
    pts = [(-w, -h), (w, -h), (w, h), (-w, h)]
    a = math.radians(45)
    rot = [(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in pts]
    return P("M" + "L".join(f"{x} {y}" for x, y in rot) + "Z")


def to_d(p):
    p = pathops.simplify(p)
    pen = SVGPathPen(None, ntos=_f)
    p.draw(pen)
    return pen.getCommands()


def pentagon(cx, cy, r, rot=-90):
    return (
        "M"
        + "L".join(
            f"{cx + r * math.cos(math.radians(rot + k * 72)):.1f} {cy + r * math.sin(math.radians(rot + k * 72)):.1f}"
            for k in range(5)
        )
        + "Z"
    )


def ball_parts(cx=128, cy=128, r=92):
    ring = stroke(circ(cx, cy, r))
    core = P(pentagon(cx, cy, r * 0.38))
    spokes = union(
        *[
            stroke(
                f"M{cx + r * 0.38 * math.cos(math.radians(-90 + k * 72))} {cy + r * 0.38 * math.sin(math.radians(-90 + k * 72))}"
                f"L{cx + r * math.cos(math.radians(-90 + k * 72))} {cy + r * math.sin(math.radians(-90 + k * 72))}",
                14,
            )
            for k in range(5)
        ]
    )
    return ring, core, spokes


def icon_ball():
    ring, core, spokes = ball_parts()
    outline = minus(union(ring, core, spokes), cut(190, 66))
    disc = P(circ(128, 128, 92 + W / 2))
    solid = minus(minus(disc, union(stroke(pentagon(128, 128, 35), 13), spokes)), cut(190, 66))
    solid = union(solid, P(pentagon(128, 128, 28)))
    return outline, solid


def icon_kickabout():
    ring, core, spokes = ball_parts(152, 128, 82)
    lines = union(stroke("M16 100H58"), stroke("M28 156H58"))
    outline = minus(union(ring, core, spokes, lines), cut(212, 70))
    disc = P(circ(152, 128, 82 + W / 2))
    solid = minus(minus(disc, union(stroke(pentagon(152, 128, 31), 13), spokes)), cut(212, 70))
    solid = union(solid, P(pentagon(152, 128, 25)), lines)
    return outline, solid


def icon_check():
    o = stroke("M40 134L100 194L216 70")
    s = stroke("M40 134L100 194L216 70", 30)
    return minus(o, cut(70, 164, 52)), minus(s, cut(70, 164, 60))


def icon_chevron():
    o = stroke("M92 44L176 128L92 212")
    s = stroke("M92 44L176 128L92 212", 30)
    return minus(o, cut(126, 78, 48)), minus(s, cut(126, 78, 56))


def icon_info():
    ring = stroke(circ(128, 128, 96))
    i_ = union(stroke("M128 116V184"), P(circ(128, 80, 13)))
    outline = minus(union(ring, i_), cut(196, 60))
    solid = minus(
        minus(P(circ(128, 128, 96 + W / 2)), union(stroke("M128 116V184", 22), P(circ(128, 80, 15)))),
        cut(196, 60),
    )
    return outline, solid


def icon_jump():
    base = stroke("M40 214H216")
    arrow = union(stroke("M128 176V52"), stroke("M76 104L128 52L180 104"))
    o = minus(union(base, arrow), cut(156, 76, 52))
    head = P("M128 36L196 108H152V180H104V108H60Z")
    s = minus(union(base, head), cut(156, 76, 60))
    return o, s


def icon_offline():
    arcs = union(
        *[
            stroke(
                f"M{128 - r * 0.7071} {204 - r * 0.7071}A{r} {r} 0 0 1 {128 + r * 0.7071} {204 - r * 0.7071}"
            )
            for r in (60, 112, 164)
            if r < 160
        ]
    )
    arcs = union(arcs, stroke("M12 88A164 164 0 0 1 244 88"))
    dot = P(circ(128, 204, 14))
    slash = stroke("M44 36L212 220")
    gap = stroke("M44 36L212 220", W + 24)
    o = union(minus(union(arcs, dot), gap), slash)
    s = union(
        minus(
            union(
                stroke("M12 88A164 164 0 0 1 244 88", 26),
                stroke("M50 126A110 110 0 0 1 206 126", 26),
                stroke("M86 162A60 60 0 0 1 170 162", 26),
                P(circ(128, 204, 18)),
            ),
            stroke("M44 36L212 220", 26 + 24),
        ),
        stroke("M44 36L212 220", 26),
    )
    return o, s


def icon_streak():
    flame = (
        "M128 20C140 64 196 92 196 156C196 196 166 232 128 232C90 232 60 200 60 160C60 128 76 108 92 92"
        "C94 116 104 130 118 136C110 96 116 56 128 20Z"
    )
    inner = "M128 150C140 166 152 176 152 196C152 210 141 220 128 220C115 220 104 210 104 196C104 178 118 168 128 150Z"
    o = minus(union(stroke(flame, W, join=pathops.LineJoin.ROUND_JOIN), P(inner)), cut(186, 92))
    s = minus(minus(P(flame), P(inner)), cut(186, 92))
    return o, s


def icon_goal():
    frame = stroke("M28 208V56H228V208", W + 2)
    net = union(stroke("M128 56V208", 11), stroke("M28 132H228", 11))
    o = minus(union(frame, net), cut(200, 70, 52))
    # Solid: the same goal, heavier (a filled goal reads as a window).
    s = minus(
        union(stroke("M28 208V56H228V208", W + 10), stroke("M128 56V208", 18), stroke("M28 132H228", 18)),
        cut(200, 70, 60),
    )
    return o, s


NEW = {
    "ball": icon_ball,
    "kickabout": icon_kickabout,
    "check": icon_check,
    "chevron": icon_chevron,
    "info": icon_info,
    "jump": icon_jump,
    "offline": icon_offline,
    "streak": icon_streak,
    "goal-net": icon_goal,
}


def build_new():
    for name, fn in NEW.items():
        o, s = fn()
        write_svg("outline", name, to_d(o))
        write_svg("solid", name, to_d(s))


# ───────────────────────────── 3. generate Dart


def generate():
    names = sorted(f[:-4] for f in os.listdir(os.path.join(DESIGN, "outline")) if f.endswith(".svg"))
    lines = [
        "// GENERATED by scripts/build_touchline.py. Do not edit by hand.",
        "// Touchline: Tracka's icon system. Paths on a 256-unit grid (24 px icons,",
        "// 1.75 px lines). Includes adaptations of Phosphor Icons (MIT, see",
        "// design/touchline/Phosphor-LICENSE.txt).",
        "",
        "const Map<String, String> touchlineOutline = {",
    ]
    for n in names:
        lines.append(f"  '{n}': '{read_svg('outline', n)}',")
    lines += ["};", "", "const Map<String, String> touchlineSolid = {"]
    for n in names:
        lines.append(f"  '{n}': '{read_svg('solid', n)}',")
    lines += ["};", ""]
    Path(OUT).write_text("\n".join(lines))
    print(f"{len(names)} icons, {os.path.getsize(OUT) // 1024} KB -> {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    if "--import" in sys.argv:
        import_zip(sys.argv[sys.argv.index("--import") + 1])
    build_new()
    generate()
