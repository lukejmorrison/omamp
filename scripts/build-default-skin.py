#!/usr/bin/env python3
"""Generate omAmp Classic (assets/omamp-classic.wsz): an original MIT-licensed Winamp 2.x skin.

Every pixel in every sheet (.bmp, .cur, .txt) is drawn procedurally from scratch in this script.
Run: python3 scripts/build-default-skin.py [output.wsz]
"""
import io, os, pathlib, struct, sys, zipfile
from PIL import Image, ImageDraw

# Palette: brushed charcoal-slate aluminum, champagne-gold trim, phosphor-emerald LCD
BG_DARK = (24, 27, 38)
BG_MID = (36, 40, 56)
BG_HI = (56, 62, 84)
RIM_HI = (104, 112, 138)
RIM_LO = (11, 13, 19)
LCD_BG = (8, 11, 16)
LCD_DOT = (16, 22, 30)
GREEN = (36, 232, 106)
GREEN_DIM = (20, 74, 42)
GOLD_HI = (242, 214, 132)
GOLD_MID = (204, 164, 72)
GOLD_LO = (112, 84, 30)
KEY_FACE = (182, 188, 202)
KEY_HI = (232, 236, 244)
KEY_LO = (82, 88, 106)
KEY_DOWN = (138, 144, 160)
KEY_INK = (26, 30, 42)
KEY_INK_DOWN = (14, 16, 24)
BAR_DARK = (20, 23, 33)
BAR_MID = (32, 36, 52)
LED_OFF = (22, 46, 34)
LED_ON = (46, 244, 116)

# 5x6 bitmap pixel font (original clean pixel grid)
FONT5 = {
    "A": ["01110", "10001", "11111", "10001", "10001", "00000"],
    "B": ["11110", "10001", "11110", "10001", "11110", "00000"],
    "C": ["01111", "10000", "10000", "10000", "01111", "00000"],
    "D": ["11110", "10001", "10001", "10001", "11110", "00000"],
    "E": ["11111", "10000", "11110", "10000", "11111", "00000"],
    "F": ["11111", "10000", "11110", "10000", "10000", "00000"],
    "G": ["01111", "10000", "10111", "10001", "01110", "00000"],
    "H": ["10001", "10001", "11111", "10001", "10001", "00000"],
    "I": ["01110", "00100", "00100", "00100", "01110", "00000"],
    "J": ["00111", "00010", "00010", "10010", "01100", "00000"],
    "K": ["10001", "10010", "11100", "10010", "10001", "00000"],
    "L": ["10000", "10000", "10000", "10000", "11111", "00000"],
    "M": ["10001", "11011", "10101", "10001", "10001", "00000"],
    "N": ["10001", "11001", "10101", "10011", "10001", "00000"],
    "O": ["01110", "10001", "10001", "10001", "01110", "00000"],
    "P": ["11110", "10001", "11110", "10000", "10000", "00000"],
    "Q": ["01110", "10001", "10101", "10010", "01101", "00000"],
    "R": ["11110", "10001", "11110", "10010", "10001", "00000"],
    "S": ["01111", "10000", "01110", "00001", "11110", "00000"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00000"],
    "U": ["10001", "10001", "10001", "10001", "01110", "00000"],
    "V": ["10001", "10001", "10001", "01010", "00100", "00000"],
    "W": ["10001", "10001", "10101", "11011", "10001", "00000"],
    "X": ["10001", "01010", "00100", "01010", "10001", "00000"],
    "Y": ["10001", "01010", "00100", "00100", "00100", "00000"],
    "Z": ["11111", "00010", "00100", "01000", "11111", "00000"],
    '"': ["01010", "01010", "00000", "00000", "00000", "00000"],
    "@": ["01110", "10111", "10101", "10000", "01110", "00000"],
    "0": ["01110", "10011", "10101", "11001", "01110", "00000"],
    "1": ["00100", "01100", "00100", "00100", "01110", "00000"],
    "2": ["01110", "10001", "00110", "01000", "11111", "00000"],
    "3": ["11110", "00001", "01110", "00001", "11110", "00000"],
    "4": ["10010", "10010", "11111", "00010", "00010", "00000"],
    "5": ["11111", "10000", "11110", "00001", "11110", "00000"],
    "6": ["01110", "10000", "11110", "10001", "01110", "00000"],
    "7": ["11111", "00010", "00100", "01000", "01000", "00000"],
    "8": ["01110", "10001", "01110", "10001", "01110", "00000"],
    "9": ["01110", "10001", "01111", "00001", "01110", "00000"],
    ".": ["00000", "00000", "00000", "00000", "00100", "00000"],
    ":": ["00000", "00100", "00000", "00100", "00000", "00000"],
    "(": ["00010", "00100", "00100", "00100", "00010", "00000"],
    ")": ["01000", "00100", "00100", "00100", "01000", "00000"],
    "-": ["00000", "00000", "01110", "00000", "00000", "00000"],
    "'": ["00100", "00100", "00000", "00000", "00000", "00000"],
    "!": ["00100", "00100", "00100", "00000", "00100", "00000"],
    "_": ["00000", "00000", "00000", "00000", "11111", "00000"],
    "+": ["00000", "00100", "01110", "00100", "00000", "00000"],
    "\\": ["10000", "01000", "00100", "00010", "00001", "00000"],
    "/": ["00001", "00010", "00100", "01000", "10000", "00000"],
    "[": ["01110", "01000", "01000", "01000", "01110", "00000"],
    "]": ["01110", "00010", "00010", "00010", "01110", "00000"],
    "^": ["00100", "01010", "00000", "00000", "00000", "00000"],
    "&": ["01100", "10010", "01101", "10010", "01101", "00000"],
    "%": ["10001", "00010", "00100", "01000", "10001", "00000"],
    ",": ["00000", "00000", "00000", "00100", "01000", "00000"],
    "=": ["00000", "11111", "00000", "11111", "00000", "00000"],
    "$": ["01110", "10100", "01110", "00101", "01110", "00000"],
    "#": ["01010", "11111", "01010", "11111", "01010", "00000"],
    " ": ["00000", "00000", "00000", "00000", "00000", "00000"],
    "?": ["01110", "10001", "00110", "00000", "00100", "00000"],
    "*": ["00000", "10101", "01110", "10101", "00000", "00000"],
}


def mix(a, b, k):
    return tuple(max(0, min(255, round(x + (y - x) * k))) for x, y in zip(a, b))


def ramp_color(t):
    """0.0 = emerald green, 0.5 = lime-yellow, 0.78 = warm amber, 1.0 = crimson red."""
    stops = [(0.0, (24, 214, 92)), (0.48, (148, 228, 44)), (0.76, (244, 174, 28)), (1.0, (226, 48, 38))]
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return mix(c0, c1, (t - t0) / max(1e-6, t1 - t0))
    return stops[-1][1]


def brushed(w, h, base=BG_MID, hi=BG_HI, lo=BG_DARK):
    im = Image.new("RGB", (w, h), base)
    p = im.load()
    for y in range(h):
        # Subtle horizontal brushed metal texture, calm enough for clean 9-slice & tile repeats
        row_c = mix(base, hi, 0.14) if y % 2 == 0 else mix(base, lo, 0.14)
        for x in range(w):
            v = ((x * 11 + y * 5) % 17) == 0
            p[x, y] = mix(row_c, hi, 0.08) if v else row_c
    return im


def bevel(im, x0, y0, x1, y1, hi=RIM_HI, lo=RIM_LO, fill=None):
    d = ImageDraw.Draw(im)
    if fill is not None:
        d.rectangle((x0, y0, x1, y1), fill=fill)
    d.line((x0, y0, x1, y0), fill=hi)
    d.line((x0, y0, x0, y1), fill=hi)
    d.line((x0, y1, x1, y1), fill=lo)
    d.line((x1, y0, x1, y1), fill=lo)
    im.putpixel((x1, y0), mix(hi, lo, 0.5))
    im.putpixel((x0, y1), mix(hi, lo, 0.5))


def sunk(im, x0, y0, x1, y1, fill=LCD_BG, hi=RIM_HI, lo=RIM_LO):
    bevel(im, x0, y0, x1, y1, hi=lo, lo=hi, fill=fill)


# Crisp 3x5 micro-font for tight labels (KBPS, KHZ, STEREO, SHUFFLE, REP, EQ bands)
FONT3 = {
    "A": ["010", "101", "111", "101", "101"],
    "B": ["110", "101", "110", "101", "110"],
    "C": ["011", "100", "100", "100", "011"],
    "D": ["110", "101", "101", "101", "110"],
    "E": ["111", "100", "110", "100", "111"],
    "F": ["111", "100", "110", "100", "100"],
    "G": ["011", "100", "101", "101", "011"],
    "H": ["101", "101", "111", "101", "101"],
    "I": ["111", "010", "010", "010", "111"],
    "K": ["101", "101", "110", "101", "101"],
    "L": ["100", "100", "100", "100", "111"],
    "M": ["101", "111", "111", "101", "101"],
    "N": ["111", "101", "101", "101", "101"],
    "O": ["010", "101", "101", "101", "010"],
    "P": ["110", "101", "110", "100", "100"],
    "Q": ["010", "101", "101", "111", "001"],
    "R": ["110", "101", "110", "101", "101"],
    "S": ["011", "100", "010", "001", "110"],
    "T": ["111", "010", "010", "010", "010"],
    "U": ["101", "101", "101", "101", "111"],
    "V": ["101", "101", "101", "101", "010"],
    "W": ["101", "101", "111", "111", "101"],
    "X": ["101", "101", "010", "101", "101"],
    "Y": ["101", "101", "010", "010", "010"],
    "Z": ["111", "001", "010", "100", "111"],
    "0": ["111", "101", "101", "101", "111"],
    "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"],
    "3": ["111", "001", "111", "001", "111"],
    "4": ["101", "101", "111", "001", "001"],
    "5": ["111", "100", "111", "001", "111"],
    "6": ["111", "100", "111", "101", "111"],
    "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
    "+": ["000", "010", "111", "010", "000"],
    "-": ["000", "000", "111", "000", "000"],
    " ": ["000", "000", "000", "000", "000"],
}


def draw_text3(im, x, y, text, color, step=4):
    for i, ch in enumerate(text.upper()):
        g = FONT3.get(ch, FONT3[" "])
        for ry, row in enumerate(g):
            for rx, bit in enumerate(row):
                if bit == "1" and 0 <= x + i * step + rx < im.width and 0 <= y + ry < im.height:
                    im.putpixel((x + i * step + rx, y + ry), color)


def draw_text5(im, x, y, text, color, step=5):
    for i, ch in enumerate(text.upper()):
        g = FONT5.get(ch, FONT5[" "])
        for ry, row in enumerate(g):
            for rx, bit in enumerate(row):
                if bit == "1" and 0 <= x + i * step + rx < im.width and 0 <= y + ry < im.height:
                    im.putpixel((x + i * step + rx, y + ry), color)


def key_cap(im, x, y, w, h, down=False, face=None, ink=None, led=None, label=None):
    f = (KEY_DOWN if down else KEY_FACE) if face is None else face
    hi = KEY_LO if down else KEY_HI
    lo = KEY_HI if down else KEY_LO
    d = ImageDraw.Draw(im)
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=RIM_LO)
    bevel(im, x, y, x + w - 1, y + h - 1, hi=hi, lo=lo, fill=f)
    if w > 4 and h > 4:
        # Subtle inner metallic sheen
        inner_hi = mix(f, hi, 0.25)
        inner_lo = mix(f, lo, 0.25)
        d.line((x + 1, y + 1, x + w - 2, y + 1), fill=inner_hi)
        d.line((x + 1, y + h - 2, x + w - 2, y + h - 2), fill=inner_lo)
    off = 1 if down else 0
    if led is not None:
        lx, ly = x + 3 + off, y + (h - 2) // 2 + off
        d.rectangle((lx - 1, ly - 1, lx + 3, ly + 2), fill=RIM_LO)
        d.rectangle((lx, ly, lx + 2, ly + 1), fill=led)
    if label:
        c = (KEY_INK_DOWN if down else KEY_INK) if ink is None else ink
        tw = len(label) * 4 - 1
        pad_left = 8 if led is not None else 2
        tx = x + pad_left + max(0, (w - pad_left - 2 - tw) // 2) + off
        ty = y + (h - 5) // 2 + off
        draw_text3(im, tx, ty, label, c, step=4)


def make_main():
    im = brushed(275, 116)
    bevel(im, 0, 14, 274, 115, hi=RIM_HI, lo=RIM_LO)
    # Recessed dark metal sub-bezel
    sunk(im, 9, 21, 98, 65, fill=LCD_BG)
    # Subtle grid dots inside visualizer LCD
    for y in range(43, 60, 2):
        for x in range(24, 96, 2):
            im.putpixel((x, y), LCD_DOT)
    # Song title marquee LCD
    sunk(im, 108, 22, 267, 36, fill=LCD_BG)
    # Bitrate + sample rate wells + unit labels
    sunk(im, 108, 40, 127, 51, fill=LCD_BG)
    draw_text3(im, 130, 43, "KBPS", (176, 184, 206))
    sunk(im, 153, 40, 167, 51, fill=LCD_BG)
    draw_text3(im, 170, 43, "KHZ", (176, 184, 206))
    # Stereo/Mono recessed indicator area
    sunk(im, 211, 40, 268, 53, fill=BAR_DARK)
    # Volume & balance recessed tracks area
    sunk(im, 106, 56, 175, 70, fill=BAR_DARK)
    sunk(im, 176, 56, 215, 70, fill=BAR_DARK)
    # Seek bar housing
    sunk(im, 15, 71, 264, 82, fill=BAR_DARK)
    # Transport socket recess
    sunk(im, 14, 86, 239, 107, fill=BAR_DARK)
    # Small original emerald/gold crest badge at bottom-right (247..267, 87..108)
    d = ImageDraw.Draw(im)
    sunk(im, 248, 88, 266, 106, fill=LCD_BG)
    # Crisp geometric wave-bolt emblem
    pts = [(259, 90), (252, 98), (257, 98), (255, 104), (262, 96), (257, 96)]
    d.polygon(pts, fill=GREEN)
    d.line([(259, 90), (252, 98)], fill=GOLD_HI)
    return im


def draw_titlebar_strip(im, x0, y0, title="OMAMP", shade=False):
    w, h = 275, 14
    d = ImageDraw.Draw(im)
    d.rectangle((x0, y0, x0 + w - 1, y0 + h - 1), fill=BAR_MID)
    d.line((x0, y0, x0 + w - 1, y0), fill=RIM_HI)
    d.line((x0, y0 + h - 1, x0 + w - 1, y0 + h - 1), fill=RIM_LO)
    d.line((x0, y0, x0, y0 + h - 1), fill=RIM_HI)
    d.line((x0 + w - 1, y0, x0 + w - 1, y0 + h - 1), fill=RIM_LO)
    # Champagne-gold twin racing trim stripes on left and right of emblem
    # Keep columns 111..164 clear of trim on OMAMP so import-wsz.py's bar metal sample (x=115) is pure dark steel.
    tw = len(title) * 6 - 1
    tx = x0 + (w - tw) // 2
    left_end = min(110, tx - x0 - 6) if not shade else 72
    right_start = max(165, tx - x0 + tw + 6) if not shade else 242
    for seg_a, seg_b in ((19, left_end), (right_start, 241)):
        if seg_b > seg_a:
            d.line((x0 + seg_a, y0 + 4, x0 + seg_b, y0 + 4), fill=GOLD_HI)
            d.line((x0 + seg_a, y0 + 5, x0 + seg_b, y0 + 5), fill=GOLD_MID)
            d.line((x0 + seg_a, y0 + 6, x0 + seg_b, y0 + 6), fill=GOLD_LO)
            d.line((x0 + seg_a, y0 + 8, x0 + seg_b, y0 + 8), fill=GOLD_HI)
            d.line((x0 + seg_a, y0 + 9, x0 + seg_b, y0 + 9), fill=GOLD_MID)
            d.line((x0 + seg_a, y0 + 10, x0 + seg_b, y0 + 10), fill=GOLD_LO)
    # Left small emblem mark (5..14, 2..10)
    d.rectangle((x0 + 6, y0 + 3, x0 + 13, y0 + 10), fill=LCD_BG)
    d.rectangle((x0 + 8, y0 + 5, x0 + 11, y0 + 8), fill=GREEN)
    # Centered title word
    if not shade:
        draw_text5(im, tx + 1, y0 + 5, title, RIM_LO, step=6)
        draw_text5(im, tx, y0 + 4, title, GOLD_HI, step=6)
    else:
        # Windowshade compact time + mini seek LCD wells
        sunk(im, x0 + 78, y0 + 2, x0 + 126, y0 + 11, fill=LCD_BG)
        sunk(im, x0 + 129, y0 + 2, x0 + 240, y0 + 11, fill=LCD_BG)
    # Window buttons at right: min (244), shade (254), close (264)
    for bx, sym in ((244, "_"), (254, "="), (264, "X")):
        key_cap(im, x0 + bx, y0 + 3, 9, 9, down=False)
        draw_mini_win_sym(im, x0 + bx, y0 + 3, sym, down=False)


def draw_mini_win_sym(im, x, y, sym, down=False):
    c = KEY_INK_DOWN if down else KEY_INK
    o = 1 if down else 0
    d = ImageDraw.Draw(im)
    if sym == "_":
        d.line((x + 2 + o, y + 6 + o, x + 6 + o, y + 6 + o), fill=c)
    elif sym == "=":
        d.line((x + 2 + o, y + 3 + o, x + 6 + o, y + 3 + o), fill=c)
        d.line((x + 2 + o, y + 5 + o, x + 6 + o, y + 5 + o), fill=c)
    elif sym == "X":
        d.line((x + 2 + o, y + 2 + o, x + 6 + o, y + 6 + o), fill=c)
        d.line((x + 6 + o, y + 2 + o, x + 2 + o, y + 6 + o), fill=c)


def make_titlebar():
    im = Image.new("RGB", (344, 87), BAR_DARK)
    # Active & inactive titlebars
    draw_titlebar_strip(im, 27, 0, "OMAMP", shade=False)
    draw_titlebar_strip(im, 27, 15, "OMAMP", shade=False)
    # Windowshade active & inactive strips
    draw_titlebar_strip(im, 27, 29, "OMAMP", shade=True)
    draw_titlebar_strip(im, 27, 42, "OMAMP", shade=True)
    # Individual 9x9 window buttons: min (9,0)/(9,9), close (18,0)/(18,9), shade (0,18)/(9,18)
    for (x, y, sym, down) in (
        (0, 0, "=", False), (0, 9, "=", True),
        (9, 0, "_", False), (9, 9, "_", True),
        (18, 0, "X", False), (18, 9, "X", True),
        (0, 18, "=", False), (9, 18, "=", True),
    ):
        key_cap(im, x, y, 9, 9, down=down)
        draw_mini_win_sym(im, x, y, sym, down=down)
    # Shade mini seek groove (0,36,17,7) and thumb (20,36,3,7)
    sunk(im, 0, 36, 16, 42, fill=LCD_BG)
    key_cap(im, 20, 36, 3, 7, down=False)
    return im


def make_cbuttons():
    im = Image.new("RGB", (136, 36), BAR_DARK)
    d = ImageDraw.Draw(im)

    def glyph(kind, x, y, down):
        c = KEY_INK_DOWN if down else KEY_INK
        ox, oy = x + (1 if down else 0), y + (1 if down else 0)
        if kind == "prev":
            d.rectangle((ox + 5, oy + 5, ox + 6, oy + 12), fill=c)
            d.polygon([(ox + 12, oy + 5), (ox + 7, oy + 8), (ox + 12, oy + 12)], fill=c)
            d.polygon([(ox + 17, oy + 5), (ox + 12, oy + 8), (ox + 17, oy + 12)], fill=c)
        elif kind == "play":
            d.polygon([(ox + 8, oy + 4), (ox + 16, oy + 9), (ox + 8, oy + 13)], fill=c)
        elif kind == "pause":
            d.rectangle((ox + 7, oy + 5, ox + 9, oy + 12), fill=c)
            d.rectangle((ox + 12, oy + 5, ox + 14, oy + 12), fill=c)
        elif kind == "stop":
            d.rectangle((ox + 7, oy + 5, ox + 14, oy + 12), fill=c)
        elif kind == "next":
            d.polygon([(ox + 5, oy + 5), (ox + 10, oy + 8), (ox + 5, oy + 12)], fill=c)
            d.polygon([(ox + 10, oy + 5), (ox + 15, oy + 8), (ox + 10, oy + 12)], fill=c)
            d.rectangle((ox + 15, oy + 5, ox + 16, oy + 12), fill=c)
        elif kind == "eject":
            d.polygon([(ox + 11, oy + 4), (ox + 6, oy + 9), (ox + 15, oy + 9)], fill=c)
            d.rectangle((ox + 6, oy + 11, ox + 15, oy + 12), fill=c)

    for down in (False, True):
        yy = 18 if down else 0
        for kind, x, w in (("prev", 0, 23), ("play", 23, 23), ("pause", 46, 23), ("stop", 69, 23), ("next", 92, 22)):
            key_cap(im, x, yy, w, 18, down=down)
            glyph(kind, x, yy, down)
        ey = 16 if down else 0
        key_cap(im, 114, ey, 22, 16, down=down)
        glyph("eject", 114, ey, down)
    return im


def make_shufrep():
    im = Image.new("RGB", (92, 85), BAR_DARK)
    # Repeat (x=0, w=28) and Shuffle (x=28, w=47), 4 rows of 15px
    for row, (on, down) in enumerate(((False, False), (False, True), (True, False), (True, True))):
        y = row * 15
        led = LED_ON if on else LED_OFF
        key_cap(im, 0, y, 28, 15, down=down, led=led, label="REP")
        key_cap(im, 28, y, 47, 15, down=down, led=led, label="SHUFFLE")
    # EQ (0,61) and PL (23,61), 23x12; pressed at +46; on at y=73
    for on, yy in ((False, 61), (True, 73)):
        led = LED_ON if on else LED_OFF
        for down, dx in ((False, 0), (True, 46)):
            key_cap(im, 0 + dx, yy, 23, 12, down=down, led=led, label="EQ")
            key_cap(im, 23 + dx, yy, 23, 12, down=down, led=led, label="PL")
    return im


def make_posbar():
    im = Image.new("RGB", (307, 10), BAR_DARK)
    sunk(im, 0, 1, 247, 8, fill=LCD_BG)
    d = ImageDraw.Draw(im)
    for x in range(4, 244, 6):
        d.line((x, 4, x + 2, 4), fill=LCD_DOT)
    # Thumb up (248, w=29) & down (278, w=29)
    for x0, down in ((248, False), (278, True)):
        key_cap(im, x0, 0, 29, 10, down=down)
        # Machined center grip notches
        o = 1 if down else 0
        for gx in (11, 14, 17):
            d.line((x0 + gx + o, 2 + o, x0 + gx + o, 7 + o), fill=KEY_LO)
            d.line((x0 + gx + 1 + o, 2 + o, x0 + gx + 1 + o, 7 + o), fill=KEY_HI)
    return im


def make_volume():
    im = Image.new("RGB", (68, 433), BAR_DARK)
    d = ImageDraw.Draw(im)
    for i in range(28):
        y = i * 15
        sunk(im, 0, y, 67, y + 12, fill=LCD_BG)
        c = ramp_color(i / 27.0)
        c_hi = mix(c, (255, 255, 255), 0.25)
        c_lo = mix(c, (0, 0, 0), 0.35)
        d.rectangle((2, y + 2, 65, y + 10), fill=c)
        d.line((2, y + 2, 65, y + 2), fill=c_hi)
        d.line((2, y + 10, 65, y + 10), fill=c_lo)
        # Subtle segmented ticks
        for gx in range(6, 64, 4):
            d.line((gx, y + 2, gx, y + 10), fill=c_lo)
    # Thumbs at y=422: down (0,422,14,11), up (15,422,14,11)
    for x0, down in ((0, True), (15, False)):
        key_cap(im, x0, 422, 14, 11, down=down)
        o = 1 if down else 0
        d.line((x0 + 6 + o, 424 + o, x0 + 6 + o, 430 + o), fill=KEY_LO)
        d.line((x0 + 7 + o, 424 + o, x0 + 7 + o, 430 + o), fill=KEY_HI)
    return im


def make_monoster():
    im = Image.new("RGB", (58, 24), BAR_DARK)
    # Active STEREO (0,0,29,12), inactive STEREO (0,12,29,12)
    # Active MONO (29,0,27,12), inactive MONO (29,12,27,12)
    draw_text3(im, 3, 3, "STEREO", GREEN)
    draw_text3(im, 3, 15, "STEREO", GREEN_DIM)
    draw_text3(im, 35, 3, "MONO", GREEN)
    draw_text3(im, 35, 15, "MONO", GREEN_DIM)
    return im


def make_playpaus():
    im = Image.new("RGB", (42, 9), LCD_BG)
    d = ImageDraw.Draw(im)
    # Play (0..8)
    d.polygon([(2, 1), (7, 4), (2, 7)], fill=GREEN)
    # Pause (9..17)
    d.rectangle((10, 1, 12, 7), fill=GOLD_HI)
    d.rectangle((14, 1, 16, 7), fill=GOLD_HI)
    # Stop (18..26)
    d.rectangle((20, 2, 25, 7), fill=GREEN_DIM)
    return im


def make_numbers():
    im = Image.new("RGB", (99, 13), LCD_BG)
    d = ImageDraw.Draw(im)
    # 7-segment coordinates inside a 9x13 cell
    segs = {
        "a": (2, 1, 6, 1),
        "b": (7, 2, 7, 5),
        "c": (7, 7, 7, 10),
        "d": (2, 11, 6, 11),
        "e": (1, 7, 1, 10),
        "f": (1, 2, 1, 5),
        "g": (2, 6, 6, 6),
    }
    digits = {
        0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc",
        5: "afgcd", 6: "afgecd", 7: "abc", 8: "abcdefg", 9: "abfgcd",
    }
    for n in range(10):
        ox = n * 9
        for name, (x0, y0, x1, y1) in segs.items():
            col = GREEN if name in digits[n] else (14, 28, 22)
            d.line((ox + x0, y0, ox + x1, y1), fill=col)
            if name in ("a", "d", "g") and name in digits[n]:
                d.line((ox + x0 + 1, y0, ox + x1 - 1, y1), fill=mix(GREEN, (255, 255, 255), 0.25))
    return im


def make_text():
    im = Image.new("RGB", (155, 18), LCD_BG)
    row0 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ"@ '
    row1 = "0123456789...:-()'-!_+\\/[]^&%,=$#"
    row2 = "     ?*                        "
    for r, line in enumerate((row0, row1, row2)):
        for i, ch in enumerate(line[:31]):
            g = FONT5.get(ch, FONT5[" "])
            for ry, bits in enumerate(g):
                for rx, b in enumerate(bits):
                    if b == "1":
                        im.putpixel((i * 5 + rx, r * 6 + ry), GREEN)
    return im


def make_genex():
    im = Image.new("RGB", (47, 30), BAR_DARK)
    key_cap(im, 0, 0, 47, 15, down=False)
    key_cap(im, 0, 15, 47, 15, down=True)
    return im


def make_gen():
    # import-wsz.py scans row y+3 (91) for contiguous non-edge runs to find 26 letters A-Z,
    # and draws pixels where sum(r,g,b) > 330. Fill each 5x7 letter cell with dark box (>0, !=edge)
    # so every letter is one contiguous run of 5px, separated by 1px edge column.
    sep = (18, 20, 28)
    box = (26, 30, 42)  # sum=98 (<330 so transparent, !=sep so contiguous!)
    im = Image.new("RGB", (195, 96), sep)
    d = ImageDraw.Draw(im)
    x = 2
    for ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
        d.rectangle((x, 88, x + 4, 94), fill=box)
        g = FONT5[ch]
        for ry in range(5):
            for rx in range(5):
                if g[ry][rx] == "1":
                    col = GOLD_HI if ry < 2 else (GOLD_MID if ry < 4 else (164, 130, 56))
                    im.putpixel((x + rx, 89 + ry), col)
                    if ry == 0:
                        im.putpixel((x + rx, 88), mix(GOLD_HI, (255, 255, 255), 0.25))
        x += 6
    return im


def make_pledit():
    im = brushed(280, 186)
    d = ImageDraw.Draw(im)

    def pl_strip(x0, y0, w, h, title=None, caps=False):
        d.rectangle((x0, y0, x0 + w - 1, y0 + h - 1), fill=BAR_MID)
        d.line((x0, y0, x0 + w - 1, y0), fill=RIM_HI)
        d.line((x0, y0 + h - 1, x0 + w - 1, y0 + h - 1), fill=RIM_LO)
        if title:
            # Gold end-caps at 0..3 and 96..99
            for cx in (x0, x0 + w - 4):
                d.rectangle((cx, y0 + 5, cx + 3, y0 + 13), fill=GOLD_MID)
                d.line((cx, y0 + 5, cx + 3, y0 + 5), fill=GOLD_HI)
            tw = len(title) * 5 - 1
            tx = x0 + (w - tw) // 2
            draw_text5(im, tx + 1, y0 + 8, title, RIM_LO)
            draw_text5(im, tx, y0 + 7, title, GOLD_HI)
        elif caps:
            for gy, col in ((6, GOLD_HI), (7, GOLD_MID), (8, GOLD_LO), (11, GOLD_HI), (12, GOLD_MID), (13, GOLD_LO)):
                d.line((x0, y0 + gy, x0 + w - 1, y0 + gy), fill=col)

    # Top row (active): tl(0,0,25,20), title(26,0,100,20), top(127,0,25,20), tr(153,0,25,20)
    pl_strip(0, 0, 25, 20, caps=True)
    d.line((0, 0, 0, 19), fill=RIM_HI)
    d.rectangle((0, 4, 5, 16), fill=BAR_MID)
    pl_strip(26, 0, 100, 20, title="OMAMP PLAYLIST")
    pl_strip(127, 0, 25, 20, caps=True)
    pl_strip(153, 0, 25, 20, caps=True)
    d.rectangle((155, 2, 177, 17), fill=BAR_MID)
    d.line((177, 0, 177, 19), fill=RIM_LO)
    key_cap(im, 156, 3, 9, 9, down=False); draw_mini_win_sym(im, 156, 3, "=", False)
    key_cap(im, 167, 3, 9, 9, down=False); draw_mini_win_sym(im, 167, 3, "X", False)

    # Side rails: left(0,42,12,29), right(31,42,20,29)
    d.rectangle((0, 42, 11, 70), fill=BG_MID)
    d.line((0, 42, 0, 70), fill=RIM_HI); d.line((1, 42, 1, 70), fill=BG_HI)
    d.line((10, 42, 10, 70), fill=RIM_LO); d.line((11, 42, 11, 70), fill=RIM_LO)

    d.rectangle((31, 42, 50, 70), fill=BG_MID)
    sunk(im, 36, 42, 43, 70, fill=LCD_BG)  # scrollbar groove (36,42,8,29)
    d.line((49, 42, 49, 70), fill=RIM_LO); d.line((50, 42, 50, 70), fill=RIM_LO)

    # Close (52,42,9,9), shade (62,42,9,9), scroll thumb (52,53,8,18)
    key_cap(im, 52, 42, 9, 9, down=True); draw_mini_win_sym(im, 52, 42, "X", True)
    key_cap(im, 62, 42, 9, 9, down=True); draw_mini_win_sym(im, 62, 42, "=", True)
    key_cap(im, 52, 53, 8, 18, down=False)

    # Windowshade strips: l(72,42,25,14), m(72,57,25,14), r(99,42,50,14)
    for sx, sy, sw in ((72, 42, 25), (72, 57, 25), (99, 42, 50)):
        d.rectangle((sx, sy, sx + sw - 1, sy + 13), fill=BAR_MID)
        d.line((sx, sy, sx + sw - 1, sy), fill=RIM_HI)
        d.line((sx, sy + 13, sx + sw - 1, sy + 13), fill=RIM_LO)
    d.line((72, 42, 72, 55), fill=RIM_HI)
    d.line((148, 42, 148, 55), fill=RIM_LO)
    key_cap(im, 128, 45, 9, 9, down=False); draw_mini_win_sym(im, 128, 45, "=", False)
    key_cap(im, 138, 45, 9, 9, down=False); draw_mini_win_sym(im, 138, 45, "X", False)

    # Bottom bar: bot(179,0,25,38), bl(0,72,125,38), br(126,72,150,38)
    for bx, by, bw in ((179, 0, 25), (0, 72, 125), (126, 72, 150)):
        d.rectangle((bx, by, bx + bw - 1, by + 37), fill=BG_MID)
        d.line((bx, by, bx + bw - 1, by), fill=RIM_HI)
        d.line((bx, by + 36, bx + bw - 1, by + 36), fill=BG_DARK)
        d.line((bx, by + 37, bx + bw - 1, by + 37), fill=RIM_LO)
    d.line((0, 72, 0, 109), fill=RIM_HI)
    d.line((275, 72, 275, 109), fill=RIM_LO)
    # Classic ADD / REM / SEL / MISC dark recessed keys on bl
    for i, lbl in enumerate(("ADD", "REM", "SEL", "MISC")):
        kx = 14 + i * 26
        key_cap(im, kx, 82, 22, 18, down=False, face=BG_HI, ink=GOLD_HI, label=lbl[:3])
    # Time readout LCD + LIST OPTS key on br
    sunk(im, 132, 82, 220, 96, fill=LCD_BG)
    key_cap(im, 226, 82, 34, 18, down=False, face=BG_HI, ink=GOLD_HI, label="LIST")
    return im


def make_eqmain():
    im = brushed(275, 315)
    d = ImageDraw.Draw(im)
    # Main EQ chassis (0,0,275,116)
    bevel(im, 0, 14, 274, 115, hi=RIM_HI, lo=RIM_LO)
    # Active titlebar at (0,134,275,14) AND copied onto (0,0,275,14)
    draw_titlebar_strip(im, 0, 134, "EQUALIZER", shade=False)
    im.paste(im.crop((0, 134, 275, 148)), (0, 0))
    # Graph well on chassis (86,17,113,19)
    sunk(im, 85, 16, 199, 36, fill=LCD_BG)
    # dB scale marks between Preamp and 60Hz slider (x=42..72)
    for gy, lbl in ((40, "+12"), (67, "0DB"), (94, "-12")):
        draw_text3(im, 46, gy, lbl, (132, 140, 162))
        d.line((62, gy + 2, 72, gy + 2), fill=(68, 74, 96))
    # Band labels under sliders
    for i, lbl in enumerate(("PRE", "60", "170", "310", "600", "1K", "3K", "6K", "12K", "14K", "16K")):
        bx = 21 if i == 0 else 78 + (i - 1) * 18
        tw = len(lbl) * 4 - 1
        draw_text3(im, bx + (14 - tw) // 2, 104, lbl, (164, 172, 196))
    # Slider slots on chassis
    for bx in [21] + [78 + i * 18 for i in range(10)]:
        sunk(im, bx, 38, bx + 13, 100, fill=LCD_BG)
    # Buttons row at y=119: ON (26x12), AUTO (32x12)
    for dx, on, down in ((0, False, False), (59, True, False), (118, False, True), (177, True, True)):
        led = LED_ON if on else LED_OFF
        key_cap(im, 10 + dx, 119, 26, 12, down=down, led=led, label="ON")
        key_cap(im, 36 + dx, 119, 32, 12, down=down, led=led, label="AUTO")
    # Close down (0,125,9,9)
    key_cap(im, 0, 125, 9, 9, down=True); draw_mini_win_sym(im, 0, 125, "X", True)
    # Thumbs (0,164,11,11) & (0,176,11,11)
    for yy, down in ((164, False), (176, True)):
        key_cap(im, 0, yy, 11, 11, down=down)
        o = 1 if down else 0
        d.line((2 + o, yy + 5 + o, 8 + o, yy + 5 + o), fill=KEY_LO)
        d.line((2 + o, yy + 6 + o, 8 + o, yy + 6 + o), fill=KEY_HI)
    # Presets button (224,164,44,12) & down (224,176,44,12)
    key_cap(im, 224, 164, 44, 12, down=False, label="PRESETS")
    key_cap(im, 224, 176, 44, 12, down=True, label="PRESETS")
    # 28 vertical slider background frames at (13,164), 14 cols x 2 rows, step (15,65), size 14x63
    # Frame 0 = lowest (-12dB), Frame 27 = highest (+12dB)
    for i in range(28):
        col, row = i % 14, i // 14
        sx, sy = 13 + col * 15, 164 + row * 65
        sunk(im, sx, sy, sx + 13, sy + 62, fill=LCD_BG)
        c = ramp_color(i / 27.0)
        c_hi = mix(c, (255, 255, 255), 0.2)
        c_lo = mix(c, (0, 0, 0), 0.4)
        d.rectangle((sx + 2, sy + 2, sx + 11, sy + 60), fill=c)
        d.line((sx + 2, sy + 2, sx + 2, sy + 60), fill=c_hi)
        d.line((sx + 11, sy + 2, sx + 11, sy + 60), fill=c_lo)
        # Center zero-dB groove
        d.line((sx + 2, sy + 31, sx + 11, sy + 31), fill=LCD_BG)
    # Graph background (0,294,113,19), spline gradient column (115,294,1,19), preamp line (0,314,113,1)
    d.rectangle((0, 294, 112, 312), fill=LCD_BG)
    d.line((0, 303, 112, 303), fill=(26, 44, 38))
    for gy in range(19):
        im.putpixel((115, 294 + gy), ramp_color(1.0 - gy / 18.0))
    d.line((0, 314, 112, 314), fill=GOLD_MID)
    return im


def make_eq_ex():
    im = Image.new("RGB", (275, 56), BAR_DARK)
    draw_titlebar_strip(im, 0, 0, "EQUALIZER", shade=True)
    draw_titlebar_strip(im, 0, 15, "EQUALIZER", shade=True)
    return im


def make_viscolor():
    lines = ["8,11,16, // background", "18,26,36, // grid dots"]
    # 2..17 = spectrum top (red) to bottom (emerald)
    for i in range(16):
        r, g, b = ramp_color(1.0 - i / 15.0)
        lines.append(f"{r},{g},{b}, // spec {i}")
    # 18..22 = oscilloscope greens
    for k in (1.0, 0.85, 0.7, 0.55, 0.4):
        r, g, b = mix(LCD_BG, GREEN, k)
        lines.append(f"{r},{g},{b}, // osc")
    lines.append("214,224,238, // peak dot")
    return "\n".join(lines) + "\n"


def make_cursor_png(kind):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    out = (12, 14, 20, 255)
    body = (220, 226, 238, 255)
    acc = (46, 244, 116, 255)
    if kind == "normal":
        pts = [(1, 1), (1, 16), (5, 12), (8, 18), (10, 17), (7, 11), (12, 11)]
        d.polygon(pts, fill=body, outline=out)
        d.point((3, 5), fill=acc); d.point((3, 6), fill=acc); d.point((4, 6), fill=acc)
        hot = (1, 1)
    elif kind == "close":
        d.rectangle((2, 2, 14, 14), fill=out)
        d.rectangle((3, 3, 13, 13), fill=body)
        d.line((5, 5, 11, 11), fill=(220, 48, 42, 255), width=2)
        d.line((11, 5, 5, 11), fill=(220, 48, 42, 255), width=2)
        hot = (8, 8)
    elif kind in ("posbar", "volbal"):
        d.polygon([(1, 8), (6, 3), (6, 6), (12, 6), (12, 3), (17, 8), (12, 13), (12, 10), (6, 10), (6, 13)], fill=body, outline=out)
        d.line((7, 8, 11, 8), fill=acc)
        hot = (9, 8)
    elif kind == "eqslid":
        d.polygon([(8, 1), (13, 6), (10, 6), (10, 12), (13, 12), (8, 17), (3, 12), (6, 12), (6, 6), (3, 6)], fill=body, outline=out)
        d.line((8, 7, 8, 11), fill=acc)
        hot = (8, 9)
    elif kind == "psize":
        d.polygon([(2, 2), (9, 2), (7, 4), (12, 9), (14, 7), (14, 14), (7, 14), (9, 12), (4, 7), (2, 9)], fill=body, outline=out)
        hot = (8, 8)
    else:  # titlebar move cross
        d.polygon([(8, 1), (12, 5), (10, 5), (10, 7), (12, 7), (12, 5), (16, 8), (12, 12), (12, 10), (10, 10), (10, 12), (12, 12), (8, 16), (5, 12), (7, 12), (7, 10), (5, 10), (5, 12), (1, 8), (5, 5), (5, 7), (7, 7), (7, 5), (5, 5)], fill=body, outline=out)
        d.rectangle((7, 7, 9, 9), fill=acc)
        hot = (8, 8)
    buf = io.BytesIO()
    im.save(buf, "PNG")
    png = buf.getvalue()
    return struct.pack("<HHHBBBBHHII", 0, 2, 1, 32, 32, 0, 0, hot[0], hot[1], len(png), 22) + png


def to_bmp(im):
    buf = io.BytesIO()
    im.convert("RGB").save(buf, "BMP")
    return buf.getvalue()


def build(out_path):
    out = pathlib.Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheets = {
        "MAIN.BMP": make_main(),
        "TITLEBAR.BMP": make_titlebar(),
        "CBUTTONS.BMP": make_cbuttons(),
        "SHUFREP.BMP": make_shufrep(),
        "POSBAR.BMP": make_posbar(),
        "VOLUME.BMP": make_volume(),
        "BALANCE.BMP": make_volume(),
        "MONOSTER.BMP": make_monoster(),
        "PLAYPAUS.BMP": make_playpaus(),
        "NUMBERS.BMP": make_numbers(),
        "TEXT.BMP": make_text(),
        "GENEX.BMP": make_genex(),
        "GEN.BMP": make_gen(),
        "PLEDIT.BMP": make_pledit(),
        "EQMAIN.BMP": make_eqmain(),
        "EQ_EX.BMP": make_eq_ex(),
    }
    pledit_txt = "[Text]\nNormal=#24E86A\nCurrent=#FFFFFF\nNormalBG=#080B10\nSelectedBG=#1E467A\nFont=Liberation Sans\n"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, im in sheets.items():
            zf.writestr(name, to_bmp(im))
        zf.writestr("PLEDIT.TXT", pledit_txt)
        zf.writestr("VISCOLOR.TXT", make_viscolor())
        for cname, kind in (
            ("NORMAL.CUR", "normal"), ("TITLEBAR.CUR", "titlebar"), ("CLOSE.CUR", "close"),
            ("POSBAR.CUR", "posbar"), ("VOLBAL.CUR", "volbal"), ("EQSLID.CUR", "eqslid"), ("PSIZE.CUR", "psize"),
            ("PNORMAL.CUR", "normal"), ("PTBAR.CUR", "titlebar"), ("PCLOSE.CUR", "close"),
            ("EQNORMAL.CUR", "normal"), ("EQTITLE.CUR", "titlebar"), ("EQCLOSE.CUR", "close"),
        ):
            zf.writestr(cname, make_cursor_png(kind))
    print(f"Built {out} ({out.stat().st_size} bytes)")


if __name__ == "__main__":
    dest = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "omamp-classic.wsz")
    build(dest)
