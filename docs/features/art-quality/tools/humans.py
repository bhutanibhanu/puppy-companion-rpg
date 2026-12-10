#!/usr/bin/env python3
"""humans.py: the art-quality human generator (T5, D-202). Pure Python, no Godot, repo-relative.

Usage (from anywhere):
    python3 -I docs/features/art-quality/tools/humans.py [--out <dir>] [--preset male_light]
Writes the five layer sheets of the preset (body, bottom, shoes, top, hair) x (walk, idle) to <dir>
(default: the repo's assets/characters/), named player_<preset>_<layer>_<pose>.png, and a report JSON next to
this script's sample output (docs/features/art-quality/sample/humans_report.json).

Sources (CC0 1.0, cyanowl "32 pixel human sprites", https://opengameart.org/content/32-pixel-human-sprites),
copied verbatim to docs/features/art-quality/source/cyanowl/ (see the README there):
  human_sprites_ALL_3_frame00.png   base bodies (first frame of cyanowl's human_sprites_ALL_3.gif)
  human_sprites_0_HOODIE/JEANS/SHOES_frame00.png   the clothing overlays at the same coordinates
  human_sprites_hair.png            hair styles
  Human_Sprites_Smooth_SideWalking_strip8_0.png    the 8-frame smooth side walk (body only, facing right)

What it builds (the standard: docs/features/art-quality/standard.md):
  walk  8 frames x 4 rows (128x128): down and up = cyanowl's 8-frame cycles with their clothing overlays;
        sides = the 8-frame smooth side strip, aligned on the head (no drift), with the clothing assigned per
        body band (FRAME TABLE below: hands stay skin); right faces right, left is its exact mirror.
  idle  4 frames x 4 rows (64x128): stand, breathe (shoulders and chest up 1 px, head and feet still), stand,
        blink (eyes closed to a 1 px line; the up view repeats stand).
  Fit 34 -> 32 rows: one neck row and one shin row are removed (not rows through the torso); feet on row 31.
  Selective outline: every pixel on the figure's outer edge takes its material's outline colour (no growth).
  Tinted layers (bottom, top) stay grey or blue ramps: the game multiplies them by the player's colours.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..', '..', '..'))
sys.path.insert(0, HERE)
import pngio  # noqa: E402

SRC = os.path.join(HERE, '..', 'source', 'cyanowl')
LAYERS = ['body', 'bottom', 'shoes', 'top', 'hair']  # drawn bottom to top (players.json order)
FW, FH = 16, 32
ROWS = ['down', 'left', 'right', 'up']

# --- palette ------------------------------------------------------------------------------------
# Body (skin tone 0) colours in the source, by role.
SKIN_OUT = (200, 158, 118)
SKIN = {'o': (200, 158, 118), '1': (251, 215, 186), '0': (251, 231, 195), '?': (226, 191, 163), '3': (221, 179, 138),
        '2': (231, 188, 147), '4': (242, 207, 173)}
EYE_DARK = (55, 28, 0)
EYE_COLOURS = {(78, 34, 28), (55, 28, 0), (213, 218, 223), (128, 64, 0)}
# Outline colour per layer: the material darkened toward the ink #2B3038 (spec 05), never lighter than the material.
OUTLINE = {
    'body': (96, 56, 46),     # dark warm brown (skin)
    'bottom': (44, 43, 74),   # the jeans ramp's darkest, darker (tinted by bottom_color)
    'shoes': (36, 28, 23),    # the shoe colour darkened
    'top': (70, 68, 66),      # the hoodie ramp's darkest, darker (tinted by top_color)
    'hair': (72, 26, 28),     # dark red hair
}
SHOE = (62, 49, 40)  # the fixed shoe colour (#4a3a30 multiplied onto cyanowl's white shoes), as today
# The smooth strip has no clothing: its skin shades map onto the clothing ramps (shading and folds kept).
HOODIE_OF = {'0': (160, 156, 151), '1': (137, 135, 133), '?': (116, 114, 111), '3': (116, 114, 111),
             'o': (104, 102, 100), '2': (137, 135, 133), '4': (137, 135, 133)}
JEANS_OF = {'0': (103, 102, 136), '1': (89, 88, 128), '?': (70, 69, 112), '3': (89, 88, 125),
            'o': (60, 59, 98), '2': (89, 88, 128), '4': (89, 88, 128)}
SKIN_KEY = {v: k for k, v in SKIN.items()}
TONE_DY = (0, 112, 225)  # the base sheet holds three skin tones, 112 px apart

# --- the cast (Phase B, D-205): every human sheet comes from one generator -------------------------------
# kind 'player': five layer sheets (the game tints top and bottom). kind 'npc': one baked sheet, its colours fixed.
HAIR_X = {'male': {'red': 27, 'blond': 69, 'dark': 112}, 'female': {'grey': 27, 'blond': 79, 'red': 134, 'black': 191}}
CAST = {
    'male_light': dict(kind='player', tone=0, hair=('male', 'red'), prefix='player_male_light'),
    'male_dark': dict(kind='player', tone=2, hair=('male', 'dark'), prefix='player_male_dark'),
    'female_light': dict(kind='player', tone=0, hair=('female', 'blond'), prefix='player_female_light'),
    'female_dark': dict(kind='player', tone=2, hair=('female', 'black'), prefix='player_female_dark'),
    'emma': dict(kind='npc', tone=0, hair=('female', 'red'), prefix='npc_emma', top=(0x80, 0xa6, 0x6a), bottom=(0x68, 0x4a, 0x37)),
    'placeholder': dict(kind='npc', tone=0, hair=('male', 'red'), prefix='npc_PLACEHOLDER_neutral', top=(190, 190, 190),
                        bottom=(130, 130, 130), grey=True),
    'mrs_wilson': dict(kind='npc', tone=0, hair=('female', 'grey'), prefix='npc_mrs_wilson', top=(0xa0, 0x8c, 0xc0), bottom=(0x6b, 0x5a, 0x7a)),
}
# Eye pixels per skin tone (frame, whites, iris), found by looking at the head of each tone block (T8); tone 1 is unused.
EYES_TONE = {0: ({(78, 34, 28), (55, 28, 0), (213, 218, 223), (128, 64, 0)}, EYE_DARK),
             2: ({(0, 0, 0), (216, 217, 218), (124, 187, 89), (97, 144, 72), (99, 160, 65), (78, 34, 28), (213, 218, 223), (128, 64, 0)},
                (20, 0, 0))}
CFG = {}  # the character being built (set by build)

# --- frame table ----------------------------------------------------------------------------------
# Main sheet: 8-frame down and up cycles, 16 px apart, head top row.
MAIN = {'down': {'x0': 19, 'top': 19, 'h': 33, 'neck': 13, 'shin': 28},
        'up': {'x0': 19, 'top': 88, 'h': 33, 'neck': 12, 'shin': 28}}
# Hair rects in human_sprites_hair.png (x, y, w, h) for the male red short cut, and where their first
# content row sits relative to the head's top row (dy) and the frame's left column (dx).
def hair_rects(kind, color):
    """(x, y, w, h, dx, dy) per view in human_sprites_hair.png and the head-relative frame (see HT). The male values are
    the T5 sample's (male red); the other colours sit at another x. Female: the package's cut to the top 15 rows,
    the crown row dropped for the 32 px fit (down), side and up tuned in this generator."""
    x = HAIR_X[kind][color]
    if kind == 'male':
        d = x - 27
        return {'down': (27 + d, 171, 14, 11, 1, -1), 'side': (29 + d, 190, 12, 11, 1, -2), 'up': (28 + d, 207, 13, 13, 1, -1)}
    d = x - 191
    return {'down': (191 + d, 38, 19, 14, -2, -1), 'side': (194 + d, 72, 14, 15, 0, -3), 'up': (193 + d, 106, 15, 15, 0, -1)}
# Smooth side strip (facing right), 20 px frames. Per frame: hand boxes (x0, y0, x1, y1 inclusive, strip
# coordinates) that stay skin inside the hoodie band. Read from the strip by eye (T5 notes in the report).
SIDE_HANDS = {
    0: [(12, 15, 16, 19), (3, 20, 5, 22)],
    1: [(12, 16, 16, 20), (3, 21, 5, 23)],
    2: [(2, 22, 5, 25)],
    3: [(11, 14, 15, 18), (0, 21, 3, 24)],
    4: [(13, 15, 17, 19), (2, 21, 5, 24)],
    5: [(4, 23, 7, 26)],
    6: [(9, 17, 14, 21), (1, 19, 3, 22)],
    7: [(10, 16, 15, 20), (2, 18, 4, 21)],
}
SIDE_BANDS = {'neck': 13, 'hood_from': 13, 'hem': 22, 'shoes_from': 28, 'shin': 25}
IDLE = {'down': ('down', 0), 'up': ('up', 0), 'side': ('side', 2)}  # the stand frame per view
IDLE_HOLDS = [0.8, 0.6, 0.8, 0.12]


def load(name):
    return pngio.read(os.path.join(SRC, name))


def blank(w, h):
    return [[None] * w for _ in range(h)]


# --- building one frame ------------------------------------------------------------------------------
# A frame under construction: {layer: grid of RGBA or None} on a tall canvas (CW x CH), head top at row HT.
CW, CH, HT = 16, 40, 4


def main_frame(src, view, i):
    """Down or up frame i from the main sheet with its overlays. Returns (layers, neck_row, shin_row) in canvas rows."""
    m = MAIN[view]
    x0, top = m['x0'] + 16 * i, m['top']
    out = {k: blank(CW, CH) for k in LAYERS}
    for y in range(m['h']):
        for x in range(16):
            sx, sy = x0 + x, top + y
            cy = HT + y
            b = src['base'][sy + TONE_DY[CFG['tone']]][sx]
            if b[3]:
                out['body'][cy][x] = b[:3] + (255,)
            j = src['jeans'][sy][sx]
            if j[3]:
                out['bottom'][cy][x] = j[:3] + (255,)
            s = src['shoes'][sy][sx]
            if s[3]:
                out['shoes'][cy][x] = SHOE + (255,)
            h = src['hoodie'][sy][sx]
            if h[3]:
                out['top'][cy][x] = h[:3] + (255,)
    _hair(out, src, hair_rects(*CFG['hair'])[view], 0, view)
    return out, HT + m['neck'], HT + m['shin']


def side_frame(src, f):
    """Side frame f (facing right) from the smooth strip, clothing assigned by band. Same return as main_frame."""
    strip = src['strip']
    xs = 20 * f
    op = lambda x, y: strip[y][xs + x][3] > 0  # noqa: E731
    t = min(y for y in range(32) if any(op(x, y) for x in range(20)))
    hl = min(x for x in range(20) if op(x, t + 4))
    hands = SIDE_HANDS[f]
    b = SIDE_BANDS
    out = {k: blank(CW, CH) for k in LAYERS}
    for y in range(t, 32):
        for x in range(20):
            if not op(x, y):
                continue
            cx = x - (hl - 1)  # the 16-column window starts one column behind the head
            if not 0 <= cx < CW:
                continue  # one heel or toe column is clipped (the outline closes the edge)
            cy = HT + (y - t)
            p = strip[y][xs + x][:3]
            key = SKIN_KEY.get(p, '1')
            out['body'][cy][cx] = CFG['skin'].get(p, p) + (255,)
            r = y - t
            in_hand = any(x0 <= x <= x1 and y0 <= y <= y1 for x0, y0, x1, y1 in hands)
            if r >= b['shoes_from']:
                out['shoes'][cy][cx] = SHOE + (255,)
            elif r > b['hem']:
                if not in_hand:
                    out['bottom'][cy][cx] = JEANS_OF[key] + (255,)
            elif r > b['hood_from'] or (r == b['hood_from'] and cx <= 6):
                if not in_hand:
                    out['top'][cy][cx] = HOODIE_OF[key] + (255,)
    _hair(out, src, hair_rects(*CFG['hair'])['side'], 1, 'side')
    return out, HT + b['neck'], HT + b['shin']


def _hair(out, src, rect, dx_canvas, view):
    hx, hy, hw, hh, dx, dy = rect
    drop = set()
    if hw > FW:  # a hair style wider than the frame loses evenly spaced columns (the package's rule)
        n = hw - FW
        drop = {round((k + 0.5) * hw / n) - 1 for k in range(n)}
        dx = 0
    cols = [x for x in range(hw) if x not in drop]
    for y in range(hh):
        for xi, x in enumerate(cols):
            p = src['hair'][hy + y][hx + x]
            if p[3]:
                cx, cy = dx + dx_canvas + xi, HT + dy + y
                if 0 <= cx < CW and 0 <= cy < CH:
                    out['hair'][cy][cx] = p[:3] + (255,)


def fit(layers, drop):
    """Removes canvas rows `drop` from every layer, then crops 16x32 with the lowest opaque row on row 31."""
    out = {}
    keep = [y for y in range(CH) if y not in drop]
    for k, g in layers.items():
        out[k] = [g[y] for y in keep]
    h = len(keep)
    bottom = max(y for y in range(h) if any(out[k][y][x] for k in LAYERS for x in range(CW)))
    top = bottom - (FH - 1)
    for k in LAYERS:
        rows = out[k][top:bottom + 1]
        assert all(out[k][y][x] is None for y in range(0, max(top, 0)) for x in range(CW)), 'figure taller than 32'
        out[k] = [r[:FW] for r in rows]
    return out


def outline(fr):
    """Selective outline: each opaque pixel of the composite with a transparent 4-neighbour (or the frame edge)
    takes the outline colour of the topmost layer there (CFG['outline']). No pixel is added."""
    def top_layer(x, y):
        for k in reversed(LAYERS):
            if fr[k][y][x] is not None:
                return k
        return None
    opaque = [[top_layer(x, y) is not None for x in range(FW)] for y in range(FH)]
    edits = []
    for y in range(FH):
        for x in range(FW):
            if not opaque[y][x]:
                continue
            edge = False
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if not (0 <= nx < FW and 0 <= ny < FH) or not opaque[ny][nx]:
                    edge = True
            if edge:
                edits.append((x, y, top_layer(x, y)))
    for x, y, k in edits:
        fr[k][y][x] = CFG['outline'][k] + (255,)
    return fr


def mirror(fr):
    return {k: [list(reversed(r)) for r in g] for k, g in fr.items()}


def copy(fr):
    return {k: [list(r) for r in g] for k, g in fr.items()}


def breathe(fr, shoulder, hem):
    """Shoulders and chest up 1 px: the top (hoodie) layer's rows shoulder-1 .. hem-1 take the row below and its hem
    row stays, so the hoodie is one row taller at the shoulders and nothing under it shows. Head, legs, feet still."""
    out = copy(fr)
    for y in range(shoulder - 1, hem):
        out['top'][y] = list(fr['top'][y + 1])
    return out


def blink(fr):
    """Eyes closed: the eye pixels become lid skin, and the lowest-but-one eye row a 1 px dark line."""
    out = copy(fr)
    body = out['body']
    eyes = [(x, y) for y in range(FH) for x in range(FW) if body[y][x] and body[y][x][:3] in CFG['eyes']
            and not any(out[k][y][x] for k in LAYERS if k != 'body')]
    if not eyes:
        return out
    ys = sorted({y for _, y in eyes})
    line = ys[-2] if len(ys) >= 2 else ys[-1]
    for x, y in eyes:
        body[y][x] = (CFG['eye_dark'] if y == line else CFG['skin'].get(SKIN['4'], SKIN['4'])) + (255,)
    return out


def sheet(frames_by_row, n):
    """{layer: RGBA rows} sheets of n frames x 4 rows from frames_by_row[row][i]."""
    out = {}
    for k in LAYERS:
        g = [[(0, 0, 0, 0)] * (FW * n) for _ in range(FH * 4)]
        for ri, row in enumerate(ROWS):
            for i in range(n):
                fr = frames_by_row[row][i][k]
                for y in range(FH):
                    for x in range(FW):
                        if fr[y][x] is not None:
                            g[ri * FH + y][i * FW + x] = fr[y][x]
        out[k] = g
    return out


def skin_map(base, tone):
    """tone-0 skin colour -> this tone's colour, from the corresponding pixels of the base sheet's two tone blocks."""
    if tone == 0:
        return {}
    votes = {}
    for y in range(0, TONE_DY[1]):
        for x in range(len(base[0])):
            a, b = base[y][x], base[y + TONE_DY[tone]][x]
            if a[3] and b[3]:
                votes.setdefault(a[:3], {}).setdefault(b[:3], 0)
                votes[a[:3]][b[:3]] += 1
    return {a: max(v, key=v.get) for a, v in votes.items() if a in SKIN_KEY}


def darken(c, f):
    return tuple(max(0, min(255, round(v * f))) for v in c)


def hair_outline(src, kind, color):
    """The material's darkest hair colour, darkened (never lighter than the material)."""
    hx, hy, hw, hh, _, _ = hair_rects(kind, color)['down']
    cols = [src['hair'][hy + y][hx + x][:3] for y in range(hh) for x in range(hw) if src['hair'][hy + y][hx + x][3]]
    dark = min(cols, key=lambda c: sum(c))
    f = {'blond': (0.33, 0.23, 0.14)}.get(color, (0.55, 0.55, 0.55))  # blond turns to warm brown, not olive
    return tuple(round(v * k) for v, k in zip(dark, f))


def build(name='male_light'):
    cast = CAST[name]
    src = {'base': load('human_sprites_ALL_3_frame00.png'), 'hoodie': load('human_sprites_0_HOODIE_frame00.png'),
           'jeans': load('human_sprites_0_JEANS_frame00.png'), 'shoes': load('human_sprites_0_SHOES_frame00.png'),
           'hair': load('human_sprites_hair.png'), 'strip': load('Human_Sprites_Smooth_SideWalking_strip8_0.png')}
    skin = skin_map(src['base'], cast['tone'])
    outline_c = dict(OUTLINE)
    if cast['tone'] != 0:  # the skin outline: this tone's edge colour, darkened the way tone 0's is
        o = skin.get(SKIN['o'], SKIN['o'])
        outline_c['body'] = tuple(round(v * f) for v, f in zip(o, (96 / 200, 56 / 158, 46 / 118)))
    if cast['hair'] != ('male', 'red'):
        outline_c['hair'] = hair_outline(src, *cast['hair'])
    CFG.clear()
    CFG.update(tone=cast['tone'], hair=cast['hair'], skin=skin, outline=outline_c, eyes=EYES_TONE[cast['tone']][0], eye_dark=EYES_TONE[cast['tone']][1])
    report = {'frames': []}
    walk = {r: [] for r in ROWS}
    raw = {}
    for view in ('down', 'up', 'side'):
        for i in range(8):
            layers, neck, shin = main_frame(src, view, i) if view != 'side' else side_frame(src, i)
            fr = fit(layers, {neck, shin})
            raw[(view, i)] = (copy(fr), neck, shin)
            fr = outline(fr)
            if view == 'side':
                walk['right'].append(fr)
                walk['left'].append(mirror(fr))
            else:
                walk[view].append(fr)
            report['frames'].append({'view': view, 'i': i, 'dropped_rows': [neck - HT, shin - HT]})
    idle = {r: [] for r in ROWS}
    for view, (sv, si) in IDLE.items():
        base, neck, shin = raw[(sv, si)]
        shoulder = _shoulder_row(base)
        hem = _hem_row(base)
        stand = outline(copy(base))
        br = outline(breathe(base, shoulder, hem))
        bl = outline(blink(base)) if view != 'up' else outline(copy(base))
        frames = [stand, br, outline(copy(base)), bl]
        if view == 'side':
            idle['right'] = frames
            idle['left'] = [mirror(f) for f in frames]
        else:
            idle[view] = frames
        report.setdefault('idle', {})[view] = {'shoulder_row': shoulder, 'hem_row': hem}
    report['idle_holds'] = IDLE_HOLDS
    return sheet(walk, 8), sheet(idle, 4), report


def _shoulder_row(fr):
    """The first row of the top layer (the hoodie's shoulders)."""
    return min(y for y in range(FH) for x in range(FW) if fr['top'][y][x] is not None)


def _hem_row(fr):
    """The last row of the top layer that is wider than half the frame (the hoodie's hem), so arms are not counted."""
    rows = [y for y in range(FH) if sum(1 for x in range(FW) if fr['top'][y][x] is not None) >= 6]
    return max(rows)


def bake(sheets, top, bottom):
    """One baked RGBA sheet from the five layers: the tinted layers multiplied by the NPC's fixed colours (the game's
    modulate), later layers over earlier ones."""
    k = next(iter(sheets))
    h, w = len(sheets[k]), len(sheets[k][0])
    out = [[(0, 0, 0, 0)] * w for _ in range(h)]
    for layer in LAYERS:
        t = {'top': top, 'bottom': bottom}.get(layer)
        for y in range(h):
            for x in range(w):
                c = sheets[layer][y][x]
                if c[3]:
                    out[y][x] = tuple(round(v * m / 255) for v, m in zip(c[:3], t)) + (255,) if t else c
    return out


def main(argv):
    out = os.path.join(REPO, 'assets', 'characters')
    names = list(CAST)
    if '--out' in argv:
        out = argv[argv.index('--out') + 1]
    if '--preset' in argv:
        names = [argv[argv.index('--preset') + 1]]
    os.makedirs(out, exist_ok=True)
    reports = {}
    for name in names:
        cast = CAST[name]
        walk, idle, report = build(name)
        reports[name] = report
        for pose, sh in (('walk', walk), ('idle', idle)):
            if cast['kind'] == 'player':
                for k in LAYERS:
                    pngio.write(os.path.join(out, '%s_%s_%s.png' % (cast['prefix'], k, pose)), sh[k])
            else:
                baked = bake(sh, cast['top'], cast['bottom'])
                if cast.get('grey'):  # the labelled fallback: the male_light figure in greyscale (alpha kept)
                    baked = [[(g, g, g, c[3]) for c in row for g in [round(0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2])]]
                             for row in baked]
                pngio.write(os.path.join(out, '%s_%s.png' % (cast['prefix'], pose)), baked)
        print('humans.py: wrote %s (%s) walk 128x128 and idle 64x128 to %s' % (name, cast['kind'], out))
    rep_dir = os.path.join(HERE, '..', 'sample')
    os.makedirs(rep_dir, exist_ok=True)
    if 'male_light' in reports:
        with open(os.path.join(rep_dir, 'humans_report.json'), 'w') as fh:
            json.dump(reports['male_light'], fh, indent=1)
    if len(names) > 1:
        with open(os.path.join(rep_dir, 'humans_report_cast.json'), 'w') as fh:
            json.dump({n: r for n, r in reports.items() if n != 'male_light'}, fh, indent=1)


if __name__ == '__main__':
    main(sys.argv[1:])
