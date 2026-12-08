"""crisp.py: does the engine draw the sprites as exact nearest-neighbour copies of their sheets (art-quality T1)?

  python3 crisp.py frame <capture_dir> <frame_no> <actor> <sheet_png> <fw> <fh> [zoom]
      Reads log.jsonl of an aq_capture_probe run, takes <actor> ("player" or "puppy") at <frame_no> (its screen-space
      origin, pose row/col), cuts that frame out of <sheet_png> (for the player pass a composited sheet, see compose_player.py),
      scales it by <zoom> (nearest) and compares every opaque sheet pixel with the movie frame f<frame_no>.png.
      Prints how many pixels match exactly, within 3/255, and the worst difference. Exact copies = no filtering blur.

  python3 crisp.py blocks <screenshot.png> <n> <x0> <y0> <w> <h>
      Horizontal and vertical run lengths of identical colour inside the region: in an n-times nearest upscale every run
      inside the game picture is a multiple of n (a run can merge neighbouring art pixels of the same colour). Prints the
      share of runs that are multiples of n. Blur or a fractional scale breaks this.
Path-independent: only the arguments name files. Pure Python (pngio.py next to it)."""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio


def cmd_frame(cap, fno, actor, sheet, fw, fh, zoom=1):
    rec = None
    for line in open(os.path.join(cap, 'log.jsonl')):
        d = json.loads(line)
        if d['f'] == fno:
            rec = d
            break
    a = rec[actor]
    frame = pngio.read(os.path.join(cap, 'f%08d.png' % fno))
    # Movie frame N is written after process frame N; the log line for frame N is written during it.
    sx, sy = round(a['screen_origin'][0]), round(a['screen_origin'][1])
    px = pngio.read(sheet)
    col, row = a['col'], a['row']
    total = exact = near = 0
    worst = 0
    for y in range(fh):
        for x in range(fw):
            p = px[row * fh + y][col * fw + x]
            if p[3] < 255:
                continue
            for dy in range(zoom):
                for dx in range(zoom):
                    fx, fy = sx + x * zoom + dx, sy + y * zoom + dy
                    if not (0 <= fx < len(frame[0]) and 0 <= fy < len(frame)):
                        continue
                    q = frame[fy][fx]
                    diff = max(abs(p[i] - q[i]) for i in range(3))
                    total += 1
                    exact += diff == 0
                    near += diff <= 3
                    worst = max(worst, diff)
    print(f"{actor} f{fno} pose {a['pose']} row {row} col {col} origin {a['screen_origin']} zoom {zoom}: "
          f"{total} px, exact {exact} ({exact * 100 // max(total, 1)}%), within 3/255 {near} ({near * 100 // max(total, 1)}%), worst {worst}")


def cmd_blocks(shot, n, x0, y0, w, h):
    px = pngio.read(shot)
    runs = []
    for y in range(y0, y0 + h):
        row = px[y]
        start = x0
        for x in range(x0 + 1, x0 + w + 1):
            if x == x0 + w or row[x][:3] != row[start][:3]:
                if start != x0 and x != x0 + w:  # whole runs only (not cut by the region edge)
                    runs.append(x - start)
                start = x
    for x in range(x0, x0 + w, 7):
        start = y0
        for y in range(y0 + 1, y0 + h + 1):
            if y == y0 + h or px[y][x][:3] != px[start][x][:3]:
                if start != y0 and y != y0 + h:
                    runs.append(y - start)
                start = y
    mult = sum(1 for r in runs if r % n == 0)
    print(f"{os.path.basename(shot)} region {x0},{y0} {w}x{h}: {len(runs)} runs, multiples of {n}: {mult * 100 / max(len(runs), 1):.1f}%,"
          f" shortest {min(runs) if runs else '-'}")


if __name__ == '__main__':
    if sys.argv[1] == 'frame':
        cmd_frame(sys.argv[2], int(sys.argv[3]), sys.argv[4], sys.argv[5], int(sys.argv[6]), int(sys.argv[7]),
                  int(sys.argv[8]) if len(sys.argv) > 8 else 1)
    else:
        cmd_blocks(sys.argv[2], int(sys.argv[3]), *[int(v) for v in sys.argv[4:8]])
