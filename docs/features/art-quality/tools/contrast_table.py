"""contrast_table.py <repo_root> [sheet ...]: edge-pixel contrast of actor sheets against the game's walkable surfaces.

An ENGINEERING AID (R9c condition 1), not an aesthetic rule: for every opaque pixel on the outer edge of each frame (a
4-neighbour is transparent or off the frame), the WCAG contrast ratio against each surface colour; prints the median and
the share of edge pixels under 1.5:1. Surface colours are the dominant colours sampled from the movie frames of the
before capture (the logical 480x270 frames, so exact tile pixels): see SURFACES. With no sheet arguments it runs the whole
cast (player presets composited with their default colours, Emma, Mrs. Wilson, every dog sheet's walk and idle).
Pure Python; pngio.py and compose helpers next to it."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio

SURFACES = {
    'honey wood': (185, 137, 91), 'honey wood dark': (168, 124, 82), 'rug': (75, 166, 106),
    'grass': (148, 188, 87), 'sidewalk': (234, 213, 172), 'path': (174, 140, 105), 'road': (166, 163, 157),
}
PRESET_COLOURS = {'male_light': ('3b6ea5', '3a3a48'), 'male_dark': ('4f8a4b', '5a4636'),
                  'female_light': ('c0504d', '3a3a48'), 'female_dark': ('e0b040', '3b6ea5')}


def lum(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(c[0]) + 0.7152 * ch(c[1]) + 0.0722 * ch(c[2])


def contrast(a, b):
    la, lb = sorted([lum(a), lum(b)], reverse=True)
    return (la + 0.05) / (lb + 0.05)


def edges(px, fw, fh):
    out = []
    H, W = len(px), len(px[0])
    for y in range(H):
        for x in range(W):
            if px[y][x][3] < 128:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if nx // fw != x // fw or ny // fh != y // fh or not (0 <= nx < W and 0 <= ny < H) or px[ny][nx][3] < 128:
                    out.append(px[y][x][:3])
                    break
    return out


def compose(repo, preset, pose, top, bot):
    def hx(h):
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    tints = {'top': hx(top), 'bottom': hx(bot)}
    base = None
    for layer in ['body', 'bottom', 'shoes', 'top', 'hair']:
        px = pngio.read(os.path.join(repo, f'assets/characters/player_{preset}_{layer}_{pose}.png'))
        if base is None:
            base = pngio.blank(len(px[0]), len(px))
        t = tints.get(layer)
        for y, row in enumerate(px):
            for x, p in enumerate(row):
                if p[3] == 0:
                    continue
                c = tuple(p[i] * t[i] // 255 for i in range(3)) if t else p[:3]
                base[y][x] = c + (255,)
    return base


def report(name, px, fw, fh):
    e = edges(px, fw, fh)
    cells = []
    for sname, s in SURFACES.items():
        cs = sorted(contrast(c, s) for c in e)
        low = sum(1 for c in cs if c < 1.5) * 100 / len(cs)
        cells.append(f'{cs[len(cs) // 2]:.2f} / {low:.0f}%')
    print(f'| {name} | ' + ' | '.join(cells) + ' |')


def main():
    repo = sys.argv[1]
    print('| sheet | ' + ' | '.join(SURFACES) + ' |')
    print('|---|' + '---|' * len(SURFACES))
    if len(sys.argv) > 2:
        for path in sys.argv[2:]:
            fh = 32 if '/characters/' in path else 16
            report(os.path.basename(path), pngio.read(path), 16, fh)
        return
    for preset, (top, bot) in PRESET_COLOURS.items():
        for pose in ('walk', 'idle'):
            report(f'player {preset} {pose}', compose(repo, preset, pose, top, bot), 16, 32)
    for npc in ('emma', 'mrs_wilson'):
        for pose in ('walk', 'idle'):
            report(f'{npc} {pose}', pngio.read(os.path.join(repo, f'assets/characters/npc_{npc}_{pose}.png')), 16, 32)
    for fur in ('retriever_golden', 'retriever_cream', 'corgi_red', 'corgi_tricolor', 'beagle_tricolor', 'beagle_lemon', 'npc_cooper'):
        for pose in ('walk', 'idle'):
            report(f'{fur} {pose}', pngio.read(os.path.join(repo, f'assets/dogs/{fur}_{pose}.png')), 16, 16)


if __name__ == '__main__':
    main()
