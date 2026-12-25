"""Pair reference editor frames (left) with our captures (right).
usage: editor_catalog_sbs.py <reference frames dir> <captures dir> <output dir>
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ref, ours, out = map(Path, sys.argv[1:4])
out.mkdir(parents=True, exist_ok=True)
R, C, V, F = "rACwTMDssIE", "cOZJkHw1MEw", "VW8aosiPlMI", "4FBm7_KmQbI"
GRID = (100, 185, 740, 625)
CASE = (820, 100, 1200, 640)
# reference frame, our capture: same category and the same three rows
GRIDS = {
    "head": [(f"{R}_259", "head_r1")],
    "top": [(f"{R}_263.5", "top_r1"), (f"{R}_268", "top_r4"), (f"{V}_566.9", "top_r5")],
    "hands": [(f"{R}_271", "hands_r1"), (f"{R}_274", "hands_r2")],
    "legs": [(f"{R}_276", "legs_r1"), (f"{R}_279.5", "legs_r4")],
    "feet": [(f"{R}_284", "feet_r1"), (f"{V}_577", "feet_r3")],
    "eyes": [(f"{R}_290", "eyes_r1"), (f"{C}_557", "eyes_r1"), (f"{V}_581.5", "eyes_r1")],
    "hair": [(f"{R}_292", "hair_r1"), (f"{R}_296", "hair_r3")],
}
CASES = [(f"{C}_567", "pins_tang_y0"), (f"{R}_269", "frog_y0"), (f"{R}_294", "bear_y0"),
         (f"{F}_660", "hero_y0"), (f"{C}_558", "smile_y0"), (f"{C}_532", "ochre_y0"), (f"{R}_274", "boxer_y0")]


def pair(rows, box, target):
    w, h = box[2] - box[0], box[3] - box[1]
    rows = [(a, b) for a, b in rows if (ref / f"{a}.jpg").exists() and (ours / f"{b}.png").exists()]
    if not rows:
        return
    sheet = Image.new("RGB", (2 * w + 6, len(rows) * (h + 18)), "white")
    pen = ImageDraw.Draw(sheet)
    for i, (a, b) in enumerate(rows):
        y = i * (h + 18)
        pen.text((4, y + 3), f"REFERENCE {a}s", fill="black")
        pen.text((w + 10, y + 3), f"OURS {b}", fill="black")
        sheet.paste(Image.open(ref / f"{a}.jpg").convert("RGB").crop(box), (0, y + 18))
        sheet.paste(Image.open(ours / f"{b}.png").convert("RGB").crop(box), (w + 6, y + 18))
    sheet.save(out / target, quality=88)


for name, rows in GRIDS.items():
    pair(rows, GRID, f"sbs_{name}.jpg")
for rows in CASES:
    pair([rows], CASE, f"sbs_case_{rows[1][:-3]}.jpg")
