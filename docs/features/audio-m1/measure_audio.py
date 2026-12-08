"""audio-m1 T10: measured levels, loop seams and a worst-case mix of the 15 shipped audio files.

Usage: python3 -I measure_audio.py <repo> > report.md
Decodes with ffmpeg (f32le, native rate and channels). Pure Python (no numpy). Prints markdown.
"""
import array
import json
import math
import subprocess
import sys

repo = sys.argv[1]
catalog = json.load(open(repo + "/data/audio/audio.json"))


def probe(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
         "stream=sample_rate,channels,bit_rate,duration,codec_name", "-of", "json", path],
        capture_output=True, text=True, check=True).stdout
    s = json.loads(out)["streams"][0]
    return {"rate": int(s["sample_rate"]), "ch": int(s["channels"]), "bit_rate": int(s.get("bit_rate", 0)),
            "codec": s["codec_name"], "dur": float(s.get("duration", 0))}


def decode(path, info):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-acodec", "pcm_f32le", "-"],
                         capture_output=True, check=True).stdout
    a = array.array("f")
    a.frombytes(raw)
    return a


def db(x):
    return 20 * math.log10(x) if x > 1e-9 else -120.0


def peak_rms(a):
    pk = max(max(a), -min(a))
    ss = 0.0
    for v in a:
        ss += v * v
    return pk, math.sqrt(ss / len(a))


def res_path(p):
    return repo + "/" + p.replace("res://", "")


files = []  # (id, path, gain_db, kind)
for mid, rec in catalog["music"].items():
    files.append(("music/" + mid, rec["path"], rec["volume_db"], "music"))
for sid, rec in catalog["sfx"].items():
    for p in rec["paths"]:
        files.append(("sfx/" + sid, p, rec["volume_db"], rec["voice"] + ":" + rec["kind"]))

print("## File levels (measured with ffmpeg, sample peak and RMS of the decoded stream)\n")
print("| File | Codec | Rate | Ch | kbps | Length s | Peak dBFS | RMS dBFS | Gain dB | Peak after gain dBFS |")
print("|---|---|---|---|---|---|---|---|---|---|")
data = {}
for fid, p, gain, kind in files:
    path = res_path(p)
    info = probe(path)
    a = decode(path, info)
    pk, rms = peak_rms(a)
    data[p] = (info, a, pk, rms, gain, kind, fid)
    length = len(a) / info["ch"] / info["rate"]
    print("| `%s` | %s | %d | %d | %d | %.2f | %.2f | %.2f | %+.1f | %.2f |" % (
        p.replace("res://assets/audio/", ""), info["codec"], info["rate"], info["ch"], info["bit_rate"] // 1000, length,
        db(pk), db(rms), gain, db(pk) + gain))

print("\n## Loop seams (music; Godot loops the whole stream, end back to start)\n")
print("The jump is the sample difference across the loop point (last frame to first frame). "
      "The reference is the 99.9th percentile of the ordinary sample-to-sample difference within the file. "
      "Ratio = jump / reference (under 1 means the seam is no bigger than ordinary movement in the waveform).\n")
print("| Track | Length s | Last-to-first jump (worst channel) | Reference p99.9 | Ratio | RMS last 50 ms dBFS | RMS first 50 ms dBFS |")
print("|---|---|---|---|---|---|---|")
for p, (info, a, pk, rms, gain, kind, fid) in data.items():
    if kind != "music":
        continue
    ch = info["ch"]
    n = len(a) // ch
    worst = 0.0
    ref = 0.0
    for c in range(ch):
        chan = a[c::ch]
        jump = abs(chan[0] - chan[-1])
        diffs = sorted(abs(chan[i + 1] - chan[i]) for i in range(0, len(chan) - 1, 7))
        r = diffs[int(len(diffs) * 0.999)]
        worst = max(worst, jump)
        ref = max(ref, r)
    win = int(0.05 * info["rate"])

    def rms_of(lo, hi):
        ss = 0.0
        cnt = 0
        for i in range(lo * ch, hi * ch):
            ss += a[i] * a[i]
            cnt += 1
        return math.sqrt(ss / cnt)

    print("| `%s` | %.2f | %.5f | %.5f | %.2f | %.1f | %.1f |" % (
        fid, n / info["rate"], worst, ref, (worst / ref if ref else 0), db(rms_of(n - win, n)), db(rms_of(0, win))))


def at_gain(sample, gain):
    return sample * (10 ** (gain / 20))


print("\n## Worst-case mix\n")
music = [(p, v) for p, v in data.items() if v[5] == "music"]
cues = sorted([v for p, v in data.items() if v[5].startswith("cue")], key=lambda v: -(v[2] * 10 ** (v[4] / 20)))
steps = sorted([v for p, v in data.items() if v[5].startswith("step")], key=lambda v: -(v[2] * 10 ** (v[4] / 20)))
# the voice pools: 4 cue voices and 2 step voices; take distinct sounds by peak after gain
seen = set()
top_cues = []
for v in cues:
    if v[6] not in seen:
        seen.add(v[6])
        top_cues.append(v)
top_cues = top_cues[:4]
seen = set()
top_steps = []
for v in steps:
    if v[6] not in seen:
        seen.add(v[6])
        top_steps.append(v)
top_steps = top_steps[:2]
sfx_bound = sum(v[2] * 10 ** (v[4] / 20) for v in top_cues + top_steps)
print("Voices counted: 4 cue voices (%s) and 2 step voices (%s), every one at its own peak, buses at 0 dB (slider 10), "
      "pitch jitter ignored (a resample changes a peak by well under 1 dB).\n" % (
          ", ".join(v[6] for v in top_cues), ", ".join(v[6] for v in top_steps)))
print("| Music track | Music peak after gain (linear) | SFX peaks summed (linear) | Upper bound dBFS (all peaks coincide) | Aligned-peak mix dBFS |")
print("|---|---|---|---|---|")
for p, v in music:
    info, a, pk, rms, gain, kind, fid = v
    music_peak = pk * 10 ** (gain / 20)
    bound = music_peak + sfx_bound
    # aligned mix: put every sfx's own peak sample on the music's loudest sample (frame), sum, take the peak of the mix window
    ch = info["ch"]
    peak_i = max(range(0, len(a), ch), key=lambda i: abs(a[i]))
    mix_peak = 0.0
    window = int(0.3 * info["rate"])
    peaks_at = {}
    for sv in top_cues + top_steps:
        sinfo, sa = sv[0], sv[1]
        peaks_at[id(sv)] = max(range(0, len(sa), sinfo["ch"]), key=lambda i: abs(sa[i])) // sinfo["ch"]
    for off in range(-window, window, 1):
        pos = peak_i // ch + off
        if pos < 0 or pos >= len(a) // ch:
            continue
        s = a[pos * ch] * 10 ** (gain / 20)
        for sv in top_cues + top_steps:
            sinfo, sa, spk, srms, sgain, skind, sfid = sv
            sch = sinfo["ch"]
            idx = peaks_at[id(sv)] + off
            if 0 <= idx < len(sa) // sch:
                s += sa[idx * sch] * 10 ** (sgain / 20)
        mix_peak = max(mix_peak, abs(s))
    print("| `%s` | %.3f | %.3f | %.2f | %.2f |" % (fid, music_peak, sfx_bound, db(bound), db(mix_peak)))
print("\nBelow 0 dBFS means no clipping at the master output for that mix at slider 10. The sample peaks above are of "
      "the decoded streams, not of what the speakers play (that depends on the machine's volume).")
