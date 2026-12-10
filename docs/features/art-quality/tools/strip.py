"""strip.py: crops of movie frames around an actor, laid out as a strip, enlarged by nearest neighbour (art-quality).

  python3 strip.py <capture_dir> <out.png> <scale> <first> <last> <every> [w h] [actor] [dx dy]
      For frames first..last (every Nth) crops a w x h box (default 48x48 logical px) centred on <actor>'s screen
      position from log.jsonl (default "player"; the box follows it), offset by dx, dy, and writes one strip enlarged
      <scale> times. Above each crop a 1 px bar: green while the actor's mover is moving, grey when standing; a white tick
      where its Visual shows the walk pose. Pure Python, path-independent.

  python3 strip.py --side-by-side <out.png> <a.png> <b.png> [gap]
      Stacks two images vertically (before above after) with a gap.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio

BG = (24, 20, 30, 255)


def load_log(cap):
    out = {}
    for line in open(os.path.join(cap, 'log.jsonl')):
        d = json.loads(line)
        out[d['f']] = d
    return out


def strip(cap, out, scale, first, last, every, w=48, h=48, actor='player', dx=0, dy=0):
    log = load_log(cap)
    frames = list(range(first, last + 1, every))
    canvas = pngio.blank(len(frames) * (w + 2), h + 3, BG)
    for i, f in enumerate(frames):
        d = log.get(f, {})
        a = d.get(actor, {})
        org = a.get('screen_origin') or [0, 0]
        zoom = int((d.get("zoom") or [1, 1])[0])
        fw = 16 * zoom
        cx = int(round(org[0])) + fw // 2 + dx
        cy = int(round(org[1])) + (32 if actor == 'player' else 16) * zoom // 2 + dy
        img = pngio.read(os.path.join(cap, 'f%08d.png' % f))
        x0, y0 = cx - w // 2, cy - h // 2
        ox = i * (w + 2)
        bar = (90, 200, 90, 255) if a.get('moving') else (110, 110, 110, 255)
        for x in range(w):
            canvas[0][ox + x] = bar
            if a.get('pose') == 'walk' and x < 4:
                canvas[1][ox + x] = (255, 255, 255, 255)
        for y in range(h):
            for x in range(w):
                sx, sy = x0 + x, y0 + y
                if 0 <= sx < len(img[0]) and 0 <= sy < len(img):
                    canvas[3 + y][ox + x] = img[sy][sx]
    pngio.write(out, pngio.scale(canvas, scale))


def side_by_side(out, a, b, gap=8):
    pa, pb = pngio.read(a), pngio.read(b)
    w = max(len(pa[0]), len(pb[0]))
    c = pngio.blank(w, len(pa) + gap + len(pb), BG)
    pngio.paste(c, pa, 0, 0)
    pngio.paste(c, pb, 0, len(pa) + gap)
    pngio.write(out, c)


if __name__ == '__main__':
    if sys.argv[1] == '--side-by-side':
        side_by_side(sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5]) if len(sys.argv) > 5 else 8)
    else:
        a = sys.argv[1:]
        cap, out, scale, first, last, every = a[0], a[1], int(a[2]), int(a[3]), int(a[4]), int(a[5])
        w = int(a[6]) if len(a) > 6 else 48
        h = int(a[7]) if len(a) > 7 else 48
        actor = a[8] if len(a) > 8 else 'player'
        dx = int(a[9]) if len(a) > 9 else 0
        dy = int(a[10]) if len(a) > 10 else 0
        strip(cap, out, scale, first, last, every, w, h, actor, dx, dy)
