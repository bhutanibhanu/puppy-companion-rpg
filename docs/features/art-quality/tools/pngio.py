"""Minimal RGBA PNG read/write (8-bit, non-interlaced; colour types 0, 2, 3, 4, 6). Scratch tool, outside the repo."""
import struct
import zlib


def read(path):
    data = open(path, 'rb').read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', path
    pos = 8
    idat = b''
    plte = None
    trns = None
    while pos < len(data):
        n = struct.unpack('>I', data[pos:pos + 4])[0]
        t = data[pos + 4:pos + 8]
        c = data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if t == b'IHDR':
            w, h, bd, ct, _, _, il = struct.unpack('>IIBBBBB', c)
        elif t == b'PLTE':
            plte = c
        elif t == b'tRNS':
            trns = c
        elif t == b'IDAT':
            idat += c
    assert bd in (1, 2, 4, 8) and il == 0 and (bd == 8 or ct == 3), (path, bd, il)
    ch = {2: 3, 6: 4, 3: 1, 0: 1, 4: 2}[ct]
    raw = zlib.decompress(idat)
    stride = (w * ch * bd + 7) // 8
    fch = max(1, ch * bd // 8)
    out = []
    prev = bytearray(stride)
    i = 0
    for y in range(h):
        f = raw[i]
        i += 1
        line = bytearray(raw[i:i + stride])
        i += stride
        for x in range(stride):
            a = line[x - fch] if x >= fch else 0
            b = prev[x]
            cc = prev[x - fch] if x >= fch else 0
            if f == 1:
                line[x] = (line[x] + a) & 255
            elif f == 2:
                line[x] = (line[x] + b) & 255
            elif f == 3:
                line[x] = (line[x] + ((a + b) >> 1)) & 255
            elif f == 4:
                p = a + b - cc
                pa = abs(p - a)
                pb = abs(p - b)
                pc = abs(p - cc)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else (b if pb <= pc else cc))) & 255
        prev = line
        row = []
        for x in range(w):
            if ct == 6:
                row.append(tuple(line[x * 4:x * 4 + 4]))
            elif ct == 2:
                row.append(tuple(line[x * 3:x * 3 + 3]) + (255,))
            elif ct == 0:
                v = line[x]
                row.append((v, v, v, 255))
            elif ct == 4:
                v = line[x * 2]
                row.append((v, v, v, line[x * 2 + 1]))
            else:
                if bd == 8:
                    k = line[x]
                else:
                    per = 8 // bd
                    k = (line[x // per] >> (8 - bd * (x % per + 1))) & ((1 << bd) - 1)
                r, g, b2 = plte[k * 3:k * 3 + 3]
                al = trns[k] if trns and k < len(trns) else 255
                row.append((r, g, b2, al))
        out.append(row)
    return out


def write(path, px):
    raw = b''.join(b'\x00' + bytes(v for p in row for v in p) for row in px)

    def chunk(t, c):
        return struct.pack('>I', len(c)) + t + c + struct.pack('>I', zlib.crc32(t + c) & 0xffffffff)

    h = len(px)
    w = len(px[0])
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                           + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def blank(w, h, c=(0, 0, 0, 0)):
    return [[c] * w for _ in range(h)]


def scale(px, k, grid=0, gridc=(255, 0, 255, 255)):
    h = len(px)
    w = len(px[0])
    out = []
    for y in range(h * k):
        row = []
        for x in range(w * k):
            on_grid = grid and ((x // k) % grid == 0 and x % k == 0 or (y // k) % grid == 0 and y % k == 0)
            row.append(gridc if on_grid else px[y // k][x // k])
        out.append(row)
    return out


def flatten(px, bg=(200, 200, 200)):
    out = []
    for row in px:
        r2 = []
        for p in row:
            a = p[3]
            r2.append((int(p[0] * a / 255 + bg[0] * (255 - a) / 255), int(p[1] * a / 255 + bg[1] * (255 - a) / 255),
                       int(p[2] * a / 255 + bg[2] * (255 - a) / 255), 255))
        out.append(r2)
    return out


def paste(dst, src, ox, oy):
    for y, row in enumerate(src):
        for x, p in enumerate(row):
            if 0 <= oy + y < len(dst) and 0 <= ox + x < len(dst[0]) and p[3] > 0:
                dst[oy + y][ox + x] = p


def crop(px, x, y, w, h):
    return [row[x:x + w] for row in px[y:y + h]]
