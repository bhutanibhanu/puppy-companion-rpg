#!/usr/bin/env python3
"""dogs.py [--out <dir>] [--view <dir>]: the art-quality Beagle sample (T6, D-203): walk (6) and idle (8) for beagle_tricolor
and beagle_lemon, rows down, left, right (the exact mirror of left), up; 16x16 frames; feet on row 13 (the outline row).

Pure Python (pngio). Run from anywhere: `python3 -I docs/features/art-quality/tools/dogs.py` writes
assets/dogs/beagle_{tricolor,lemon}_{walk,idle}.png in this checkout (then run the Godot import step). --view also writes 8x
views on honey wood. The other four Beagle poses (happy, sit, sleep, uneasy) are not touched (Phase B).

Base: the Beagle body plan of art-completion T4 (original project art, drawn by script: long hanging ears, a small square muzzle,
a compact body on medium legs, an upright white-tipped tail; same palette and region letters), redrawn to the art-quality
standard:
  walk  three frames per step, one cycle = two steps (D-201): contact (legs spread), pass (the swinging diagonal pair lifted,
        body and head up 1 px, the ear lags 1 px), reach (the swinging pair forward, still off the ground). Four legs in the
        side view (far legs one shade darker), alternating paws and a lifted hind foot in the front and back views, the tail
        swings with the stride.
  idle  breath (back and chest up 1 px on two frames, feet still), a tail beat, one blink (eyes closed for one frame).
Letters: K saddle, k saddle shade, T tan, t tan shade (ears), W white, X white shade, O outline, E eye, N nose, B brow/catch-light.
Both furs use one letter map, so they share one mask and differ only in colour (tests/art/test_breed_sheets.gd)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pngio  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..', '..'))

INK = {'O': '#3a1c22', 'E': '#1e1218', 'N': '#0e080c', 'P': '#d8796a'}
PALETTES = {
    'tricolor': {'K': '#4f3f45', 'k': '#3d3036', 'T': '#c98a48', 't': '#9c6232', 'W': '#fff4e4', 'X': '#e3cfb8', 'B': '#e3a865'},
    'lemon': {'K': '#efd79b', 'k': '#dcbf7a', 'T': '#e6c27a', 't': '#c9a058', 'W': '#fff8ec', 'X': '#e6d6c0', 'B': '#f3d9a0'},
}
FEET = 13  # the outline row under the paws

# ---------------------------------------------------------------- side view (facing left; the right row mirrors it)
# Head, ear and body of the art-completion template (rows 0..9); the belly keeps its white band. The tail is drawn separately.
SIDE_BODY = [
    "................",
    "..OOOO..........",
    ".OTTTTO.........",
    "OTTEBTTO........",
    "OWTTtttO........",
    "NWWOtttTOOOOOO..",
    "OWWOtttTKKKKKKO.",
    ".OOOtttTKKKKKKKO",
    "...OtttWKKKKkkTO",
    "....OOWWWWWWWTTO",
]
# The ear's lowest pixels (the lag on a bob frame repeats the last ear row one row lower).
SIDE_EAR_COLS = (4, 5, 6)
SIDE_EAR_LAST = 8
# Tail: an upright tail with a white tip rising from the rump (x 13..15); three angles for the swing.
SIDE_TAILS = {  # fill pixels; outlined when drawn
    'up': [(13, 4, 'K'), (13, 3, 'T'), (14, 2, 'W'), (14, 1, 'W')],
    'back': [(14, 5, 'K'), (14, 4, 'T'), (15, 3, 'W'), (15, 2, 'W')],
    'fwd': [(13, 4, 'K'), (12, 3, 'T'), (12, 2, 'W'), (12, 1, 'W')],
}
# Legs: hip column, thigh letter, shin letter. Near legs W (front) and T thigh / W shin (rear); far legs one shade darker.
SIDE_LEGS = {
    'nf': (5, 'W', 'W'), 'ff': (6, 'X', 'X'),
    'nr': (14, 'T', 'W'), 'fr': (13, 't', 'X'),
}
# A side leg's (dx, lift) -> the shin's column offset on row 11 and the paw's on row 12 (None: the paw is off row 12).
LEG_STATES = {(0, 0): (0, 0), (-1, 0): (0, -1), (1, 0): (1, 1), (0, 1): (0, None), (-1, 1): (-1, None), (1, 1): (1, None)}

# ---------------------------------------------------------------- front view (down)
FRONT_BODY = [
    "................",
    "....OOOOOOOO....",
    "...OTTTTTTTTO...",
    "..OtTEBTTEBTtO..",
    ".OttTTTWWTTTttO.",
    ".OttOTWWWWTOttO.",
    ".OttOWWNNWWOttO.",
    ".OttOOWWWWOOttO.",
    "..OOOKWWWWKOOO..",
    "...OKKWWWWKKO...",
]
FRONT_EAR_ROWS = range(3, 8)
FRONT_EAR_COLS = ((1, 2, 3), (12, 13, 14))
# Front legs (near the viewer) and the hind feet seen between and beside them.
FRONT_LEGS = {'l': (5, 6, 'W'), 'r': (9, 10, 'W')}

# ---------------------------------------------------------------- back view (up)
# Seen from behind: the back of the head with both ears hanging, the black saddle, the white-tipped tail held up over the
# back, the tan rump and two hind legs (white socks) that alternate.
BACK_BODY = [
    "................",
    ".....OOOOOO.....",
    "....OTTTTTTO....",
    "..OOTTTTTTTTOO..",
    ".OttOTTTTTTOttO.",
    ".OttOTTTTTTOttO.",
    ".OttOOKKKKOOttO.",
    ".OttOKKKKKKOttO.",
    ".OtOKKKKKKKKOtO.",
    "..OOKkKKKKkKOO..",
    "...OTTkkkkTTO...",
]
BACK_TAILS = {  # a 1 px stalk from the rump with a white tip, fill pixels, ringed with outline when drawn
    'up': [(7, 9, 'K'), (7, 8, 'K'), (7, 7, 'T'), (7, 6, 'W'), (7, 5, 'W')],
    'left': [(7, 9, 'K'), (7, 8, 'K'), (6, 7, 'T'), (6, 6, 'W'), (6, 5, 'W')],
    'right': [(7, 9, 'K'), (7, 8, 'K'), (8, 7, 'T'), (8, 6, 'W'), (8, 5, 'W')],
}
BACK_EAR_ROWS = range(4, 8)
BACK_EAR_COLS = ((2, 3), (12, 13))
BACK_LEGS = {'l': (4, 5, 'W'), 'r': (10, 11, 'W')}


def hexc(h):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def blank():
    return [['.'] * 16 for _ in range(16)]


def grid(rows, dy=0):
    g = blank()
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c != '.' and 0 <= y + dy < 16:
                g[y + dy][x] = c
    return g


def dots(g, pts, dy=0):
    for x, y, c in pts:
        if 0 <= y + dy < 16 and 0 <= x < 16:
            g[y + dy][x] = c
    return g


def pair_leg(g, x0, top, lift, thigh, fill, pad=None):
    """A 2-wide leg seen from the front or back: the thigh row `top` in `thigh`, the shin and paw down to row FEET - 1 - lift
    in `fill`, outlined where it meets transparency. A lifted paw (lift 1) shows `pad` on its sole when given."""
    layer = {(x0, top): thigh, (x0 + 1, top): thigh}
    for y in range(top + 1, FEET - lift):
        layer[(x0, y)] = fill
        layer[(x0 + 1, y)] = fill
    if lift and pad:
        layer[(x0, FEET - 1 - lift)] = pad
    _stamp(g, layer)


def _stamp(g, layer, ring=False):
    """Writes `layer` ({(x, y): letter}) into g and outlines it: an O on each 4-neighbour that is transparent (with `ring`,
    on every neighbour outside the layer, so a tail held over the back stays readable)."""
    layer = {k: v for k, v in layer.items() if 0 <= k[0] < 16 and 0 <= k[1] < 16}
    for (x, y), c in layer.items():
        g[y][x] = c
    for (x, y) in layer:
        for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            xx, yy = x + ddx, y + ddy
            if 0 <= xx < 16 and 0 <= yy < 16 and (xx, yy) not in layer and (ring or g[yy][xx] == '.'):
                g[yy][xx] = 'O'


def ear_lag(g, cols, last_row, dy):
    """The ear lags behind a bob: when the head rose (dy = -1), the ear's last row is repeated one row lower."""
    if dy >= 0:
        return g
    row = last_row + dy
    for x in cols:
        if g[row][x] in 'tT' and g[row + 1][x] in '.O':
            g[row + 1][x] = g[row][x]
            if row + 2 < 16 and g[row + 2][x] == '.':
                g[row + 2][x] = 'O'
    return g


def blink(g):
    # the eye closes to a lid line in the darker tan, the catch-light goes
    return [['t' if c == 'E' else ('T' if c == 'B' else c) for c in row] for row in g]


def breathe(g, rows):
    """The back line and chest rise 1 px: every column's top pixel in `rows` moves up one row (feet and head stay)."""
    out = [r[:] for r in g]
    for x in range(16):
        for y in rows:
            if g[y][x] != '.' and (y == 0 or g[y - 1][x] == '.'):
                out[y - 1][x] = 'O'
                out[y][x] = g[y + 1][x] if g[y][x] == 'O' and g[y + 1][x] not in '.O' else g[y][x]
                if g[y][x] == 'O':
                    out[y][x] = g[y + 1][x] if g[y + 1][x] != '.' else 'O'
                break
    return out


def close_outline(g, rows):
    """Ink under the body between the legs (front and back views): an O on each transparent pixel of `rows` that touches
    a fill pixel above it, so the chest and the underbelly end in the outline like the rest of the dog."""
    for y in rows:
        for x in range(16):
            if g[y][x] == '.' and y > 0 and g[y - 1][x] not in '.O':
                g[y][x] = 'O'
    return g


def widen(g, rows):
    """A breath seen from the front or back: on each of `rows` the body's fill pushes its side outline out by 1 px."""
    out = [r[:] for r in g]
    for y in rows:
        xs = [x for x in range(16) if g[y][x] not in '.O']
        if not xs:
            continue
        for edge, step in ((min(xs), -1), (max(xs), 1)):
            o, beyond = edge + step, edge + 2 * step
            if 0 <= beyond < 16 and g[y][o] == 'O':
                out[y][o] = g[y][edge]
                if g[y][beyond] == '.':
                    out[y][beyond] = 'O'
    return out


# ---------------------------------------------------------------- frames
# Walk: the diagonal pair A (near front, far rear) and B (far front, near rear). Per frame: (A dx, A lift, B dx, B lift, bob).
# dx < 0 is forward (toward the head) in the side view.
GAIT = [(-1, 0, 1, 0, 0),   # contact A: spread
        (0, 0, 0, 1, -1),   # pass: B swings under the body, body up 1
        (1, 0, -1, 1, 0),   # reach: B forward, still off the ground
        (1, 0, -1, 0, 0),   # contact B: spread
        (0, 1, 0, 0, -1),   # pass: A swings
        (-1, 1, 1, 0, 0)]   # reach: A forward
SIDE_TAIL_WALK = ['up', 'back', 'up', 'up', 'back', 'up']


def side(dy=0, gait=None, tail='up', blink_=False, breath=False):
    g = grid(SIDE_BODY, dy)
    _stamp(g, {(x, y + dy): c for x, y, c in SIDE_TAILS[tail]})
    top = len(SIDE_BODY) + dy
    a_dx, a_lift, b_dx, b_lift = gait if gait else (0, 0, 0, 0)
    order = [('fr', a_dx, a_lift), ('ff', b_dx, b_lift), ('nr', b_dx, b_lift), ('nf', a_dx, a_lift)]
    for name, ddx, lift in order:
        hip, ft, fl = SIDE_LEGS[name]
        off_shin, off_paw = LEG_STATES[(ddx, lift)]
        layer = {(hip - 1, top): ft, (hip, top): ft}
        for y in range(top + 1, FEET - 1):  # the shin (two rows on a bob frame)
            layer[(hip + off_shin, y)] = fl
        if off_paw is not None:
            layer[(hip + off_paw, FEET - 1)] = fl
        _stamp(g, layer)
    g = ear_lag(g, SIDE_EAR_COLS, SIDE_EAR_LAST + 1, dy) if dy < 0 else g
    if breath:
        g = breathe(g, range(5, 9))
    return blink(g) if blink_ else g


def front(dy=0, lift=None, ears=0, blink_=False, breath=False):
    g = grid(FRONT_BODY, dy)
    top = len(FRONT_BODY) + dy
    # hind feet between the front legs, one shade darker, alternating with the front pair
    for name, (x0, x1, c) in FRONT_LEGS.items():
        pair_leg(g, x0, top, 1 if lift == name else 0, 'T', c)
    close_outline(g, range(top, FEET))
    if ears:
        for cols in FRONT_EAR_COLS:
            for x in cols:
                last = max((y for y in range(16) if g[y][x] in 't'), default=None)
                if last is not None and last + 1 < 16 and g[last + 1][x] in '.O':
                    g[last + 1][x] = 't'
                    if last + 2 < 16 and g[last + 2][x] == '.':
                        g[last + 2][x] = 'O'
    if breath:
        g = widen(g, (8, 9))
    return blink(g) if blink_ else g


def back(dy=0, lift=None, tail='up', ears=0, breath=False):
    g = grid(BACK_BODY, dy)
    top = len(BACK_BODY) + dy
    for name, (x0, x1, c) in BACK_LEGS.items():
        pair_leg(g, x0, top, 1 if lift == name else 0, 'T', c, pad='X')
    _stamp(g, {(x, y + dy): c for x, y, c in BACK_TAILS[tail]}, ring=True)
    close_outline(g, range(top, FEET))
    if ears:
        for cols in BACK_EAR_COLS:
            for x in cols:
                last = max((y for y in range(16) if g[y][x] == 't'), default=None)
                if last is not None and g[last + 1][x] in '.O':
                    g[last + 1][x] = 't'
                    if g[last + 2][x] == '.':
                        g[last + 2][x] = 'O'
    if breath:
        g = widen(g, (9, 10))
    return g


def walk_frames():
    rows = {'down': [], 'left': [], 'up': []}
    for i, (a_dx, a_l, b_dx, b_l, bob) in enumerate(GAIT):
        rows['left'].append(side(bob, (a_dx, a_l, b_dx, b_l), SIDE_TAIL_WALK[i]))
        # front and back: one front (or hind) paw lifted on each pass and reach frame, the head bobs with the pass
        lift = None if i in (0, 3) else ('l' if i in (1, 2) else 'r')
        rows['down'].append(front(bob, lift, ears=1 if bob < 0 else 0))
        tail = ('left', 'up', 'right', 'right', 'up', 'left')[i]
        rows['up'].append(back(bob, 'r' if lift == 'l' else ('l' if lift == 'r' else None), tail, ears=1 if bob < 0 else 0))
    return rows


IDLE_BREATH = (0, 0, 1, 1, 0, 0, 1, 0)
IDLE_TAIL_SIDE = ('up', 'up', 'fwd', 'up', 'back', 'up', 'up', 'up')
IDLE_TAIL_BACK = ('up', 'up', 'left', 'up', 'right', 'up', 'up', 'up')
IDLE_BLINK = 5


def idle_frames():
    rows = {'down': [], 'left': [], 'up': []}
    for i in range(8):
        br = IDLE_BREATH[i] == 1
        bl = i == IDLE_BLINK
        rows['left'].append(side(0, None, IDLE_TAIL_SIDE[i], bl, br))
        rows['down'].append(front(0, None, 0, bl, br))
        rows['up'].append(back(0, None, IDLE_TAIL_BACK[i], 0, br))
    return rows


def render(g, pal):
    full = dict(INK)
    full.update(pal)
    return [[(0, 0, 0, 0) if c == '.' else hexc(full[c]) for c in row] for row in g]


def sheet(rows, pal):
    n = len(rows['down'])
    out = pngio.blank(16 * n, 64)
    for r, (facing, mir) in enumerate((('down', False), ('left', False), ('left', True), ('up', False))):
        for i, g in enumerate(rows[facing]):
            px = render(g, pal)
            if mir:
                px = [list(reversed(row)) for row in px]
            pngio.paste(out, px, i * 16, r * 16)
    return out


def main(argv):
    out = os.path.join(REPO, 'assets', 'dogs')
    view = None
    if '--out' in argv:
        out = argv[argv.index('--out') + 1]
    if '--view' in argv:
        view = argv[argv.index('--view') + 1]
    poses = {'walk': walk_frames(), 'idle': idle_frames()}
    for fur, pal in PALETTES.items():
        for pose, rows in poses.items():
            px = sheet(rows, pal)
            path = os.path.join(out, 'beagle_%s_%s.png' % (fur, pose))
            pngio.write(path, px)
            print('wrote', os.path.relpath(path, REPO) if path.startswith(REPO) else path)
            if view:
                os.makedirs(view, exist_ok=True)
                pngio.write(os.path.join(view, 'beagle_%s_%s_8x.png' % (fur, pose)),
                            pngio.scale(pngio.flatten(px, (185, 137, 91)), 8, grid=16))


if __name__ == '__main__':
    main(sys.argv[1:])
