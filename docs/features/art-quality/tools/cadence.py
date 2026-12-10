"""cadence.py <capture_dir> [segment-prefix]: walk and idle timing of the player and the puppy from an aq_capture_probe log.

For each actor: per walk segment, the step starts (a cell change), the walk frame (col) shown at each step start, frames
per step, how many steps one full walk cycle takes, and the idle frame changes (how often the idle picture changes and
the longest hold). Path-independent; reads only <capture_dir>/log.jsonl."""
import json
import os
import sys

cap = sys.argv[1]
prefix = sys.argv[2] if len(sys.argv) > 2 else ''
recs = [json.loads(l) for l in open(os.path.join(cap, 'log.jsonl'))]
fps = 60.0
for actor in ('player', 'puppy', 'cooper'):
    print(f'== {actor}')
    seg = None
    last_cell = None
    starts = []
    idle_changes = []
    last_idle = None
    counts = set()
    for d in recs:
        a = d.get(actor)
        if not a or 'cell' not in a:
            continue
        s = d.get('seg', '')
        if not s.startswith(prefix) or not s:
            last_cell = a['cell']
            continue
        if s != seg:
            if seg and seg.startswith('walk') and starts:
                cols = [c for _, c, _ in starts]
                print(f'  {seg}: {len(starts)} steps, col at each step start {cols}, frames {sorted(counts)}')
            seg = s
            starts = []
            counts = set()
        if a['cell'] != last_cell:
            starts.append((d['f'], a['col'], a.get('pose')))
            counts.add(a.get('frames'))
        last_cell = a['cell']
        if a.get('pose') == 'idle' and not a.get('moving') and s.startswith('stand'):
            key = (s, a['col'], a['row'])
            if last_idle is None or key != last_idle[0]:
                idle_changes.append((d['f'], s, a['col']))
                last_idle = (key, d['f'])
    if seg and seg.startswith('walk') and starts:
        print(f'  {seg}: {len(starts)} steps, col at each step start {[c for _, c, _ in starts]}, frames {sorted(counts)}')
    by_seg = {}
    for f, s, c in idle_changes:
        by_seg.setdefault(s, []).append((f, c))
    for s, ch in by_seg.items():
        gaps = [(ch[i + 1][0] - ch[i][0]) / fps for i in range(len(ch) - 1)]
        print(f'  {s}: idle picture changes {len(ch) - 1} times; holds {sorted(set(round(g, 3) for g in gaps))} s; cols {[c for _, c in ch][:10]}')
