"""camera-fix evidence helper: links a camera_probe.gd log to its movie frames and to a shake_measure.py report.

  python3 -I docs/features/camera-fix/evidence_align.py subset <log.csv> <movie dir> <out dir> [phase]
      symlinks the movie frames of every row in `phase` (default "measure") into <out dir>, named by movie index
      (f<process_frame>.png), and prints the first movie index (the report's frame 0).
  python3 -I docs/features/camera-fix/evidence_align.py match <log.csv> <shake report> <first movie index>
      for every pop and event in the report, the log row with the same movie index (process_frame); prints how the pops
      split by the logged snapped origin and raw origin, and the rows whose snapped origin differs from the phase's mode.
"""
import os
import sys
from collections import Counter


def read_log(path):
    rows, hdr = [], None
    for line in open(path):
        if line.startswith('#'):
            continue
        f = line.rstrip('\n').split(',')
        if hdr is None:
            hdr = f
            continue
        rows.append(dict(zip(hdr, f)))
    return rows


def subset(log, movie, out, phase):
    rows = [r for r in read_log(log) if r['phase'] == phase]
    os.makedirs(out, exist_ok=True)
    idx = sorted({int(r['process_frame']) for r in rows})
    for k in idx:
        src = os.path.join(movie, 'f%08d.png' % k)
        dst = os.path.join(out, 'f%08d.png' % k)
        if not os.path.exists(dst):
            os.symlink(src, dst)
    print('first', idx[0], 'last', idx[-1], 'count', len(idx), 'contiguous', idx[-1] - idx[0] + 1 == len(idx))


def match(log, rep, first):
    by_pf = {}
    for r in read_log(log):
        by_pf[int(r['process_frame'])] = r  # the drawn row of that iteration
    pops = [l.split() for l in open(rep) if l.startswith('pop ')]
    print('pops', len(pops))
    snap = Counter()
    raw = Counter()
    for p in pops:
        r = by_pf.get(int(p[1]) + first)
        snap[(r['snap_oy'] if r else '?', p[10] if len(p) > 10 else p[-1])] += 1
        raw[r['canvas_oy'] if r else '?'] += 1
    print('pops by (logged snapped origin y, measured peak dy):', snap.most_common(6))
    print('pops by logged raw origin y:', raw.most_common(6))
    meas = [r for r in read_log(log) if r['phase'] == 'measure']
    if not meas:
        print('no measure-phase rows in this log (a timeline with other phase marks): origin summary skipped')
        return
    mode = Counter(r['snap_oy'] for r in meas).most_common(1)[0][0]
    odd = [r for r in meas if r['snap_oy'] != mode]
    print('measure rows', len(meas), 'snapped origin y mode', mode, 'rows differing', len(odd),
          Counter((r['snap_oy'], r['canvas_oy']) for r in odd).most_common(8))


if __name__ == '__main__':
    a = sys.argv[1:]
    if a[:1] == ['subset']:
        subset(a[1], a[2], a[3], a[4] if len(a) > 4 else 'measure')
    elif a[:1] == ['match']:
        match(a[1], a[2], int(a[3]))
    else:
        print(__doc__)
        sys.exit(64)
