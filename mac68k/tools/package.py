#!/usr/bin/env python3
"""Packages the Retro68 build for a classic Mac.

    python3 mac68k/tools/package.py mac68k/build/AcidSolitaire.bin mac68k/dist

Writes, in the output folder:
  AcidSolitaire.bin  MacBinary with the Finder "has bundle" flag set, so the app shows its own icon
                     (open it with StuffIt Expander, or copy it across with a MacBinary-aware tool)
  AcidSolitaire.dsk  an 8 MB HFS disk image holding the app, for Basilisk II, Mini vMac, or for
                     writing to a disk/card (needs hfsutils: hformat, hcopy, hattrib)
"""
import os
import shutil
import struct
import subprocess
import sys


def crc16_xmodem(data):
    crc = 0
    for b in data:
        crc ^= b << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) if crc & 0x8000 else (crc << 1)
            crc &= 0xFFFF
    return crc


def set_bundle_bit(src, dst):
    d = bytearray(open(src, 'rb').read())
    assert d[0] == 0 and d[74] == 0, 'not a MacBinary file'
    d[73] |= 0x20                      # kHasBundle (high byte of the Finder flags)
    d[73] &= ~0x01 & 0xFF              # clear kIsOnDesk
    d[122], d[123] = 129, 129          # MacBinary II
    struct.pack_into('>H', d, 124, crc16_xmodem(bytes(d[:124])))
    open(dst, 'wb').write(d)


def make_disk(binfile, dsk, volume='AcidSolitaire'):
    with open(dsk, 'wb') as fh:
        fh.truncate(8 * 1024 * 1024)
    subprocess.run(['hformat', '-l', volume, dsk], check=True, capture_output=True)
    subprocess.run(['hcopy', '-m', binfile, ':AcidSolitaire'], check=True)
    subprocess.run(['hattrib', '-t', 'APPL', '-c', 'ACDS', ':AcidSolitaire'], check=True)
    subprocess.run(['humount'], check=False, capture_output=True)


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    binfile = os.path.join(out, 'AcidSolitaire.bin')
    set_bundle_bit(src, binfile)
    if shutil.which('hformat'):
        make_disk(binfile, os.path.join(out, 'AcidSolitaire.dsk'))
    print('packaged into', out)


if __name__ == '__main__':
    main()
