#!/usr/bin/env python3
"""Builds the classic Mac resources for the 68k version from the shared AcidSolitaire art and sounds.

Run from anywhere:  python3 mac68k/tools/make_assets.py
Writes mac68k/res/*.bin and mac68k/Assets.r (which Rez reads). Needs Pillow and ffmpeg.

Every picture is converted to the standard Macintosh 256-colour system palette, so the game can draw it
in 256 colours without any colour matching (fast on a 68040), and it still looks right in thousands or
millions of colours.
"""
import json
import os
import struct
import subprocess
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
MAC = os.path.dirname(HERE)
REPO = os.path.dirname(MAC)
WEB = os.path.join(REPO, 'web')
OUT = os.path.join(MAC, 'res')
os.makedirs(OUT, exist_ok=True)

# Board picture size (window content minus the status strip) and card sizes; must match game.h.
BOARD_W, BOARD_H = 632, 420
WIN_H = 436
BIG = (72, 100)      # Klondike and FreeCell (the original card art size)
SMALL = (56, 78)     # Spider: 10 columns have to fit in 632 pixels

SUITS = ['clubs', 'diamonds', 'hearts', 'spades']
BACKS = ['card_back', 'cardback_saturn', 'cardback_starfield', 'cardback_crab', 'cardback_pickle']
SLOTS = ['slot_green', 'slot_yellow', 'slot_empty', 'slot_recycle']
BACKGROUNDS = ['bg_galaxy', 'bg_ocean', 'bg_beach', 'bg_felt', 'bg_marbles']


# ------------------------------------------------------------------ the Macintosh system palette ('clut' 8)
def mac_palette():
    vals = [0xFF, 0xCC, 0x99, 0x66, 0x33, 0x00]
    pal = []
    for r in vals:
        for g in vals:
            for b in vals:
                pal.append((r, g, b))
    pal = pal[:215]                                   # the cube without black
    ramp = [0xEE, 0xDD, 0xBB, 0xAA, 0x88, 0x77, 0x55, 0x44, 0x22, 0x11]
    pal += [(v, 0, 0) for v in ramp] + [(0, v, 0) for v in ramp] + [(0, 0, v) for v in ramp] + [(v, v, v) for v in ramp]
    pal.append((0, 0, 0))
    assert len(pal) == 256
    return pal


PAL = mac_palette()
PAL_IMG = Image.new('P', (1, 1))
PAL_IMG.putpalette([c for rgb in PAL for c in rgb])


def to_mac(img, dither=True):
    """RGB image -> bytes of Mac palette indices."""
    q = img.convert('RGB').quantize(palette=PAL_IMG, dither=Image.Dither.FLOYDSTEINBERG if dither else Image.Dither.NONE)
    return q.tobytes()


def packbits(row):
    """Apple PackBits (what the Toolbox's UnpackBits reads)."""
    out = bytearray()
    i, n = 0, len(row)
    while i < n:
        j = i
        while j + 1 < n and row[j + 1] == row[i] and j - i < 127:
            j += 1
        if j > i:                                     # a run of 2..128 equal bytes
            out.append((257 - (j - i + 1)) & 0xFF)
            out.append(row[i])
            i = j + 1
            continue
        lit = bytearray()                             # literal bytes until the next run of 3
        while i < n and len(lit) < 128:
            if i + 2 < n and row[i] == row[i + 1] == row[i + 2]:
                break
            lit.append(row[i])
            i += 1
        out.append(len(lit) - 1)
        out += lit
    return bytes(out)


def packed_picture(pixels, w, h):
    """Header (width, height) then each row PackBits-compressed."""
    data = bytearray(struct.pack('>hh', w, h))
    for y in range(h):
        data += packbits(pixels[y * w:(y + 1) * w])
    return bytes(data)


def mask_bits(alpha_img, w, h, threshold=128, stipple=False):
    """1-bit mask, rows padded to an even number of bytes (Mac BitMap rowBytes)."""
    rb = ((w + 15) // 16) * 2
    a = alpha_img.load()
    out = bytearray(rb * h)
    for y in range(h):
        for x in range(w):
            on = a[x, y] >= threshold
            if stipple and (x + y) % 2:
                on = False
            if on:
                out[y * rb + x // 8] |= 0x80 >> (x % 8)
    return rb, bytes(out)


def load_rgba(name, folder='img'):
    return Image.open(os.path.join(WEB, folder, name + '.png')).convert('RGBA')


def flatten(img, bg=(85, 85, 85)):
    base = Image.new('RGBA', img.size, bg + (255,))
    base.alpha_composite(img)
    return base.convert('RGB')


# ------------------------------------------------------------------ card sheets
def card_sheet(size, style='def'):
    """13 x 5 cells (classic 'def' or simple 'smp' faces): rows 0-3 are clubs, diamonds, hearts, spades (Ace..King); row 4 is the five backs
    then the four empty-pile pictures. Returns (packed picture, mask bytes, mask rowBytes)."""
    cw, ch = size
    W, H = cw * 13, ch * 5
    sheet = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    stipple = Image.new('L', (W, H), 0)               # cells whose mask is thinned (see-through look)
    def put(img, col, row, thin=False):
        cell = img.resize((cw, ch), Image.LANCZOS)
        sheet.alpha_composite(cell, (col * cw, row * ch))
        if thin:
            stipple.paste(255, (col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))
    for r, suit in enumerate(SUITS):
        for rank in range(1, 14):
            put(load_rgba(f'{style}_{suit}{rank}'), rank - 1, r)
    for i, b in enumerate(BACKS):
        put(load_rgba(b), i, 4)
    for i, s in enumerate(SLOTS):
        put(load_rgba(s), 5 + i, 4, thin=(s == 'slot_empty'))
    pixels = to_mac(flatten(sheet))
    alpha = sheet.getchannel('A')
    rb, bits = mask_bits(alpha, W, H)
    # thin out the "empty column" outline so the background shows through it
    st = stipple.load()
    bits = bytearray(bits)
    for y in range(H):
        for x in range(W):
            if st[x, y] and (x + y) % 2:
                bits[y * rb + x // 8] &= ~(0x80 >> (x % 8)) & 0xFF
    return packed_picture(pixels, W, H), bytes(bits), rb, (W, H)


# ------------------------------------------------------------------ backgrounds
def cover(img, w, h):
    s = max(w / img.width, h / img.height)
    im = img.resize((max(w, round(img.width * s)), max(h, round(img.height * s))), Image.LANCZOS)
    x = (im.width - w) // 2
    y = (im.height - h) // 2
    return im.crop((x, y, x + w, y + h))


def background(name, w, h):
    img = cover(Image.open(os.path.join(WEB, 'img', name + '.png')).convert('RGB'), w, h)
    return packed_picture(to_mac(img), w, h)


# ------------------------------------------------------------------ icons
def icons():
    big = Image.open(os.path.join(REPO, 'ios-mac/AcidSolitaire/Assets.xcassets/AppIcon.appiconset/mac_32@1x.png')).convert('RGBA')
    small = Image.open(os.path.join(REPO, 'ios-mac/AcidSolitaire/Assets.xcassets/AppIcon.appiconset/mac_16@1x.png')).convert('RGBA')
    res = {}
    for name, img, n in (('icl8', big, 32), ('ics8', small, 16)):
        img = img.resize((n, n), Image.LANCZOS)
        res[name] = to_mac(flatten(img, (255, 255, 255)), dither=False)
        a = img.getchannel('A')
        _, m = mask_bits(a, n, n, threshold=96)
        # 1-bit icon: dark pixels black
        lum = flatten(img, (255, 255, 255)).convert('L').load()
        icon = bytearray(len(m))
        rb = n // 8
        for y in range(n):
            for x in range(n):
                if a.getpixel((x, y)) >= 96 and lum[x, y] < 160:
                    icon[y * rb + x // 8] |= 0x80 >> (x % 8)
        res['ICN#' if n == 32 else 'ics#'] = bytes(icon) + m
    return res


# ------------------------------------------------------------------ sounds
SOUNDS = [  # resource id, file (same names and meaning as the other versions)
    (128, 'tapplinktrimmed'),                   # tick: touching a card
    (129, 'tapplinklow'),                       # draw: lift / deal
    (130, 'tapplinkechoattenuated'),            # land
    (131, 'homeplinkecho16bit44khztrimmed'),    # foundation
    (132, 'reversetapplinkecho'),               # hint
    (133, 'tapreverseechorecycle_tuned'),       # recycle
    (134, 'startriff_tuned'),                   # new game
    (135, 'winsong2_tuned'),                    # win
    (136, 'losesongquicktweaked_tuned'),        # no moves left
]
RATE = 22050


def snd_resource(path):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', str(RATE), '-f', 'u8', '-'],
                         check=True, capture_output=True).stdout
    # format 1 'snd ': one sampled-sound synth, one bufferCmd pointing at a standard sound header
    hdr = struct.pack('>hhhLh', 1, 1, 5, 0x80, 1)
    cmd = struct.pack('>HhL', 0x8051, 0, 20)
    sh = struct.pack('>LLLLLBB', 0, len(raw), RATE << 16, 0, 0, 0, 60)
    return hdr + cmd + sh + raw


# ------------------------------------------------------------------ text
def mac_text(s):
    return s.replace('\u2026', '...').encode('mac_roman', errors='replace')


# The shared help text describes the phone/desktop toolbar; the Mac version uses menus instead.
MAC_HELP = {
    "Tap a card to send it to the best place it can go, or drag it wherever you like. You can drag a whole run of cards by its first card.":
        "Click a card to send it to the best place it can go, or drag it wherever you like. You can drag a whole run of cards by its first card. (Turn clicking off under Options > Click to Move.)",
    "New Game (+) deals a fresh game. Restart (green arrow) starts the same deal over from the beginning. Both ask first if you're in the middle of a game.":
        "File > New Game (Command-N) deals a fresh game. File > Restart Game (Command-R) starts the same deal over from the beginning. Both ask first if you're in the middle of a game.",
    "Undo (red arrow) takes back your last move; Redo (orange arrow) puts it back.":
        "Edit > Undo (Command-Z) takes back your last move; Edit > Redo (Command-Y) puts it back.",
    "Sparkle Hint shows a useful move. Card Finder flashes any card you pick, even one that's face down.":
        "Game > Hint (Command-H) outlines a useful move. Game > Find Card (Command-F) flashes any card you name, even one that's face down.",
    "Every deal has a number, so you can replay or share a game under Settings \u203a Select Game.":
        "Every deal has a number (shown at the bottom left), so you can replay or share a game with File > Play Game Number (Command-G). The same number deals the same cards on every version.",
}


def help_text():
    blocks = json.load(open(os.path.join(REPO, 'help.json')))
    lines = []
    for b in blocks:
        if 'h' in b:
            if lines:
                lines.append('')
            lines.append(b['h'].upper())
            continue
        t = b.get('p') or b.get('li')
        t = MAC_HELP.get(t, t)
        t = (t.replace('Settings \u203a ', 'Options > ').replace('\u203a', '>')
              .replace('Tap the deck', 'Click the deck').replace('tap its empty spot', 'click its empty spot'))
        lines.append(t if 'p' in b else '\u2022 ' + t)
    lines += ['', 'MORE', '\u2022 Game > AcidSolitaire, AcidFreecell or AcidSpider (Command-1, 2, 3) switches games; each keeps its own game in progress.',
              '\u2022 Options sets the card back, the background, sounds, card animation and the automatic moves to the top stacks.',
              '\u2022 File > Statistics (Command-I) shows your record for the current game.']
    return mac_text('\r'.join(lines) + '\r')


def facts_strlist():
    facts = json.load(open(os.path.join(REPO, 'facts.json')))
    out = bytearray(struct.pack('>h', len(facts)))
    for f in facts:
        s = mac_text(f"{f['c']} Fact: {f['t']}")[:255]
        out.append(len(s))
        out += s
    return bytes(out)


# ------------------------------------------------------------------ write everything
def write(name, data):
    with open(os.path.join(OUT, name), 'wb') as fh:
        fh.write(data)


def rez_string(b):
    out = []
    for ch in b:
        if ch == 0x22: out.append('\\"')
        elif ch == 0x5C: out.append('\\\\')
        elif 32 <= ch < 127: out.append(chr(ch))
        else: out.append('\\0x%02X' % ch)
    return '"' + ''.join(out) + '"'


def rez_hex(b):
    return '$"' + b.hex().upper() + '"'


def main():
    # Assets.r.in: CMake fills in @ASSET_DIR@ (Rez reads $$read files relative to where it runs).
    lines = ['/* Generated by tools/make_assets.py - do not edit. */',
             '#include "Multiverse.r"', '',
             "type 'CSHT' { hex string; };", "type 'CMSK' { hex string; };", "type 'BGND' { hex string; };",
             "type 'snd ' { hex string; };", "type 'TEXT' { string; };", '']
    def res(rtype, rid, fname, data, name=None, purge=True):
        write(fname, data)
        attrs = (f', "{name}"' if name else '') + (', purgeable' if purge else '')
        lines.append(f"resource '{rtype}' ({rid}{attrs}) {{ $$read(\"@ASSET_DIR@/res/{fname}\") }};")

    # 128/129: classic faces (72x100, Spider 56x78); 130/131: simple faces.
    for rid, size, style in ((128, BIG, 'def'), (129, SMALL, 'def'), (130, BIG, 'smp'), (131, SMALL, 'smp')):
        pic, bits, rb, (w, h) = card_sheet(size, style)
        tag = f'{size[0]}' + ('' if style == 'def' else '_simple')
        res('CSHT', rid, f'cards_{tag}.bin', pic)
        res('CMSK', rid, f'mask_{tag}.bin', struct.pack('>hhh', w, h, rb) + bits)
    for i, bg in enumerate(BACKGROUNDS):
        res('BGND', 128 + i, f'{bg}.bin', background(bg, BOARD_W, BOARD_H))
    res('BGND', 140, 'bg_win.bin', background('bg_starfield', BOARD_W, WIN_H))
    for rid, f in SOUNDS:
        res('snd ', rid, f'snd_{rid}.bin', snd_resource(os.path.join(WEB, 'snd', f + '.mp3')), purge=False)
    res('TEXT', 128, 'help.bin', help_text(), 'How to Play')
    # The 500 facts, as a string list for GetIndString.
    facts = json.load(open(os.path.join(REPO, 'facts.json')))
    lines.append("resource 'STR#' (128, \"Facts\", purgeable) { {")
    for f in facts:
        lines.append('    ' + rez_string(mac_text(f"{f['c']} Fact: {f['t']}")[:255]) + ';')
    lines.append('} };')
    ic = icons()
    lines.append(f"resource 'ICN#' (128) {{ {{ {rez_hex(ic['ICN#'][:128])}, {rez_hex(ic['ICN#'][128:])} }} }};")
    lines.append(f"resource 'ics#' (128) {{ {{ {rez_hex(ic['ics#'][:32])}, {rez_hex(ic['ics#'][32:])} }} }};")
    lines.append(f"resource 'icl8' (128) {{ {rez_hex(ic['icl8'])} }};")
    lines.append(f"resource 'ics8' (128) {{ {rez_hex(ic['ics8'])} }};")
    with open(os.path.join(MAC, 'Assets.r.in'), 'w') as fh:
        fh.write('\n'.join(lines) + '\n')
    for old in ('facts.bin', 'icon_ICNm.bin', 'icon_icl8.bin', 'icon_ics8.bin', 'icon_icsm.bin'):
        if os.path.exists(os.path.join(OUT, old)):
            os.remove(os.path.join(OUT, old))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print(f'wrote {len(os.listdir(OUT))} files, {total // 1024} KB')


if __name__ == '__main__':
    main()
