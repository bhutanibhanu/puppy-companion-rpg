#!/usr/bin/env python3
"""sample_page.py: writes docs/features/art-quality/sample-preview.html, the owner and reviewer preview of the art-quality
sample (T7). Self-contained: relative image paths only, the motion index inlined (a file:// page cannot fetch JSON), a small
JavaScript player for the 60 fps running-game sequences and for the sheets at their true in-game cadence.
Run after sample_evidence.py and sample_sheets.py. Pure Python, path-independent."""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..'))  # docs/features/art-quality
OUT = os.path.join(ROOT, 'sample-preview.html')

HOUSE = [(1240, 'standing, facing up (the start of the walk square)'), (1360, 'standing, facing down'),
         (1500, 'standing, facing left'), (1640, 'standing, facing up'), (1760, 'standing, facing right')]
STREET = [(2200, 'standing after walking right'), (2300, 'standing after walking down'),
          (2480, 'standing after walking left'), (2600, 'standing after walking up')]

# Sheet flipbooks: (title, before file, before frames, before holds, after file, after frames, after holds, frame h)
SHEETS = [
    ('Player walk', 'sample/human_walk_before_1x.png', 4, [0.075] * 4, 'sample/human_walk_after_1x.png', 8, [0.0375] * 8, 32),
    ('Player idle', 'sample/human_idle_before_1x.png', 2, [0.5, 0.5], 'sample/human_idle_after_1x.png', 4, [0.8, 0.6, 0.8, 0.12], 32),
    ('Beagle walk', 'sample/dog_beagle_tricolor_walk_before_1x.png', 6, [0.075] * 6, 'sample/dog_beagle_tricolor_walk_after_1x.png', 6, [0.05] * 6, 16),
    ('Beagle idle', 'sample/dog_beagle_tricolor_idle_before_1x.png', 8, [0.2] * 8, 'sample/dog_beagle_tricolor_idle_after_1x.png', 8, [0.2] * 8, 16),
    ('Beagle walk (lemon)', 'sample/dog_beagle_lemon_walk_before_1x.png', 6, [0.075] * 6, 'sample/dog_beagle_lemon_walk_after_1x.png', 6, [0.05] * 6, 16),
]

CSS = """
body{background:#1d1820;color:#f5f0e6;font:15px/1.45 -apple-system,Helvetica,Arial,sans-serif;margin:0 auto;max-width:1500px;padding:16px 24px}
h1{color:#ffd673;font-size:24px}h2{color:#ffd673;border-bottom:1px solid #4a3d52;padding-bottom:4px;margin-top:36px}
h3{color:#edd9bd;font-size:16px;margin:18px 0 6px}
.note{background:#2a2231;border:1px solid #6b5a74;border-radius:4px;padding:10px 14px;margin:12px 0}
.warn{border-color:#c9915a}
img.px,canvas{image-rendering:pixelated;image-rendering:crisp-edges}
img.px{display:block;margin:6px 0;max-width:100%}
.grid{display:flex;flex-wrap:wrap;gap:18px}
.cap{font-size:13px;color:#cdbfd8;margin:2px 0 14px}
.lbl{display:flex;justify-content:space-around;font-size:13px;color:#ffd673;max-width:100%}
table{border-collapse:collapse;font-size:13px}td,th{border:1px solid #4a3d52;padding:3px 8px;text-align:left}
button{background:#3a2f42;color:#f5f0e6;border:1px solid #6b5a74;border-radius:3px;padding:2px 9px;margin-right:4px;cursor:pointer}
.player{background:#251e2a;border:1px solid #4a3d52;border-radius:4px;padding:8px 10px;margin:10px 0}
code{color:#ffd673}
a{color:#8fc7ff}
"""

JS = r"""
const SEQ = __INDEX__;
const SHEETS = __SHEETS__;
function loadImg(src){return new Promise((ok,bad)=>{const i=new Image();i.onload=()=>ok(i);i.onerror=()=>bad(src);i.src=src;});}
// Running-game sequences: every captured frame (60 fps), before | after, same crop, same moment.
async function makePlayer(el, seq){
  const runs = Object.keys(seq.runs);
  const imgs = await Promise.all(runs.map(r => loadImg('captures/motion/' + seq.runs[r].file)));
  const [x, y, w, h] = seq.crop, n = seq.last - seq.first + 1;
  let k = Math.max(2, Math.min(6, Math.floor(560 / (w * runs.length))));
  const c = document.createElement('canvas'); el.appendChild(c);
  const ctl = document.createElement('div'); el.appendChild(ctl);
  const info = document.createElement('div'); info.className = 'cap'; el.appendChild(info);
  let i = 0, playing = true, speed = 1, acc = 0, last = null;
  function size(){ c.width = (w * runs.length + 2 * (runs.length - 1)) * k; c.height = h * k; }
  function draw(){
    const g = c.getContext('2d'); g.imageSmoothingEnabled = false;
    g.fillStyle = '#2b3038'; g.fillRect(0, 0, c.width, c.height);
    runs.forEach((r, j) => g.drawImage(imgs[j], i * w, 0, w, h, j * (w + 2) * k, 0, w * k, h * k));
    const t0 = seq.runs[runs[0]].t0;
    info.textContent = runs.join(' | ') + ' · captured frame ' + (seq.first + i) + ' (' + (i + 1) + '/' + n + '), t = ' +
      (t0 + i / 60).toFixed(3) + ' s · logical crop ' + w + 'x' + h + ' at (' + x + ',' + y + '), shown ' + k + 'x';
  }
  function tick(ts){
    if (last !== null && playing){ acc += (ts - last) / 1000 * speed * 60; while (acc >= 1){ acc -= 1; i = (i + 1) % n; } draw(); }
    last = ts; requestAnimationFrame(tick);
  }
  const b = (label, fn) => { const e = document.createElement('button'); e.textContent = label; e.onclick = () => { fn(); draw(); }; ctl.appendChild(e); return e; };
  const pp = b('pause', () => { playing = !playing; pp.textContent = playing ? 'pause' : 'play'; });
  b('◀ frame', () => { playing = false; pp.textContent = 'play'; i = (i - 1 + n) % n; });
  b('frame ▶', () => { playing = false; pp.textContent = 'play'; i = (i + 1) % n; });
  [1, 0.5, 0.25].forEach(s => b(s + '× speed', () => { speed = s; }));
  b('zoom −', () => { k = Math.max(1, k - 1); size(); }); b('zoom +', () => { k = Math.min(10, k + 1); size(); });
  size(); draw(); requestAnimationFrame(tick);
}
// Sheets at the true in-game cadence (per-frame holds), all four rows (down, left, right, up), before and after.
async function makeSheet(el, s){
  const [title, bf, bn, bh, af, an, ah, fh] = s;
  const [bi, ai] = await Promise.all([loadImg(bf), loadImg(af)]);
  const k = fh === 32 ? 5 : 8, fw = 16;
  const c = document.createElement('canvas'); c.width = (4 * fw * 2 + 3 * 2 + 12) * k; c.height = fh * 2 * k + 4 * k; el.appendChild(c);
  const st = [{img: bi, n: bn, holds: bh, i: 0, t: 0}, {img: ai, n: an, holds: ah, i: 0, t: 0}];
  let last = null;
  function draw(){
    const g = c.getContext('2d'); g.imageSmoothingEnabled = false;
    g.fillStyle = '#b9895b'; g.fillRect(0, 0, c.width, c.height);
    st.forEach((q, j) => { for (let row = 0; row < 4; row++)
      g.drawImage(q.img, q.i * fw, row * fh, fw, fh, (row * (fw + 2)) * k, (j * (fh + 4)) * k, fw * k, fh * k); });
  }
  function tick(ts){
    if (last !== null){ const dt = (ts - last) / 1000;
      st.forEach(q => { q.t += dt; let guard = 64; while (q.t >= q.holds[q.i] && guard-- > 0){ q.t -= q.holds[q.i]; q.i = (q.i + 1) % q.n; } }); draw(); }
    last = ts; requestAnimationFrame(tick);
  }
  draw(); requestAnimationFrame(tick);
}
window.addEventListener('load', () => {
  document.querySelectorAll('[data-seq]').forEach(el => { const q = SEQ.sequences.find(s => s.id === el.dataset.seq); if (q) makePlayer(el, q); });
  document.querySelectorAll('[data-sheet]').forEach(el => makeSheet(el, SHEETS[+el.dataset.sheet]));
});
"""


def img(src, cap, cls='px', width=None):
    w = ' style="width:%dpx"' % width if width else ''
    return '<div><img class="%s" src="%s"%s alt="%s"><div class="cap">%s</div></div>' % (cls, src, w, cap.replace('"', ''), cap)


def main():
    index = json.load(open(os.path.join(ROOT, 'captures', 'motion', 'index.json')))
    cad_b = open(os.path.join(ROOT, 'captures', 'before', 'cadence.txt')).read()
    cad_a = open(os.path.join(ROOT, 'captures', 'after', 'cadence.txt')).read()

    def cad_line(text, actor, seg):
        block = text.split('== ' + actor)[1].split('==')[0] if ('== ' + actor) in text else ''
        for line in block.splitlines():
            if line.strip().startswith(seg + ':'):
                return line.split(':', 2)[2].strip()
        return 'n/a'

    h = []
    a = h.append
    a('<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Puppy Companion RPG: art-quality sample (SAMPLE_READY)</title>')
    a('<style>%s</style></head><body>' % CSS)
    a('<h1>Art-quality sample: the player <code>male_light</code> and the Beagle, before and after</h1>')
    a('<div class="note warn"><b>Delegated sample review, not owner approval.</b> The coordination reviewer answers this sample '
      'as a <i>delegated sample approval</i> (spec 11 §3). The owner\'s own <b>taste sign-off</b> is a separate decision '
      '(OQ-D130). Nothing here claims that the owner approved the look. Phase B (the whole cast) waits for the answer. '
      'Standard: <a href="standard.md">standard.md</a>. Findings: <a href="findings.md">findings.md</a>.</div>')
    a('<div class="note"><b>What these pictures are (R9c 3).</b> Captured in the <b>normal running game</b> with real input '
      '(title → New Game → character → puppy → home → street; no routine parked, no UI replaced) in movie mode at '
      '<b>60 fps</b> (<code>--fixed-fps 60</code>). Every logical frame is the <b>480×270</b> base viewport (logged: window '
      '1440×810, visible 480×270, stretch viewport/expand/integer, Nearest, 2D snap on; zoom 2 in the house, 1 outdoors). '
      '“1×” = native logical frames. “3×” = a <b>1440×810 pixel-scale illustration</b> per side. “6×” = a <b>6× '
      'pixel-scale illustration</b>. Both are nearest-neighbour enlargements, <b>not window or fullscreen captures</b>. '
      'Movie mode skips the game\'s WindowFit, so a production-window capture was not possible here. Native fullscreen '
      'and window coverage is carried to the final acceptance pass. Before (left) is the T1 run on base main 9ffe1c5. '
      'After (right) is the same probe timeline on this branch: the events log is identical frame for frame, and the '
      'player\'s screen position and the camera centre are equal in every frame. <b>Emma and Mrs. Wilson stand elsewhere '
      'in the street frames</b> because the NPC-routes lane (D-190) merged into main between the two runs. That change is '
      'not part of this lane.</div>')

    a('<h2>1. Motion in the running game (60 fps, every captured frame)</h2>')
    a('<p>Each player shows the same crop, before | after, frame for frame. Look at foot contacts, the stop, turns between '
      'legs, chained steps and the idle breath and blink. ¼× speed and frame stepping help. Faster playback alone is not '
      'smoother animation.</p>')
    walk = [s for s in index['sequences'] if s['seg'].startswith('walk:')]
    stand = [s for s in index['sequences'] if s['seg'].startswith('stand:')]
    extra = [s for s in index['sequences'] if not s['seg'].startswith(('walk:', 'stand:'))]
    for title, group in (('Walking (each leg of the square, then 0.75 s of the stop)', walk), ('Standing (1.5 s: idle breath and blink)', stand)):
        a('<h3>%s</h3><div class="grid">' % title)
        for s in group:
            a('<div class="player"><b>%s</b> · %s, zoom %s<div data-seq="%s"></div></div>' % (s['seg'], s['scene'], s['zoom'][0], s['id']))
        a('</div>')
    a('<h3>Under the new dog cadence: Cooper and an untouched breed (after only)</h3>')
    a('<p>T4 changed every six-frame dog walk (all breeds, both furs, Cooper, the fallback) from 0.075 s to 0.05 s per frame, so a '
      'cycle spans two steps. T7 phase-locks the cycle to the steps. The Corgi\'s art is unchanged. Cooper has no '
      'same-moment “before”, because Emma\'s route changed on main between the runs.</p><div class="grid">')
    for s in extra:
        a('<div class="player"><b>%s</b> · %s<div data-seq="%s"></div></div>' % (s['seg'], s['scene'], s['id']))
    a('</div>')
    a('<h3>Walk timing measured from the logs (<code>tools/cadence.py</code>): the walk frame shown at each step start</h3>')
    a('<table><tr><th>actor, leg</th><th>before (T1)</th><th>after (T7)</th></tr>')
    for actor, segs in (('player', ('walk:house_down', 'walk:house_start', 'walk:out_right')), ('puppy', ('walk:house_left', 'walk:out_right'))):
        for sg in segs:
            a('<tr><td>%s %s</td><td>%s</td><td>%s</td></tr>' % (actor, sg, cad_line(cad_b, actor, sg), cad_line(cad_a, actor, sg)))
    a('<tr><td>Cooper walk:out_left</td><td>not logged in T1</td><td>%s</td></tr>' % cad_line(cad_a, 'cooper', 'walk:out_left'))
    a('</table><p class="cap">Before: outdoors the player showed the standing picture while moving (the scene-change bug, '
      'fixed in T4), and the dog\'s cycle spanned three steps. After: a contact frame lands on every step start '
      '(player 0, 4, 0, 4; dogs 0, 3, 0, 3), and Cooper alternates his legs.</p>')

    a('<h2>2. The sheets at their true in-game cadence</h2><p>Rows down, left, right, up. Top: before. Bottom: after. Holds '
      'are the game\'s (walk at the player\'s 0.15 s step).</p><div class="grid">')
    for i, s in enumerate(SHEETS):
        a('<div class="player"><b>%s</b>: before %d frames, after %d frames<div data-sheet="%d"></div></div>' % (s[0], s[2], s[5], i))
    a('</div><div class="grid">')
    for f, c in (('sample/human_walk_before_8x.png', 'player walk, before (4 frames), 8×'), ('sample/human_walk_after_8x.png', 'player walk, after (8 frames), 8×'),
                 ('sample/human_idle_before_8x.png', 'player idle, before, 8×'), ('sample/human_idle_after_8x.png', 'player idle, after (stand, breathe, stand, blink), 8×'),
                 ('sample/dog_beagle_tricolor_walk_before_8x.png', 'Beagle walk, before, 8×'), ('sample/dog_beagle_tricolor_walk_after_8x.png', 'Beagle walk, after, 8×'),
                 ('sample/dog_beagle_tricolor_idle_before_8x.png', 'Beagle idle, before, 8×'), ('sample/dog_beagle_tricolor_idle_after_8x.png', 'Beagle idle, after, 8×'),
                 ('sample/dog_beagle_lemon_walk_after_8x.png', 'Beagle lemon walk, after, 8× (one drawing with the tricolor)')):
        a(img(f, c))
    a('</div>')

    a('<h2>3. Detail at 6× (pixel-scale illustration), every facing, standing and walking</h2><div class="grid">')
    for d in index['details']:
        a(img('captures/ba/' + d['file'], '%s · captured frame %d · before | after' % (d['seg'], d['frame'])))
    a('</div>')

    a('<h2>4. Whole frames: native 480×270 logical frames, before | after</h2>')
    a('<h3>Creation screens (the T2 preview fix: before, the picture ran 8 px past the right of its frame)</h3>')
    for f, c in ((150, 'character screen'), (480, 'puppy screen (Beagle, tricolor)')):
        a(img('captures/ba/ba_full_%d_1x.png' % f, c + ' · 1× native'))
        a(img('captures/ba/ba_full_%d_3x.png' % f, c + ' · 3×: 1440×810 pixel-scale illustration per side', width=1440))
    a('<h3>The house (zoom 2)</h3>')
    for f, c in HOUSE:
        a(img('captures/ba/ba_full_%d_1x.png' % f, 'frame %d · %s · 1× native' % (f, c)))
    a(img('captures/ba/ba_full_1240_3x.png', 'frame 1240 · 3×: 1440×810 pixel-scale illustration per side', width=1440))
    a('<h3>The street (zoom 1)</h3>')
    for f, c in STREET:
        a(img('captures/ba/ba_full_%d_1x.png' % f, 'frame %d · %s · 1× native' % (f, c)))
    a(img('captures/ba/ba_full_2300_3x.png', 'frame 2300 · 3×: 1440×810 pixel-scale illustration per side', width=1440))
    a('<h3>The Corgi run (untouched art, after only)</h3><div class="grid">')
    for f in (480, 1500, 2300):
        a(img('captures/after-corgi/f%08d.png' % f, 'Corgi run, frame %d, 1× native' % f))
    a('</div>')

    a('<h2>5. What changed, and what did not</h2><ul>'
      '<li><b>Rendering:</b> the game view was not blurred (exact pixels, Nearest, integer, lossless). The creation '
      'preview clipped its picture and is now centred in its frame (D-200).</li>'
      '<li><b>Player <code>male_light</code></b> (D-202): an 8-frame walk from cyanowl\'s full cycles and its smooth side walk '
      '(was 4 frames), side views that face the way they walk (every earlier human sheet had them swapped), an idle that '
      'breathes and blinks (was a 1 px whole-body twitch every 0.5 s), a 34→32 fit at the neck and shin (was rows through '
      'the torso), and a selective darker outline with no growth (reversible, A-130). Same 16×32 frame, colours and '
      'tints.</li>'
      '<li><b>Beagle walk and idle</b> (D-203): four legs in diagonal pairs, three frames per step, a 1 px bob with ear lag, '
      'alternating paws front and back, a back view with ears, saddle and the white-tipped tail, and an idle with breath, '
      'tail beat and blink. Same 16×16 frame, markings and silhouette. Its other poses are unchanged until Phase B.</li>'
      '<li><b>Timing</b> (D-201): one walk cycle spans two steps, phase-locked to every step start, with per-frame idle holds. '
      'Mover speed and <code>step_time</code> are unchanged.</li>'
      '<li><b>Not changed:</b> every other preset, Emma, Mrs. Wilson, every other dog\'s art (the new cadence applies to '
      'them), sprite sizes and the visual direction.</li></ul>')
    a('<div class="note">Paths: before frames <code>captures/before/</code>, after frames <code>captures/after/</code> (with '
      '<code>log.jsonl.gz</code>, <code>events.txt</code>, <code>frame_check.txt</code>, <code>cadence.txt</code>), the Corgi '
      'run <code>captures/after-corgi/</code>, side by side <code>captures/ba/</code>, motion strips '
      '<code>captures/motion/</code>, sheet views <code>sample/</code>. Generator commands: <a href="standard.md">standard.md</a> '
      '§7.</div>')
    a('<script>%s</script></body></html>' % JS.replace('__INDEX__', json.dumps(index)).replace('__SHEETS__', json.dumps(SHEETS)))
    open(OUT, 'w').write('\n'.join(h))
    print('wrote', OUT)


if __name__ == '__main__':
    main()
