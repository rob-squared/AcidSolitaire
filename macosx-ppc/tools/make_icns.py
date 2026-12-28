#!/usr/bin/env python3
"""Writes Resources/AcidSolitaire.icns from the iPhone/Mac app icon, using the icon types Mac OS X 10.4
and 10.5 understand (16, 32, 48 and 128 pixel RLE images with 8-bit masks). Needs Pillow."""
import os
import struct
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, 'ios-mac/AcidSolitaire/Assets.xcassets/AppIcon.appiconset/icon_1024.png')
OUT = os.path.join(os.path.dirname(HERE), 'Resources', 'AcidSolitaire.icns')


def rle(channel):
    """Apple's icns RLE for one colour channel."""
    out = bytearray()
    i, n = 0, len(channel)
    while i < n:
        run = 1
        while i + run < n and run < 130 and channel[i + run] == channel[i]:
            run += 1
        if run >= 3:
            out += bytes([0x80 + run - 3, channel[i]])
            i += run
            continue
        start = i
        while i < n and i - start < 128:
            if i + 2 < n and channel[i] == channel[i + 1] == channel[i + 2]:
                break
            i += 1
        out.append(i - start - 1)
        out += channel[start:i]
    return bytes(out)


def main():
    base = Image.open(SRC).convert('RGBA')
    chunks = []
    for size, img_type, mask_type in ((16, b'is32', b's8mk'), (32, b'il32', b'l8mk'), (48, b'ih32', b'h8mk'), (128, b'it32', b't8mk')):
        im = base.resize((size, size), Image.LANCZOS)
        r, g, b, a = im.split()
        data = b''.join(rle(c.tobytes()) for c in (r, g, b))
        if img_type == b'it32':
            data = b'\0\0\0\0' + data
        chunks.append(img_type + struct.pack('>I', len(data) + 8) + data)
        chunks.append(mask_type + struct.pack('>I', size * size + 8) + a.tobytes())
    body = b''.join(chunks)
    with open(OUT, 'wb') as fh:
        fh.write(b'icns' + struct.pack('>I', len(body) + 8) + body)
    print('wrote', OUT)


if __name__ == '__main__':
    main()
