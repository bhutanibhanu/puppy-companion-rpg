"""compose_player.py <assets_dir> <preset> <pose> <top_hex> <bottom_hex> <out.png>: composite the five layers (tint = multiply)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio
A, preset, pose, top, bot, out = sys.argv[1:7]


def hx(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


tints = {'top': hx(top), 'bottom': hx(bot)}
base = None
for layer in ['body', 'bottom', 'shoes', 'top', 'hair']:
    px = pngio.read(f"{A}/player_{preset}_{layer}_{pose}.png")
    if base is None:
        base = pngio.blank(len(px[0]), len(px))
    t = tints.get(layer)
    for y, row in enumerate(px):
        for x, p in enumerate(row):
            if p[3] == 0:
                continue
            c = p[:3]
            if t:
                c = tuple(c[i] * t[i] // 255 for i in range(3))
            a = p[3] / 255
            b = base[y][x]
            base[y][x] = tuple(int(c[i] * a + b[i] * (1 - a)) for i in range(3)) + (max(b[3], p[3]),)
pngio.write(out, base)
