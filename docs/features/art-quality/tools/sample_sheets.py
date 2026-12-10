#!/usr/bin/env python3
"""sample_sheets.py <before_characters_dir> <after_characters_dir> <out_dir>: the sample's sheet views (T7 / R9c 3).

For the human preset male_light (default colours #3b6ea5 / #3a3a48), composites each pose's five layers and writes:
  human_<pose>_<before|after>_1x.png   native size, transparent
  human_<pose>_<before|after>_8x.png   8x nearest enlargement on honey wood (185,137,91), the house floor
Dogs: pass --dog <fur> <before_sheets_dir> <after_sheets_dir> to also write dog_<fur>_<pose>_<before|after>_{1x,8x}.png
for the walk and idle sheets (files <dir>/<fur>_<pose>.png).
Pure Python (pngio, compose_player's multiply)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pngio  # noqa: E402

WOOD = (185, 137, 91)
LAYERS = ['body', 'bottom', 'shoes', 'top', 'hair']
TINT = {'top': (0x3b, 0x6e, 0xa5), 'bottom': (0x3a, 0x3a, 0x48)}


def compose(d, pose):
    base = None
    for layer in LAYERS:
        px = pngio.read(os.path.join(d, 'player_male_light_%s_%s.png' % (layer, pose)))
        if base is None:
            base = pngio.blank(len(px[0]), len(px))
        t = TINT.get(layer)
        for y, row in enumerate(px):
            for x, p in enumerate(row):
                if p[3] == 0:
                    continue
                c = p[:3]
                if t:
                    c = tuple(c[i] * t[i] // 255 for i in range(3))
                base[y][x] = c + (255,)
    return base


def write_pair(out, stem, px):
    pngio.write(os.path.join(out, stem + '_1x.png'), px)
    pngio.write(os.path.join(out, stem + '_8x.png'), pngio.scale(pngio.flatten(px, WOOD), 8))


def main(argv):
    before, after, out = argv[0], argv[1], argv[2]
    os.makedirs(out, exist_ok=True)
    for pose in ('walk', 'idle'):
        for tag, d in (('before', before), ('after', after)):
            write_pair(out, 'human_%s_%s' % (pose, tag), compose(d, pose))
    if '--dog' in argv:
        i = argv.index('--dog')
        fur, db, da = argv[i + 1], argv[i + 2], argv[i + 3]
        for pose in ('walk', 'idle'):
            for tag, d in (('before', db), ('after', da)):
                write_pair(out, 'dog_%s_%s_%s' % (fur, pose, tag), pngio.read(os.path.join(d, '%s_%s.png' % (fur, pose))))
    print('sample_sheets.py: wrote', out)


if __name__ == '__main__':
    main(sys.argv[1:])
