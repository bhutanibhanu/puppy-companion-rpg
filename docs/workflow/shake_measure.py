"""shake_measure.py: measure whole-picture background jumps (camera shake) frame by frame, with real timing.

Written for camera-fix (spec 11 lane 1, coordination R8 condition 3 and R9b condition 3). It measures how far a stable,
textured background region (ROI) has moved in every decoded frame, relative to a reference frame, on both axes, and reports
jumps ("pops": a move that comes back), pans (a move that stays) and their durations from the frames' own timestamps.

  python3 -I docs/workflow/shake_measure.py video  <file.mov> --rect X,Y,W,H [--scale 6] [--range R] [--out report.txt]
  python3 -I docs/workflow/shake_measure.py frames <dir of PNGs> --rect X,Y,W,H [--fps 30] [--scale 1] [--range R]
  python3 -I docs/workflow/shake_measure.py --self-test

Inputs
  video   every frame is decoded once, as it is stored (`ffmpeg -fps_mode passthrough`: no resampling, so no invented duplicate
          frames), and its timestamp is read per decoded frame with `ffprobe -show_frames`. If the two counts differ the tool
          stops (exit 2) and prints both: it never reports a frame without its own timestamp.
  frames  a movie-mode folder (`--write-movie <dir>/f.png`): PNGs in name order, decoded by ffmpeg's image2 glob reader (the
          decoded count must equal the file count); time = index / --fps.
--rect    the ROI in source pixels. Choose stable textured background inside the game picture, away from actors, speech
          bubbles and recording UI (the macOS capture bar, the mouse pointer).
--scale   the measured size of one game pixel in source pixels: 6 for the owner's 3024x1964 recordings at 6x, 1 for logical
          movie-mode frames (never 6 on a logical capture). Shifts are reported in source px and in game px (source / scale).
--range   the largest shift searched per axis against the current reference, in source px (default 3 * scale, at least 3).

Method
  Each frame's ROI is reduced to banded profiles: per vertical band of columns, the mean of each row; per horizontal band of
  rows, the mean of each column (6 bands each). The vertical offset is the shift that minimises the mean absolute difference
  between the frame's and the reference's row profiles over their overlap (all bands together); the horizontal offset
  likewise with the column profiles. The reference starts as the first frame and moves to
  the current frame when an offset passes half the search range (a pan), carrying the accumulated offset, so long pans stay
  measurable.
  Refusals instead of a false zero: the reference profile must have texture (mean absolute step between neighbouring entries
  between entries one game pixel apart >= --min-texture, default 0.5 grey levels), and every match must be unambiguous: the best shift's error must beat the best
  error among shifts at least 2 px away from it by a margin (>= --min-margin, default 0.5 grey levels, and >= 20 percent of that
  second error), and must beat both neighbouring shifts by 10 percent of their error (a tie between s and s+1 means a
  half-pixel blend, so the whole-pixel answer would be a guess). A refused frame makes the run exit 3 with the frame index
  and reason.
  Duplicates: a frame whose full decoded picture is byte-identical to the previous one is marked `dup`. It is not an
  independent observation (not counted as an event, not measured), but its timestamp still counts in a pop's duration.

Report (stdout or --out): a header with the source, decoded-frame and timestamp counts, duplicates, ROI, scale and range;
one line per frame (index, time, dup flag, dx, dy in source px, confidence margins); one line per change in offset between
consecutive distinct frames (an "event"); pops (an excursion from a resting offset that returns to it within --pop-frames
distinct frames, default 6) with start time, end time and duration; pans (net offset changes that stay); a summary.
Exit codes: 0 measured, 2 frame/timestamp mismatch or decode failure, 3 an uninformative or ambiguous ROI, 64 usage.
"""
import glob
import hashlib
import os
import subprocess
import sys
import tempfile

MIN_TEXTURE = 0.5
MIN_MARGIN = 0.5
REL_MARGIN = 0.2
ADJ_REL = 0.1  # the best shift must also beat both neighbouring shifts by 10% of their error (a tie = half-pixel ambiguity)
POP_FRAMES = 6


class Refusal(Exception):
    def __init__(self, code, msg):
        super().__init__(msg)
        self.code = code


# ---------------------------------------------------------------- profiles and matching

BANDS = 6


def roi_of(frame, width, rect):
    """The ROI's pixels (rect = x, y, w, h) as one row-major bytes object."""
    x, y, w, h = rect
    return b"".join(frame[(y + r) * width + x:(y + r) * width + x + w] for r in range(h))


def row_bands(roi, w, h, c0, c1, bands=BANDS):
    """Per vertical band of columns inside [c0, c1): the mean of every ROI row (h values per band)."""
    out = []
    for b in range(bands):
        x0 = c0 + (c1 - c0) * b // bands
        x1 = c0 + (c1 - c0) * (b + 1) // bands
        n = x1 - x0
        out.append([sum(roi[r * w + x0:r * w + x1]) / n for r in range(h)])
    return out


def col_bands(roi, w, r0, r1, bands=BANDS):
    """Per horizontal band of rows inside [r0, r1): the mean of every ROI column (w values per band)."""
    out = []
    for b in range(bands):
        y0 = r0 + (r1 - r0) * b // bands
        y1 = r0 + (r1 - r0) * (b + 1) // bands
        n = y1 - y0
        out.append([sum(roi[y0 * w + c:y1 * w:w][:n]) / n for c in range(w)])
    return out


def texture(profile_bands, step=1):
    """Mean absolute change between entries `step` apart (step = the scale, so a 6x picture is judged per game px),
    averaged over the bands."""
    tot = 0.0
    for p in profile_bands:
        if len(p) <= step:
            return 0.0
        tot += sum(abs(p[i + step] - p[i]) for i in range(len(p) - step)) / (len(p) - step)
    return tot / len(profile_bands)


def match(ref, cur, rng):
    """Best shift s (cur[i] ~ ref[i - s], i.e. content moved by +s) in [-rng, rng] over all bands; returns
    (s, best_err, second_err, adj_err) where second_err is the best error among shifts at least 2 px from s and adj_err
    the best error of the two shifts next to s (inf if none)."""
    n = len(ref[0])
    errs = {}
    for s in range(-rng, rng + 1):
        lo = max(0, s)
        hi = min(n, n + s)
        if hi - lo < max(8, n // 2):
            continue
        tot = 0.0
        for rb, cb in zip(ref, cur):
            for i in range(lo, hi):
                tot += abs(cb[i] - rb[i - s])
        errs[s] = tot / ((hi - lo) * len(ref))
    best = min(errs, key=lambda k: (errs[k], abs(k)))
    far = [e for k, e in errs.items() if abs(k - best) >= 2]
    second = min(far) if far else float("inf")
    near = [e for k, e in errs.items() if abs(k - best) == 1]
    adj = min(near) if near else float("inf")
    return best, errs[best], second, adj


def confident(best_err, second_err, min_margin, adj_err=float("inf")):
    """(ok, margin): the best shift must beat the shifts >= 2 px away by min_margin and REL_MARGIN, and must not tie a
    neighbouring shift (adj_err - best_err >= ADJ_REL * adj_err): a tie means the content sits between two shifts
    (a half-pixel blend), so the 1-px answer would be a guess."""
    if second_err == float("inf"):
        return False, 0.0
    margin = second_err - best_err
    if adj_err != float("inf") and (adj_err - best_err) < max(1e-9, ADJ_REL * adj_err):
        return False, adj_err - best_err
    return (margin >= min_margin and margin >= REL_MARGIN * second_err), margin


def measure_pair(ref, cur, w, h, rng):
    """Two-stage match of cur against ref (ROI bytes): vertical over the columns both share, then horizontal over the rows
    both share at that vertical offset, then vertical again with the horizontal offset (one refinement), so a move on one
    axis does not blur the other axis' profiles. Returns (dx, dy, (best, second) for x, (best, second) for y)."""
    sx = 0
    sy, ey, e2y, a2y = match(row_bands(ref, w, h, 0, w), row_bands(cur, w, h, 0, w), rng)
    for _ in range(2):
        lo, hi = max(0, sy), min(h, h + sy)
        cr = col_bands(cur, w, lo, hi)
        rr = col_bands(ref, w, lo - sy, hi - sy)
        sx, ex, e2x, a2x = match(rr, cr, rng)
        c0, c1 = max(0, sx), min(w, w + sx)
        rc = row_bands(cur, w, h, c0, c1)
        rf = row_bands(ref, w, h, c0 - sx, c1 - sx)
        new_sy, ey, e2y, a2y = match(rf, rc, rng)
        if new_sy == sy:
            break
        sy = new_sy
    return sx, sy, (ex, e2x, a2x), (ey, e2y, a2y)


# ---------------------------------------------------------------- analysis (streaming; also used by the self-test)

class Analyzer:
    """Fed one decoded frame at a time (only the reference ROI and the last digest are kept, so 6 MB frames stream)."""

    def __init__(self, width, rect, scale=1, rng=None, min_texture=MIN_TEXTURE, min_margin=MIN_MARGIN):
        self.width = width
        self.rect = rect
        self.scale = scale
        self.rng = rng if rng is not None else max(3, 3 * scale)
        self.min_texture = min_texture
        self.min_margin = min_margin
        self.rows = []
        self.prev_digest = None
        self.ref = None
        self.ref_off = (0, 0)
        self.last = None

    def feed(self, frame, t):
        i = len(self.rows)
        digest = hashlib.sha1(frame).digest()
        if digest == self.prev_digest:
            self.rows.append({"i": i, "t": t, "dup": True, "dx": self.last[0], "dy": self.last[1], "mx": None, "my": None})
            return
        self.prev_digest = digest
        x, y, w, h = self.rect
        roi = roi_of(frame, self.width, self.rect)
        if self.ref is None:
            step = max(1, self.scale)
            tr = texture(row_bands(roi, w, h, 0, w), step)
            tc = texture(col_bands(roi, w, 0, h), step)
            if tr < self.min_texture or tc < self.min_texture:
                raise Refusal(3, "uninformative ROI %s: texture rows %.3f cols %.3f (< %.3f)"
                              % (self.rect, tr, tc, self.min_texture))
            self.ref = roi
            self.last = (0, 0)
            self.rows.append({"i": i, "t": t, "dup": False, "dx": 0, "dy": 0, "mx": None, "my": None})
            return
        sx, sy, (ex, e2x, a2x), (ey, e2y, a2y) = measure_pair(self.ref, roi, w, h, self.rng)
        oky, my = confident(ey, e2y, self.min_margin, a2y)
        okx, mx = confident(ex, e2x, self.min_margin, a2x)
        if not (oky and okx):
            raise Refusal(3, "ambiguous match at frame %d (t=%s): dy=%d margin %.3f, dx=%d margin %.3f (min %.3f, %d%% of "
                             "second)" % (i, t, sy, my, sx, mx, self.min_margin, int(REL_MARGIN * 100)))
        off = (self.ref_off[0] + sx, self.ref_off[1] + sy)
        self.rows.append({"i": i, "t": t, "dup": False, "dx": off[0], "dy": off[1], "mx": mx, "my": my})
        self.last = off
        if abs(sx) * 2 > self.rng or abs(sy) * 2 > self.rng:
            self.ref = roi
            self.ref_off = off


def analyse(frames, times, width, rect, scale=1, rng=None, min_texture=MIN_TEXTURE, min_margin=MIN_MARGIN,
            pop_frames=POP_FRAMES):
    """frames: full grey frames (bytes) or an iterator of them; times: one timestamp per frame. Raises Refusal."""
    an = Analyzer(width, rect, scale, rng, min_texture, min_margin)
    n = 0
    for fr in frames:
        an.feed(fr, times[n] if n < len(times) else None)
        n += 1
    if n != len(times):
        raise Refusal(2, "frame/timestamp mismatch: %d decoded frames, %d timestamps" % (n, len(times)))
    if n == 0:
        raise Refusal(2, "no frames decoded")
    return summarise(an.rows, scale, pop_frames)


def summarise(rows, scale, pop_frames):
    distinct = [r for r in rows if not r["dup"]]
    events = []
    for a, b in zip(distinct, distinct[1:]):
        if (a["dx"], a["dy"]) != (b["dx"], b["dy"]):
            events.append({"i": b["i"], "t": b["t"], "ddx": b["dx"] - a["dx"], "ddy": b["dy"] - a["dy"],
                           "dx": b["dx"], "dy": b["dy"]})
    # Pops: leave a resting offset and come back to it within pop_frames distinct frames.
    pops = []
    k = 1
    while k < len(distinct):
        base = (distinct[k - 1]["dx"], distinct[k - 1]["dy"])
        cur = (distinct[k]["dx"], distinct[k]["dy"])
        if cur == base:
            k += 1
            continue
        back = None
        for j in range(k + 1, min(len(distinct), k + pop_frames + 1)):
            if (distinct[j]["dx"], distinct[j]["dy"]) == base:
                back = j
                break
        if back is None:
            k += 1
            continue
        start_t = distinct[k]["t"]
        end_t = distinct[back]["t"]
        peak = max((distinct[m] for m in range(k, back)),
                   key=lambda r: max(abs(r["dx"] - base[0]), abs(r["dy"] - base[1])))
        pops.append({"start_i": distinct[k]["i"], "end_i": distinct[back]["i"], "start_t": start_t, "end_t": end_t,
                     "duration": end_t - start_t, "distinct_frames": back - k,
                     "decoded_frames": distinct[back]["i"] - distinct[k]["i"],
                     "peak_dx": peak["dx"] - base[0], "peak_dy": peak["dy"] - base[1]})
        k = back + 1
    in_pop = set()
    for p in pops:
        in_pop.update(range(p["start_i"], p["end_i"] + 1))
    pan_events = [e for e in events if e["i"] not in in_pop]
    net = (distinct[-1]["dx"] - distinct[0]["dx"], distinct[-1]["dy"] - distinct[0]["dy"]) if distinct else (0, 0)
    return {"rows": rows, "events": events, "pops": pops, "pan_events": pan_events, "scale": scale,
            "decoded": len(rows), "dups": len(rows) - len(distinct), "distinct": len(distinct), "net": net,
            "x_events": sum(1 for e in events if e["ddx"]), "y_events": sum(1 for e in events if e["ddy"])}


def render(res, header):
    sc = res["scale"]
    g = lambda v: ("%g" % (v / sc))
    out = list(header)
    out.append("decoded_frames %d  duplicates %d  distinct %d  scale %d (source px per game px)"
               % (res["decoded"], res["dups"], res["distinct"], sc))
    out.append("summary: events %d (x %d, y %d)  pops %d  pan_events %d  net dx %s dy %s game px"
               % (len(res["events"]), res["x_events"], res["y_events"], len(res["pops"]), len(res["pan_events"]),
                  g(res["net"][0]), g(res["net"][1])))
    out.append("")
    out.append("# pops: start_frame end_frame start_t end_t duration_ms distinct_frames decoded_frames peak_dx peak_dy (game px)")
    for p in res["pops"]:
        out.append("pop %d %d %.6f %.6f %.1f %d %d %s %s" % (p["start_i"], p["end_i"], p["start_t"], p["end_t"],
                                                          p["duration"] * 1000, p["distinct_frames"], p["decoded_frames"],
                                                          g(p["peak_dx"]), g(p["peak_dy"])))
    out.append("# events: frame t ddx ddy dx dy (source px) | game px")
    for e in res["events"]:
        out.append("event %d %.6f %d %d %d %d | %s %s" % (e["i"], e["t"], e["ddx"], e["ddy"], e["dx"], e["dy"],
                                                         g(e["ddx"]), g(e["ddy"])))
    out.append("# frames: frame t dup dx dy margin_x margin_y (source px)")
    for r in res["rows"]:
        mx = "-" if r["mx"] is None else "%.2f" % r["mx"]
        my = "-" if r["my"] is None else "%.2f" % r["my"]
        out.append("frame %d %.6f %s %d %d %s %s" % (r["i"], r["t"], "dup" if r["dup"] else "-", r["dx"], r["dy"], mx, my))
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- decoding

def _probe_size(path):
    p = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                        "-of", "csv=p=0", path], capture_output=True, text=True)
    if p.returncode != 0 or not p.stdout.strip():
        raise Refusal(2, "ffprobe failed on %s: %s" % (path, p.stderr.strip()[-300:]))
    w, h = p.stdout.strip().splitlines()[0].split(",")[:2]
    return int(w), int(h)


def _decode(args, width, height):
    """Yields the decoded grey frames from ffmpeg one at a time (no resampling: -fps_mode passthrough). ffmpeg's stderr goes
    to a temporary file (a pipe could fill up and deadlock both processes) and its stdin is closed."""
    errf = tempfile.TemporaryFile()
    p = subprocess.Popen(["ffmpeg", "-nostdin", "-v", "error"] + args + ["-fps_mode", "passthrough", "-vf", "format=gray",
                                                                          "-f", "rawvideo", "-"], stdin=subprocess.DEVNULL,
                         stdout=subprocess.PIPE, stderr=errf)
    size = width * height
    try:
        while True:
            buf = p.stdout.read(size)
            if not buf:
                break
            if len(buf) != size:
                raise Refusal(2, "a decoded frame is short (%d of %d bytes)" % (len(buf), size))
            yield buf
        if p.wait() != 0:
            errf.seek(0)
            raise Refusal(2, "ffmpeg decode failed: %s" % errf.read().decode(errors="replace")[-300:])
    finally:
        if p.poll() is None:
            p.kill()
            p.wait()
        errf.close()


def _check_rect(rect, width, height):
    x, y, w, h = rect
    if x < 0 or y < 0 or w <= 0 or h <= 0 or x + w > width or y + h > height:
        raise Refusal(64, "ROI %s is outside the %dx%d frame" % (rect, width, height))


def load_video(path, rect):
    width, height = _probe_size(path)
    _check_rect(rect, width, height)
    p = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                        "frame=best_effort_timestamp_time", "-of", "csv=p=0", path], capture_output=True, text=True)
    if p.returncode != 0:
        raise Refusal(2, "ffprobe frame timestamps failed: %s" % p.stderr.strip()[-300:])
    times = []
    for line in p.stdout.splitlines():
        v = line.strip().strip(",")
        if not v:
            continue
        if v == "N/A":
            raise Refusal(2, "a decoded frame has no timestamp (N/A) in %s" % path)
        times.append(float(v))
    return _decode(["-i", path], width, height), times, width, height


def _png_size(path):
    with open(path, "rb") as fh:
        head = fh.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n" or head[12:16] != b"IHDR":
        raise Refusal(2, "%s is not a PNG file" % path)
    return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")


def load_frames(folder, fps, rect):
    files = sorted(glob.glob(os.path.join(folder, "*.png")))
    if not files:
        raise Refusal(2, "no PNG files in %s" % folder)
    width, height = _png_size(files[0])
    for f in files:  # a size change would be rescaled silently by ffmpeg: refuse it here, naming the file
        if _png_size(f) != (width, height):
            raise Refusal(2, "%s is %dx%d, the first frame is %dx%d" % ((f,) + _png_size(f) + (width, height)))
    _check_rect(rect, width, height)
    # One ffmpeg process over the folder's PNGs in name order (image2 glob; the frame count is checked against the files).
    if any(ch in folder for ch in "*?[]"):
        raise Refusal(64, "the folder path must not contain glob characters: %s" % folder)
    times = [k / float(fps) for k in range(len(files))]
    pattern = os.path.join(folder, "*.png")
    return _decode(["-f", "image2", "-pattern_type", "glob", "-framerate", str(fps), "-i", pattern], width, height), \
        times, width, height, files


# ---------------------------------------------------------------- self-test

def _texture_image(w, h, seed=12345, block=3):
    state = seed
    vals = {}
    img = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            key = (x // block, y // block)
            if key not in vals:
                state = (state * 1103515245 + 12345) & 0x7FFFFFFF
                vals[key] = 40 + (state >> 16) % 180
            img[y * w + x] = vals[key]
    return img


def _crop(img, iw, x, y, w, h):
    out = bytearray(w * h)
    for r in range(h):
        out[r * w:(r + 1) * w] = img[(y + r) * iw + x:(y + r) * iw + x + w]
    return bytes(out)


def _write_grey_png(path, pixels, w, h):
    import struct
    import zlib
    raw = b"".join(b"\x00" + pixels[r * w:(r + 1) * w] for r in range(h))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
                 + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def self_test():
    W, H = 160, 320
    big_w, big_h = W + 40, H + 40
    world = _texture_image(big_w, big_h)
    base = (20, 20)

    def frame(dx=0, dy=0, tag=None):
        # Content moved by (+dx, +dy) on screen = the camera window moved by (-dx, -dy). `tag` changes one pixel outside the
        # ROI, so two frames with the same offset are still distinct pictures (an actor moved elsewhere), not duplicates.
        out = bytearray(_crop(world, big_w, base[0] - dx, base[1] - dy, W, H))
        if tag is not None:
            out[0] = tag % 256
        return bytes(out)

    rect = (4, 4, W - 8, H - 8)
    failures = []

    def check(name, cond):
        if not cond:
            failures.append(name)

    def run(offsets, times=None, **kw):
        frs = [frame(o[0], o[1], k) for k, o in enumerate(offsets)]
        ts = times if times is not None else [k / 60.0 for k in range(len(frs))]
        return analyse(frs, ts, W, rect, **kw)

    # 1. still
    r = run([(0, 0)] * 8)
    check("still: no events", len(r["events"]) == 0 and len(r["pops"]) == 0)
    # 2. one-frame vertical pop of 1 px
    r = run([(0, 0)] * 3 + [(0, 1)] + [(0, 0)] * 3)
    check("1-frame y pop", len(r["pops"]) == 1 and r["pops"][0]["peak_dy"] == 1 and r["pops"][0]["distinct_frames"] == 1
          and r["y_events"] == 2 and r["x_events"] == 0)
    # 3. two-frame horizontal pop of -1 px
    r = run([(0, 0)] * 3 + [(-1, 0)] * 2 + [(0, 0)] * 3)
    check("2-frame x pop", len(r["pops"]) == 1 and r["pops"][0]["peak_dx"] == -1 and r["pops"][0]["distinct_frames"] == 2
          and r["x_events"] == 2 and r["y_events"] == 0)
    # 4. a steady pan (no pops, net movement kept, long enough to re-anchor the reference)
    r = run([(0, k) for k in range(12)])
    check("pan: no pops, net dy 11", len(r["pops"]) == 0 and r["net"] == (0, 11) and len(r["pan_events"]) == 11)
    # 5. duplicates: not events, but their time counts in the pop duration
    frs = [frame(0, 0), frame(0, 0), frame(0, 6), frame(0, 6), frame(0, 6), frame(0, 0), frame(0, 0)]
    ts = [0.0, 0.01, 0.02, 0.03, 0.05, 0.07, 0.08]
    r = analyse(frs, ts, W, rect, scale=6)
    check("dups counted", r["dups"] == 4 and r["distinct"] == 3)
    check("dup pop duration from PTS", len(r["pops"]) == 1 and abs(r["pops"][0]["duration"] - 0.05) < 1e-9
          and r["pops"][0]["decoded_frames"] == 3 and r["pops"][0]["distinct_frames"] == 1
          and r["pops"][0]["peak_dy"] == 6)
    # 6. frame/timestamp mismatch refused
    try:
        analyse([frame()] * 3, [0.0, 0.1], W, rect)
        failures.append("mismatch not refused")
    except Refusal as e:
        check("mismatch exit 2", e.code == 2)
    # 7. flat ROI refused
    flat = bytes([128]) * (W * H)
    try:
        analyse([flat, flat], [0.0, 0.1], W, rect)
        failures.append("flat not refused")
    except Refusal as e:
        check("flat exit 3", e.code == 3)
    # 8. a periodic ROI (stripes with period 2) is ambiguous for a range >= 2
    stripes = bytes(((y % 2) * 200 + 20 + (x % 2) * 30) for y in range(H) for x in range(W))
    stripes2 = bytes(((y + 1) % 2 * 200 + 20 + (x % 2) * 30) for y in range(H) for x in range(W))
    try:
        analyse([stripes, stripes2], [0.0, 0.1], W, rect, rng=3)
        failures.append("periodic not refused")
    except Refusal as e:
        check("periodic exit 3", e.code == 3)
    # 9b. a half-pixel blend (the frame between offsets 0 and 1, as a resampled picture) ties two adjacent shifts: refused
    a, b = frame(0, 0), frame(0, 1)
    blend = bytes((x + y + 1) // 2 for x, y in zip(a, b))
    try:
        analyse([a, blend], [0.0, 0.1], W, rect)
        failures.append("adjacent tie (half-pixel blend) not refused")
    except Refusal as e:
        check("adjacent tie exit 3", e.code == 3)
    # 9. both axes at once
    r = run([(0, 0), (2, -1), (0, 0)])
    check("both axes", len(r["pops"]) == 1 and r["pops"][0]["peak_dx"] == 2 and r["pops"][0]["peak_dy"] == -1)
    # 10. the PNG-folder path end to end (ffmpeg decode, name order, count check): a 1-frame pop in a written sequence
    import shutil
    if shutil.which("ffmpeg"):
        tmp = tempfile.mkdtemp(prefix="shake_measure_selftest_")
        try:
            offs = [(0, 0), (0, 0), (0, 1), (0, 0), (0, 0)]
            for k, o in enumerate(offs):
                _write_grey_png(os.path.join(tmp, "f%08d.png" % k), frame(o[0], o[1], k), W, H)
            frs, ts, fw, fh, files = load_frames(tmp, 30, rect)
            r = analyse(frs, ts, fw, rect)
            check("png folder: 5 frames, 1 pop", r["decoded"] == 5 and len(r["pops"]) == 1 and r["pops"][0]["peak_dy"] == 1
                  and abs(r["pops"][0]["duration"] - 1 / 30.0) < 1e-9)
        except Refusal as e:
            failures.append("png folder refused: %s" % e)
        finally:
            for f in glob.glob(os.path.join(tmp, "*")):
                os.remove(f)
            os.rmdir(tmp)
    else:
        failures.append("ffmpeg not on PATH (needed for the PNG-folder check)")
    for f in failures:
        print("SELF-TEST FAIL:", f)
    print("self-test:", "OK" if not failures else "FAILED (%d)" % len(failures))
    return 0 if not failures else 1


# ---------------------------------------------------------------- command line

def main(argv):
    if argv[:1] == ["--self-test"]:
        return self_test()
    if len(argv) < 2 or argv[0] not in ("video", "frames"):
        print(__doc__)
        return 64
    mode, src = argv[0], argv[1]
    opts = {"--rect": None, "--scale": "1", "--range": None, "--fps": "30", "--out": None, "--min-texture": str(MIN_TEXTURE),
            "--min-margin": str(MIN_MARGIN), "--pop-frames": str(POP_FRAMES)}
    k = 2
    while k < len(argv):
        if argv[k] not in opts or k + 1 >= len(argv):
            print("unknown or incomplete option: %s" % argv[k])
            return 64
        opts[argv[k]] = argv[k + 1]
        k += 2
    if not opts["--rect"]:
        print("--rect X,Y,W,H is required")
        return 64
    rect = tuple(int(v) for v in opts["--rect"].split(","))
    scale = int(opts["--scale"])
    rng = int(opts["--range"]) if opts["--range"] else None
    try:
        if mode == "video":
            frames, times, width, height = load_video(src, rect)
            timing = "per-frame best_effort_timestamp_time from ffprobe -show_frames; decode -fps_mode passthrough"
        else:
            frames, times, width, height, files = load_frames(src, float(opts["--fps"]), rect)
            timing = "index / %s fps (movie mode fixed fps); %d PNG files" % (opts["--fps"], len(files))
        res = analyse(frames, times, width, rect, scale=scale, rng=rng, min_texture=float(opts["--min-texture"]),
                      min_margin=float(opts["--min-margin"]), pop_frames=int(opts["--pop-frames"]))
    except Refusal as e:
        print("REFUSED (exit %d): %s" % (e.code, e))
        return e.code
    header = ["shake_measure %s %s" % (mode, src), "frame size %dx%d  timestamps %d  timing: %s" % (width, height, len(times), timing),
              "ROI x=%d y=%d w=%d h=%d (source px)  range %d" % (rect + (rng if rng is not None else max(3, 3 * scale),))]
    text = render(res, header)
    if opts["--out"]:
        with open(opts["--out"], "w") as fh:
            fh.write(text)
        print("\n".join(text.splitlines()[:5]))
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
