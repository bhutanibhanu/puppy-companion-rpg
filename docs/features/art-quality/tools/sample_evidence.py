#!/usr/bin/env python3
"""sample_evidence.py <before_cap> <after_cap> <corgi_cap> [--out <dir>]: the T7 sample evidence from three movie-mode
capture folders of aq_capture_probe.gd (60 fps): the T1 "before" run (base art, base main 9ffe1c5), the T7 "after" run
(the sample, same timeline: frame N is the same moment) and the T7 untouched-breed run (Corgi, --aq-rights=1).

Writes under <out> (default docs/features/art-quality/captures/):
  after/, after-corgi/   selected raw logical frames (480x270), the gzipped per-frame log, events, preview log, frame check
  ba/                    before | after side by side (a 2 px ink gap): ba_full_<f>_1x.png (native logical frames),
                         ba_full_<f>_3x.png ("1440x810 pixel-scale illustration" per side), ba_<segment>_<f>_6x.png
                         (actor detail, "6x pixel-scale illustration"); none of them is a window or fullscreen capture
  motion/                one strip per sequence and run: every captured frame (60 fps) of a crop around the player and the
                         puppy, side by side in time order (<seq>_<run>.png), and motion/index.json (crop, frames, times)
                         for the preview page's player; Cooper and the Corgi from the T7 runs
Pure Python (pngio) plus gzip/json from the standard library. Path-independent."""
import gzip
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pngio  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..', '..'))
W, H = 480, 270
GAP = (43, 48, 56, 255)
SELECTED = [150, 480, 1240, 1360, 1500, 1640, 1760, 2200, 2300, 2480, 2600]
FULL_3X = [150, 480, 1240, 2300]
STOP_FRAMES = 45  # frames of the following stand shown after a walk (0.75 s: the stop)


def log(cap):
    return {r['f']: r for r in map(json.loads, open(os.path.join(cap, 'log.jsonl')))}


def segments(L):
    out = []
    for f in sorted(L):
        s = L[f].get('seg', '')
        if not s.startswith(('walk:', 'stand:')):
            continue
        if out and out[-1][0] == s:
            out[-1][2] = f
        else:
            out.append([s, f, f])
    return out


def frame(cap, f):
    return pngio.read(os.path.join(cap, 'f%08d.png' % f))


def clamp_rect(x0, y0, x1, y1):
    x0, y0 = max(0, int(x0)), max(0, int(y0))
    x1, y1 = min(W, int(x1)), min(H, int(y1))
    return x0, y0, x1 - x0, y1 - y0


def actor_rect(L, f0, f1, actors=('player', 'puppy')):
    """A crop around the actors over frames f0..f1: their sprite origins (the logged origin is the frame's top-left
    corner on screen) plus one 16x32 frame at the zoom, with a margin."""
    xs, ys, z = [], [], 1.0
    for f in range(f0, f1 + 1):
        r = L.get(f, {})
        z = r.get('zoom', [1.0])[0]
        for a in actors:
            o = r.get(a, {}).get('screen_origin')
            if o:
                xs.append(o[0]); ys.append(o[1])
    if not xs:
        return None
    fw, fh = 16 * z, 32 * z  # one 16x32 frame at this zoom
    m = 6 * z
    return clamp_rect(min(xs) - m, min(ys) - m, max(xs) + fw + m, max(ys) + fh + m)


def pair(a, b):
    w, h = len(a[0]), len(a)
    canvas = pngio.blank(2 * w + 2, h, GAP)
    pngio.paste(canvas, a, 0, 0)
    pngio.paste(canvas, b, w + 2, 0)
    return canvas


def crop(px, r):
    return pngio.crop(px, r[0], r[1], r[2], r[3])


def copy_run(cap, dst, frames, label):
    os.makedirs(dst, exist_ok=True)
    for f in frames:
        shutil.copyfile(os.path.join(cap, 'f%08d.png' % f), os.path.join(dst, 'f%08d.png' % f))
    with open(os.path.join(cap, 'log.jsonl'), 'rb') as src, gzip.GzipFile(os.path.join(dst, 'log.jsonl.gz'), 'wb', mtime=0) as out:
        shutil.copyfileobj(src, out)
    for name in ('events.txt', 'preview.jsonl', 'frame_check.txt', 'cadence.txt'):
        p = os.path.join(cap, name)
        if os.path.exists(p):
            shutil.copyfile(p, os.path.join(dst, name))
    print(label, '->', dst)


def strip(cap, L, f0, f1, r):
    frames = list(range(f0, f1 + 1))
    out = pngio.blank(r[2] * len(frames), r[3])
    for i, f in enumerate(frames):
        pngio.paste(out, crop(frame(cap, f), r), i * r[2], 0)
    return out, [L.get(f, {}).get('t') for f in frames]


def main(argv):
    before, after, corgi = argv[0], argv[1], argv[2]
    out = argv[argv.index('--out') + 1] if '--out' in argv else os.path.join(REPO, 'docs', 'features', 'art-quality', 'captures')
    LB, LA, LC = log(before), log(after), log(corgi)
    copy_run(after, os.path.join(out, 'after'), SELECTED, 'after')
    copy_run(corgi, os.path.join(out, 'after-corgi'), [480, 1240, 1500, 2200, 2300], 'after-corgi')
    if os.path.exists(os.path.join(before, 'cadence.txt')):
        os.makedirs(os.path.join(out, 'before'), exist_ok=True)
        shutil.copyfile(os.path.join(before, 'cadence.txt'), os.path.join(out, 'before', 'cadence.txt'))

    ba = os.path.join(out, 'ba')
    os.makedirs(ba, exist_ok=True)
    for f in SELECTED:
        p = pair(frame(before, f), frame(after, f))
        pngio.write(os.path.join(ba, 'ba_full_%d_1x.png' % f), p)
        if f in FULL_3X:
            pngio.write(os.path.join(ba, 'ba_full_%d_3x.png' % f), pngio.scale(p, 3))
    segs = segments(LA)
    details = []
    for s, f0, f1 in segs:
        mid = (f0 + f1) // 2
        r = actor_rect(LA, f0, f1)
        if r is None:
            continue
        name = s.replace(':', '_')
        pngio.write(os.path.join(ba, 'ba_%s_%d_6x.png' % (name, mid)), pngio.scale(pair(crop(frame(before, mid), r), crop(frame(after, mid), r)), 6))
        details.append({'seg': s, 'frame': mid, 'file': 'ba_%s_%d_6x.png' % (name, mid), 'crop': r})

    mo = os.path.join(out, 'motion')
    os.makedirs(mo, exist_ok=True)
    index = {'fps': 60, 'note': 'every captured frame (60 fps movie mode) of a logical crop; scale with nearest neighbour', 'sequences': []}
    stands = {s: (f0, f1) for s, f0, f1 in segs if s.startswith('stand:')}
    for s, f0, f1 in segs:
        if s.startswith('walk:'):
            stop = stands.get('stand:' + s[5:])
            g1 = min(stop[1], stop[0] + STOP_FRAMES - 1) if stop else f1
            kind = 'walk + stop'
        else:
            g1 = f1
            kind = 'stand (idle)'
        r = actor_rect(LA, f0, g1)
        if r is None:
            continue
        seq = {'id': s.replace(':', '_'), 'seg': s, 'kind': kind, 'scene': LA[f0].get('scene'), 'zoom': LA[f0].get('zoom'),
               'first': f0, 'last': g1, 'crop': r, 'runs': {}}
        for run, cap, L in (('before', before, LB), ('after', after, LA)):
            px, times = strip(cap, L, f0, g1, r)
            fn = '%s_%s.png' % (seq['id'], run)
            pngio.write(os.path.join(mo, fn), px)
            seq['runs'][run] = {'file': fn, 't0': times[0], 't1': times[-1]}
        index['sequences'].append(seq)
    # Cooper (after only: main's npc routes changed Emma's path between the runs, so no same-moment "before" exists)
    cooper_frames = [f for f in sorted(LA) if 'cooper' in LA[f] and LA[f]['cooper'].get('pose') == 'walk']
    if cooper_frames:
        f0 = cooper_frames[0]
        f1 = min(f0 + 179, max(LA))
        r = actor_rect(LA, f0, f1, ('cooper',))
        px, times = strip(after, LA, f0, f1, r)
        pngio.write(os.path.join(mo, 'cooper_after.png'), px)
        index['sequences'].append({'id': 'cooper', 'seg': 'Cooper trailing Emma (outdoors)', 'kind': 'NPC dog walk', 'scene': LA[f0].get('scene'),
                                   'zoom': LA[f0].get('zoom'), 'first': f0, 'last': f1, 'crop': r,
                                   'runs': {'after': {'file': 'cooper_after.png', 't0': times[0], 't1': times[-1]}}})
    # The untouched breed (Corgi) under the new dog cadence, house and street
    for s in ('walk:house_down', 'walk:out_right'):
        f0, f1 = next((a, b) for x, a, b in segments(LC) if x == s)
        stop = next((a, b) for x, a, b in segments(LC) if x == 'stand:' + s[5:])
        g1 = min(stop[1], stop[0] + STOP_FRAMES - 1)
        r = actor_rect(LC, f0, g1)
        px, times = strip(corgi, LC, f0, g1, r)
        fn = 'corgi_%s_after.png' % s.replace(':', '_')
        pngio.write(os.path.join(mo, fn), px)
        index['sequences'].append({'id': 'corgi_' + s.replace(':', '_'), 'seg': 'Corgi (untouched art) ' + s, 'kind': 'walk + stop',
                                   'scene': LC[f0].get('scene'), 'zoom': LC[f0].get('zoom'), 'first': f0, 'last': g1, 'crop': r,
                                   'runs': {'after': {'file': fn, 't0': times[0], 't1': times[-1]}}})
    index['details'] = details
    with open(os.path.join(mo, 'index.json'), 'w') as fh:
        json.dump(index, fh, indent=1)
    print('motion sequences:', len(index['sequences']), 'details:', len(details))


if __name__ == '__main__':
    main(sys.argv[1:])
