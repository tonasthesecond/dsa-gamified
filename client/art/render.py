"""Render every .txt sprite under a folder into one upscaled preview sheet.

Usage: python3 render.py <art folder> <out.png>
"""
import pathlib
import sys

from PIL import Image, ImageDraw

SCALE = 10
PAD = 24
PER_ROW = 6
CELL = 16 * SCALE + PAD
INK, EMPTY, BG = (235, 235, 220), (40, 40, 52), (24, 24, 32)

root, out = pathlib.Path(sys.argv[1]), sys.argv[2]
files = sorted(root.glob("units/*.txt")) + sorted(root.glob("icons/*.txt"))
rows = (len(files) + PER_ROW - 1) // PER_ROW
img = Image.new("RGB", (PER_ROW * CELL + PAD, rows * (CELL + 16) + PAD), BG)
draw = ImageDraw.Draw(img)
for i, f in enumerate(files):
    x = PAD + (i % PER_ROW) * CELL
    y = PAD + (i // PER_ROW) * (CELL + 16)
    draw.text((x, y - 16), f.stem, fill=(200, 200, 200))
    grid = [line for line in f.read_text().splitlines() if line.strip()]
    for r, row in enumerate(grid):
        for c, ch in enumerate(row):
            colour = INK if ch == "#" else EMPTY
            px, py = x + c * SCALE, y + r * SCALE
            draw.rectangle([px, py, px + SCALE - 2, py + SCALE - 2], fill=colour)
img.save(out)
