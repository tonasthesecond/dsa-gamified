"""Render every .txt sprite under a folder into one upscaled preview sheet, in its colours.

`#` is white ink, `.` empty, any other character a colour from <art folder>/palette.txt or the
sprite's own `<char>=#rrggbb` lines (as LookCatalog reads them). Icons are drawn twice as large.

Usage: python3 render.py <art folder> <out.png>
"""
import pathlib
import re
import sys

from PIL import Image, ImageDraw

SCALE = 10
PAD = 24
PER_ROW = 6
CELL = 16 * SCALE + PAD
INK, EMPTY, BG = (255, 255, 255), (40, 40, 52), (24, 24, 32)
ENTRY = re.compile(r"^(\S)=#?([0-9a-fA-F]{6})\b")


def read_palette(text):
    """char -> (r, g, b) for every `<char>=#rrggbb` line."""
    found = {}
    for line in text.splitlines():
        m = ENTRY.match(line.strip())
        if m and m.group(1) != "#":
            found[m.group(1)] = tuple(int(m.group(2)[i:i + 2], 16) for i in (0, 2, 4))
    return found


def read_sprite(path, shared):
    """The grid rows and the colours they use."""
    colours = dict(shared)
    colours.update(read_palette(path.read_text()))
    rows = [ln.strip() for ln in path.read_text().splitlines() if ln.strip() and not ENTRY.match(ln.strip())]
    return rows, colours


root, out = pathlib.Path(sys.argv[1]), sys.argv[2]
palette_file = root / "palette.txt"
shared = read_palette(palette_file.read_text()) if palette_file.exists() else {}
files = sorted(root.glob("units/*.txt")) + sorted(root.glob("icons/*.txt"))
rows = (len(files) + PER_ROW - 1) // PER_ROW
img = Image.new("RGB", (PER_ROW * CELL + PAD, rows * (CELL + 16) + PAD), BG)
draw = ImageDraw.Draw(img)
for i, f in enumerate(files):
    x = PAD + (i % PER_ROW) * CELL
    y = PAD + (i // PER_ROW) * (CELL + 16)
    grid, colours = read_sprite(f, shared)
    side = max(len(grid), max((len(r) for r in grid), default=0))
    scale = SCALE if side > 8 else SCALE * 2
    draw.text((x, y - 16), "%s (%dx%d)" % (f.stem, max(len(r) for r in grid), len(grid)), fill=(200, 200, 200))
    for r, row in enumerate(grid):
        for c, ch in enumerate(row):
            colour = INK if ch == "#" else colours.get(ch, EMPTY)
            px, py = x + c * scale, y + r * scale
            draw.rectangle([px, py, px + scale - 1, py + scale - 1], fill=colour)
img.save(out)
