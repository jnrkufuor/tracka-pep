"""PREVIEW ONLY (branch icon-packs-preview): six candidate icon styles for
Tracka, drawn from one set of shapes, written to
app/lib/widgets/icon_packs.g.dart so the real screens can be pictured with
each. Only the glyph changes: icons stay one colour ("C", white or black),
and every screen keeps its own design and coloured circles."""
import math, re, sys
sys.path.insert(0, 'scripts')
src = open('scripts/build_brand.py').read()
block = src[src.index('LINE_ICONS'):]
LINE = dict(re.findall(r'\n\s*"([a-z0-9-]+)":\s*\'([^\n]*)\',', block))

def star(cx, cy, r1, r2, n=5, rot=-90):
    p = []
    for i in range(n * 2):
        r = r1 if i % 2 == 0 else r2
        a = math.radians(rot + i * 180 / n)
        p.append(f'{cx + r * math.cos(a):.1f},{cy + r * math.sin(a):.1f}')
    return 'M' + ' L'.join(p) + ' Z'
def circ(cx, cy, r): return f'M{cx - r} {cy} A{r} {r} 0 1 0 {cx + r} {cy} A{r} {r} 0 1 0 {cx - r} {cy} Z'
def rect(x, y, w, h, rx=3):
    return (f'M{x + rx} {y} H{x + w - rx} Q{x + w} {y} {x + w} {y + rx} V{y + h - rx} Q{x + w} {y + h} {x + w - rx} {y + h} '
            f'H{x + rx} Q{x} {y + h} {x} {y + h - rx} V{y + rx} Q{x} {y} {x + rx} {y} Z')
S = lambda d: (d, 'solid'); L = lambda d: (d, 'line'); A = lambda d: (d, 'accent')

# Hand-drawn base shapes for the icons people see most (app names).
BASE = {
  'home': [S('M8 23 L24 9 L40 23 V40 H8 Z'), A('M20 40 V30 H28 V40')],
  'pitch': [S(rect(6, 9, 36, 30, 4)), L('M24 9 V39'), A(circ(24, 24, 6))],
  'you': [S(circ(24, 16, 7.5)), S('M9 41 C9 32 15 27 24 27 C33 27 39 32 39 41 Z')],
  'plus': [L('M24 9 V39 M9 24 H39')],
  'bell': [S('M12 33 V22 A12 12 0 0 1 36 22 V33 L40 37 H8 Z'), L('M20 42 H28')],
  'settings': [L('M6 15 H42 M6 33 H42'), S(rect(12, 10, 9, 10, 2.5)), S(rect(27, 28, 9, 10, 2.5))],
  'calendar': [S(rect(7, 11, 34, 30, 4)), A('M7 20 H41'), L('M16 6 V14 M32 6 V14')],
  'goal': [L('M5 39 V11 H43 V39'), A('M14 11 V30 M24 11 V30 M34 11 V30 M5 20 H43 M5 30 H43')],
  'kickabout': [S(circ(29, 25, 12.5)), A(star(29, 25, 5.5, 5.5)), L('M3 18 H11 M5 26 H12 M3 34 H13')],
  'users': [S(circ(17, 16, 6)), S('M5 39 C5 30 10 26 17 26 C24 26 29 30 29 39 Z'), S(circ(34, 18, 5)), S('M27 39 C28 33 31 29 35 29 C40 29 43 33 43 39 Z')],
  'school': [S('M24 13 C18 9 11 9 5 11 V39 C11 37 18 37 24 41 C30 37 37 37 43 39 V11 C37 9 30 9 24 13 Z'), A('M24 13 V41')],
  'trial': [S(rect(10, 10, 28, 32, 4)), A(rect(18, 6, 12, 8, 2)), A(star(24, 28, 8, 3.6))],
  'moon': [S('M31 7 A17 17 0 1 0 41 33 A14 14 0 0 1 31 7 Z')],
  'camera': [S('M6 16 H15 L19 10 H29 L33 16 H42 V40 H6 Z'), A(circ(24, 28, 7))],
  'clip': [S(rect(6, 11, 36, 26, 6)), A('M21 18 L31 24 L21 30 Z')],
  'chart': [L('M6 38 L18 26 L26 32 L40 16 M31 16 H40 V25')],
  'target': [S(circ(24, 24, 16)), A(circ(24, 24, 9)), S(circ(24, 24, 3.5))],
  'heart': [S('M24 40 C10 30 6 23 6 17 A9 9 0 0 1 24 13 A9 9 0 0 1 42 17 C42 23 38 30 24 40 Z')],
  'shield': [S('M24 6 L39 12 V24 C39 32 32 38 24 42 C16 38 9 32 9 24 V12 Z'), A('M17 24 L22 29 L31 19')],
  'flag': [L('M11 42 V6'), S('M11 8 H37 L31 16 L37 24 H11 Z')],
  'lock': [S(rect(10, 21, 28, 21, 4)), L('M16 21 V15 A8 8 0 0 1 32 15 V21'), A('M24 29 V34')],
  'star': [S(star(24, 25, 18, 8))],
  'bookmark': [S('M13 6 H35 V42 L24 33 L13 42 Z')],
  'search': [S(circ(21, 21, 11)), L('M29 29 L40 40')],
  'chevron': [L('M18 12 L30 24 L18 36')], 'back': [L('M30 12 L18 24 L30 36')], 'close': [L('M12 12 L36 36 M36 12 L12 36')],
  'check': [L('M10 25 L20 35 L38 13')],
}

def parts_of(name):
    """The rest: read from today's line icons (outline = line, filled = solid)."""
    if name in BASE: return BASE[name]
    out = []
    for tag, attrs in re.findall(r'<(path|circle|rect|polygon|polyline|line)\b([^>]*)/?>', LINE[name]):
        filled = 'fill="C"' in attrs
        geo = re.sub(r'\s(fill|stroke|stroke-width|stroke-linecap|stroke-linejoin)="[^"]*"', '', attrs).strip().rstrip('/')
        d = None
        g = dict(re.findall(r'([a-z-]+)="([^"]*)"', geo))
        if tag == 'path': d = g['d']
        elif tag == 'circle': d = circ(float(g['cx']), float(g['cy']), float(g['r']))
        elif tag == 'rect': d = rect(float(g['x']), float(g['y']), float(g['width']), float(g['height']), float(g.get('rx', 0)))
        elif tag in ('polygon', 'polyline'):
            pts = g['points'].split()
            d = 'M' + ' L'.join(pts) + (' Z' if tag == 'polygon' else '')
        elif tag == 'line': d = f'M{g["x1"]} {g["y1"]} L{g["x2"]} {g["y2"]}'
        out.append((d, 'solid' if filled else 'line'))
    return out

CUT = 'fill="#000" fill-opacity=".42"'
CUTS = 'stroke="#000" stroke-opacity=".42"'
def closed(d): return d.rstrip().endswith('Z')

def pep(w=1.0, fill=False):
    return (f'<path d="M9 24 H39" stroke="C" stroke-width="{3*w:.1f}" stroke-linecap="round" fill="none"/>'
            f'<circle cx="24" cy="24" r="13" stroke="C" stroke-width="{6*w:.1f}" fill="none"/><circle cx="24" cy="24" r="6.5" fill="C" stroke="none"/>')

CURLS = {'home': (18, 40), 'pitch': (12, 39), 'you': (18, 41), 'bell': (16, 37), 'calendar': (14, 41), 'goal': (16, 39),
         'kickabout': (24, 37), 'users': (10, 39), 'school': (11, 37), 'trial': (15, 42), 'moon': (14, 34), 'camera': (12, 40),
         'clip': (12, 37), 'chart': (8, 42), 'target': (17, 39), 'heart': (17, 35), 'shield': (17, 38), 'flag': (11, 42),
         'lock': (15, 42), 'star': (18, 37), 'bookmark': (18, 37), 'settings': (10, 33)}

def loop(n, ps):
    st = 'fill="none" stroke="C" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"'
    o = [f'<path d="{d}" {st}/>' for d, r in ps]
    if n in CURLS:
        x, y = CURLS[n]
        o.append(f'<path d="M{x} {y} c0 -5 3 -10 7 -11 c4 -1 6 3 3 6 c-3 3 -9 2 -10 -2 c-1 -3 2 -6 6 -6" {st}/>')
    return ''.join(o)

def duo(n, ps):
    o = []
    for d, r in ps:
        if r == 'accent' and closed(d): o.append(f'<path d="{d}" fill="C" stroke="C" stroke-width="2" stroke-linejoin="round"/>')
        elif r == 'accent': o.append(f'<path d="{d}" fill="none" stroke="C" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>')
        else: o.append(f'<path d="{d}" fill="none" stroke="C" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>')
    return ''.join(o)

def _filled(ps, w_line=5.5, w_solid=3, cap='round'):
    o = []
    for d, r in ps:
        if r == 'solid': o.append(f'<path d="{d}" fill="C" stroke="C" stroke-width="{w_solid}" stroke-linejoin="round"/>')
        elif r == 'line': o.append(f'<path d="{d}" fill="none" stroke="C" stroke-width="{w_line}" stroke-linecap="{cap}" stroke-linejoin="round"/>')
        elif closed(d): o.append(f'<path d="{d}" {CUT} stroke="none"/>')
        else: o.append(f'<path d="{d}" fill="none" {CUTS} stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>')
    return ''.join(o)

def block(n, ps):
    shadow = _filled(ps, 6, 4, 'square').replace('fill="C"', 'fill="#000" fill-opacity=".38"').replace('stroke="C"', 'stroke="#000" stroke-opacity=".38"')
    return f'<g transform="translate(3 3)">{shadow}</g>{_filled(ps, 6, 4, "square")}'

def solid(n, ps): return _filled(ps, 5, 2.5)

def soft(n, ps):
    # "Blob" in one colour: a fat, rounded outline, like it was inflated;
    # details filled in.
    o = []
    for d, r in ps:
        if r == 'accent' and closed(d): o.append(f'<path d="{d}" fill="C" stroke="C" stroke-width="3" stroke-linejoin="round"/>')
        else: o.append(f'<path d="{d}" fill="none" stroke="C" stroke-width="5.6" stroke-linecap="round" stroke-linejoin="round"/>')
    return ''.join(o)

def sticker(n, ps):
    tilt = [-8, 6, -4, 7, -6, 5][sum(map(ord, n)) % 6]
    outline = _filled(ps, 9.5, 7).replace('fill="C"', 'fill="#000" fill-opacity=".55"').replace('stroke="C"', 'stroke="#000" stroke-opacity=".55"')
    return f'<g transform="rotate({tilt} 24 24)">{outline}{_filled(ps, 5.5, 3)}</g>'

PACKS = {'loop': loop, 'duo': duo, 'block': block, 'solid': solid, 'soft': soft, 'sticker': sticker}

lines = ['// PREVIEW ONLY. Generated by scripts/build_icon_packs.py (branch icon-packs-preview).',
         '// Six candidate glyph styles; "C" = the icon colour. Not used unless TIcon.pack is set.', '',
         'const Map<String, Map<String, String>> iconPacks = {']
for p, fn in PACKS.items():
    lines.append(f"  '{p}': {{")
    for n in sorted(LINE):
        if n.endswith('-on'): continue
        body = pep(1.0) if n == 'pep' else fn(n, parts_of(n))
        lines.append(f"    '{n}': r'{body}',")
    lines.append('  },')
lines.append('};')
open('app/lib/widgets/icon_packs.g.dart', 'w').write('\n'.join(lines) + '\n')
print('icons per pack:', len([n for n in LINE if not n.endswith('-on')]))
