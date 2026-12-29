#!/usr/bin/env python3
"""Made-up .wsz archives for the tests: plain colors in every sheet a classic skin has, and some that must be refused."""
import io, pathlib, struct, sys, zipfile
from PIL import Image, ImageDraw

SHEETS = dict(main=(275, 116), cbuttons=(136, 36), shufrep=(92, 85), titlebar=(344, 87), posbar=(307, 10), volume=(68, 433),
              balance=(68, 433), pledit=(280, 186), monoster=(58, 24), text=(155, 18), playpaus=(42, 9), numbers=(99, 13))
out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)


def sheet(size, ground, ink):
    image = Image.new("RGB", size, ground)
    draw = ImageDraw.Draw(image)
    for x in range(0, size[0], 9):
        draw.rectangle((x + 2, 1, x + 4, size[1] - 2), fill=ink)
    data = io.BytesIO()
    image.save(data, "BMP")
    return data.getvalue()


def skin(name, ground, ink, extra=(), prefix="", eq=()):
    with zipfile.ZipFile(out / name, "w", zipfile.ZIP_DEFLATED) as archive:
        for key, size in [*SHEETS.items(), *eq]:
            archive.writestr(f"{prefix}{key.upper()}.BMP", sheet(size, ground, ink))
        archive.writestr(prefix + "PLEDIT.TXT", "[Text]\nNormal=#00FF00\nCurrent=#FFFFFF\nNormalBG=#000000\nSelectedBG=#0000C6\n")
        archive.writestr(prefix + "VISCOLOR.TXT", "".join(f"{i * 10},{255 - i * 10},40,\n" for i in range(24)))
        for path, data in extra:
            archive.writestr(path, data)


# The stock skin has a whole equalizer, the red one stops before its sliders and has no rolled-up strip, "slip" has none.
skin("base.wsz", "#303048", "#c0c0d0", eq=[("eqmain", (275, 315)), ("eq_ex", (275, 56))])
skin("Red #1 %20 é.wsz", "#802020", "#ffe0a0", eq=[("eqmain", (275, 163))])
skin("slip.wsz", "#204080", "#ffffff", [("../../../escaped.txt", b"x"), ("/tmp/omarchy-spotify-escaped.bmp", b"x")], "../../")
(out / "cut.wsz").write_bytes((out / "base.wsz").read_bytes()[:900])
(out / "words.wsz").write_text("not a skin")
with zipfile.ZipFile(out / "modern.wal", "w") as archive:
    archive.writestr("skin.xml", "<WinampAbstractionLayer/>")
with zipfile.ZipFile(out / "nomain.wsz", "w") as archive:
    archive.writestr("readme.txt", "hello")


def pointer(bits, hot=(3, 5), size=32, kind=2):
    """A .cur: a red block with a hole in it, see-through all around."""
    def inside(x, y):
        return 4 <= x < 20 and 6 <= y < 24 and not (10 <= x < 12 and 10 <= y < 12)
    colors, body = b"", b""
    if bits <= 8:
        table = [(0, 0, 0), (0, 0, 255)] + [(9, 9, 9)] * ((1 << bits) - 2)
        colors = b"".join(bytes(c) + b"\0" for c in table)
    line = (size * bits + 31) // 32 * 4
    for y in reversed(range(size)):
        if bits <= 8:
            number = 0
            for x in range(size):
                number = number << bits | inside(x, y)
            row = number.to_bytes(size * bits // 8, "big")
        else:
            row = b"".join((b"\0\0\xff" + b"\xff" * (bits == 32)) if inside(x, y) else b"\0" * (bits // 8) for x in range(size))
        body += row + bytes(line - len(row))
    for y in reversed(range(size)):
        body += sum((not inside(x, y)) << (size - 1 - x) for x in range(size)).to_bytes(size // 8, "big")
    data = struct.pack("<IiiHHIIiiII", 40, size, size * 2, 1, bits, 0, len(body), 0, 0, 0, 0) + colors + body
    return struct.pack("<HHH", 0, kind, 1) + struct.pack("<BBBBHHII", size, size, 0, 0, *hot, len(data), 22) + data


def moving(frames, rates):
    part = lambda tag, data: tag + struct.pack("<I", len(data)) + data + b"\0" * (len(data) & 1)
    icons = b"".join(part(b"icon", frame) for frame in frames)
    return part(b"RIFF", b"ACON" + part(b"anih", struct.pack("<9I", 36, len(frames), len(rates), 0, 0, 0, 0, 10, 1))
        + part(b"rate", struct.pack(f"<{len(rates)}I", *rates)) + part(b"LIST", b"fram" + icons))


speck = pointer(24)
speck = speck[:62] + bytes(32 * 32 * 3) + b"\xff" * 127 + b"\xfe"
picture = io.BytesIO()
Image.new("RGBA", (32, 32), (255, 0, 0, 255)).save(picture, "PNG")
skin("hands.wsz", "#404040", "#ffffff", [
    ("Cursors/NORMAL.CUR", pointer(1)), ("Cursors/TitleBar.cur", pointer(4)), ("Cursors/posbar.cur", pointer(8)), ("Cursors/VolBar.cur", pointer(24)),
    ("Cursors/eqslid.cur", pointer(32)), ("Cursors/psize.cur", moving([pointer(4), pointer(4, (1, 1))], [6, 12])),
    ("Cursors/songname.cur", struct.pack("<HHHBBBBHHII", 0, 2, 1, 32, 32, 0, 0, 7, 8, len(picture.getvalue()), 22) + picture.getvalue()),
    ("Cursors/close.cur", b"not a pointer"), ("Cursors/min.cur", pointer(4)[:90]), ("Cursors/winbut.cur", speck), ("Cursors/ptbar.cur", b""),
    ("Cursors/pvscroll.cur", struct.pack("<HHHBBBBHHII", 0, 2, 1, 32, 32, 0, 0, 0, 0, 1 << 31, 1 << 31)), ("Cursors/pclose.cur", b"RIFF\xff\xff\xff\xffACONanih"),
    ("Cursors/other.cur", pointer(4))])
