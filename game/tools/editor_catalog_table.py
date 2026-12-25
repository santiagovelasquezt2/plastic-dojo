"""Catalogue of every editor option: reference crop beside ours, median colour, size.
usage: editor_catalog_table.py <reference frames dir> <captures dir> <output dir>
Writes catalog_<tab>.jpg (reference left, ours right in each pair) and catalog.tsv.
"""
import sys
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ref, ours, out = map(Path, sys.argv[1:4])
out.mkdir(parents=True, exist_ok=True)
R, C, V = "rACwTMDssIE", "cOZJkHw1MEw", "VW8aosiPlMI"
# reference frame, first visible row, columns/rows of the parts to take from it
SOURCES = {
    "head": [(f"{R}_259", 0, range(10))],
    "top": [(f"{R}_263.5", 0, range(12)), (f"{R}_268", 3, [13, 14, 15, 17, 18, 23]), (f"{V}_568.94", 1, [12]),
            (f"{V}_566.9", 4, [16, 24, 25])],
    "hands": [(f"{R}_271", 0, [0, 1, 2, 3, 4, 5, 6, 7, 8, 11])],
    "legs": [(f"{R}_276", 0, range(12)), (f"{R}_279.5", 3, [13, 14, 15, 16, 18])],
    "feet": [(f"{R}_284", 0, range(12)), (f"{V}_577", 2, [12, 13, 14, 15])],
    "eyes": [(f"{R}_290", 0, [1, 3]), (f"{V}_581.5", 0, [2]), (f"{C}_557", 0, [7])],
    "hair": [(f"{R}_292", 0, range(1, 12)), (f"{R}_296", 2, [13, 14, 18])],
}


def shape(im):
    """Median, 85th percentile and size of the part inside its white cut line."""
    edge = np.asarray(im).astype(int)
    pink = (edge[..., 0] > 180) & (edge[..., 1] < 70) & (edge[..., 2] > 90)
    if pink.sum() > 700:                      # the focus box: measure inside it
        im = im.crop((14, 14, im.width-14, im.height-14))
    a = np.asarray(im).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    back = ((r > 195) & (g > 130) & (b < 120)) | ((r > 205) & (g > 200) & (b > 150)) | ((r > 185) & (g < 60) & (b > 80))
    h, w = back.shape
    seen = np.zeros_like(back)
    todo = deque((y, x) for y in range(h) for x in range(w) if y in (0, h-1) or x in (0, w-1))
    while todo:
        y, x = todo.popleft()
        if 0 <= y < h and 0 <= x < w and back[y, x] and not seen[y, x]:
            seen[y, x] = True
            todo.extend(((y+1, x), (y-1, x), (y, x+1), (y, x-1)))
    m = ~seen
    for _ in range(3):
        m[1:-1, 1:-1] &= m[2:, 1:-1] & m[:-2, 1:-1] & m[1:-1, 2:] & m[1:-1, :-2]
    m[:3] = m[-3:] = False
    m[:, :3] = m[:, -3:] = False
    if m.sum() < 60:
        return None
    y, x = np.nonzero(m)
    return np.median(a[m], 0), np.percentile(a[m], 85, 0), np.ptp(x)+7, np.ptp(y)+7


def text(c):
    return "#" + "".join(f"{int(v):02x}" for v in c)


lines = ["tab\tindex\tretail median\tours median\tretail p85\tours p85\tretail size\tours size"]
for tab, sources in SOURCES.items():
    cells = []
    for frame, first, indices in sources:
        reference = Image.open(ref / f"{frame}.jpg").convert("RGB")
        for index in indices:
            row, col = index // 4, index % 4
            page = next(p for p in (sorted(ours.glob(f"{tab}_r*.png"), key=lambda p: -int(p.stem.split("_r")[1])))
                        if int(p.stem.split("_r")[1])-1 <= row)
            top = row-int(page.stem.split("_r")[1])+1
            if frame.startswith(R):
                x, y = 196+147*col, 265+143*(row-first)
            else:
                x, y = 181+152*col, 254+144*(row-first)
            box = lambda cx, cy: (cx-64, cy-54, cx+64, cy+54)
            a = reference.crop(box(x, y))
            b = Image.open(page).convert("RGB").crop(box(183+153*col, 259+144*top))
            cells.append((index, a, b))
            m, n = shape(a), shape(b)
            if m and n:
                lines.append("\t".join([tab, str(index), text(m[0]), text(n[0]), text(m[1]), text(n[1]),
                                        f"{m[2]}x{m[3]}", f"{n[2]}x{n[3]}"]))
            else:
                lines.append(f"{tab}\t{index}\tunmeasured")
    cells.sort(key=lambda c: c[0])
    wide = 4
    sheet = Image.new("RGB", (wide*(2*192+12), -(-len(cells)//wide)*(162+18)), "white")
    pen = ImageDraw.Draw(sheet)
    for k, (index, a, b) in enumerate(cells):
        x, y = k % wide*(2*192+12), k//wide*(162+18)
        pen.text((x+4, y+3), f"{tab} {index}: REFERENCE | OURS", fill="black")
        sheet.paste(a.resize((192, 162), 3), (x, y+18))
        sheet.paste(b.resize((192, 162), 3), (x+194, y+18))
    sheet.save(out / f"catalog_{tab}.jpg", quality=88)
(out / "catalog.tsv").write_text("\n".join(lines) + "\n")
