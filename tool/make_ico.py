"""Packs PNGs of several sizes into one Windows .ico.

Small sizes become plain bitmaps (what every part of Windows and its
resource compiler reads); 256 stays a PNG, as Windows itself does it.
Usage: make_ico.py out.ico size:png [size:png ...]
"""
import struct, sys, zlib

def rgba(path):
    data = open(path, 'rb').read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', path
    pos, idat, head = 8, b'', None
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if kind == b'IHDR': head = struct.unpack('>IIBBBBB', body)
        if kind == b'IDAT': idat += body
        pos += 12 + length
    w, h, depth, colour, _, _, interlace = head
    assert (depth, colour, interlace) == (8, 6, 0), (path, head)
    raw, stride, rows, prev = zlib.decompress(idat), w * 4, [], bytearray(w * 4)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - 4] if i >= 4 else 0
            b = prev[i]
            c = prev[i - 4] if i >= 4 else 0
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line); prev = line
    return w, h, rows

def dib(path):
    w, h, rows = rgba(path)
    out = struct.pack('<IiiHHIIiiII', 40, w, h * 2, 1, 32, 0, 0, 0, 0, 0, 0)
    for line in reversed(rows):                      # bottom row first, BGRA
        for x in range(w):
            r, g, b, a = line[x * 4:x * 4 + 4]
            out += bytes((b, g, r, a))
    pad = ((w + 31) // 32) * 4                       # the mask: all shown
    out += b'\x00' * (pad * h)
    return out

out, pairs = sys.argv[1], [p.split(':') for p in sys.argv[2:]]
images = [(int(s), open(p, 'rb').read() if int(s) >= 256 else dib(p)) for s, p in pairs]
head = struct.pack('<HHH', 0, 1, len(images))
offset, table = 6 + 16 * len(images), b''
for size, body in images:
    table += struct.pack('<BBBBHHII', size % 256, size % 256, 0, 0, 1, 32, len(body), offset)
    offset += len(body)
open(out, 'wb').write(head + table + b''.join(b for _, b in images))
