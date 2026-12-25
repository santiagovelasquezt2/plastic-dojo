#!/usr/bin/env python3
"""P2 in both outfits: reference left, ours right, equal body height.

compare_p2_redo.py <render dir> <reference frame dir>
Reference frames are looked at only. Heights are hat tip to sole.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

out, refs = Path(sys.argv[1]), Path(sys.argv[2])
ROOT = Path(__file__).resolve().parents[2]/'research/spec/frames/characters'
H = 1000


def ours(who, k):
    sheet = Image.open(out/f'turn_{who}.png').convert('RGB')
    image = sheet.crop((k*720, 0, k*720+720, 1350))
    px = np.asarray(image).astype(int)
    ys, _ = np.nonzero(np.abs(px-px[2, 2]).sum(2) > 40)
    return image, ys.min(), ys.max()


def fit(image, top, bottom, centre, width=560):
    """Scale so top..bottom spans H, keep a margin, centre the body."""
    k = H/(bottom-top)
    w = width/k
    box = [round(v) for v in (centre-w/2, top-40/k, centre+w/2, bottom+40/k)]
    return image.crop(box).resize((width, H+80), Image.LANCZOS)


# file, crop hat tip y, sole y, body centre x, in the source frame
duel = Image.open(refs/'sel_front.png').convert('RGB')
# The same hat is 8.4% narrower in this capture than in G. Undo the squeeze.
duel = duel.resize((round(duel.width*1.084), duel.height), Image.LANCZOS)
red = Image.open(ROOT/'fighter_masks.jpg').convert('RGB')
board = Image.new('RGB', (4*560+30, H+80+30), '#1d1f24')
draw = ImageDraw.Draw(board)
pairs = [('duel', duel, (190, 547, 538), 'REFERENCE 5bf 59.25'), ('p2', red, (64, 423, 158), 'REFERENCE G 41.25')]
for i, (who, image, (top, bottom, x), name) in enumerate(pairs):
    x0 = i*(2*560+30)
    board.paste(fit(image, top, bottom, x), (x0, 30))
    mine, t, b = ours(who, 0)
    board.paste(fit(mine, t, b, 360), (x0+560, 30))
    draw.text((x0+8, 8), name, fill='white')
    draw.text((x0+568, 8), f'OURS {who}', fill='white')
board.save(out/'front_pairs.png')

# Guard of 5bf 61.5 s. Same squeeze, same ruler: hat tip to the lower sole.
if (out/'guard_duel.png').exists():
    guard = Image.open(refs/'sel_guard.png').convert('RGB')
    guard = guard.resize((round(guard.width*1.084), guard.height), Image.LANCZOS)
    image = Image.open(out/'guard_duel.png').convert('RGB')
    px = np.asarray(image).astype(int)
    ys, xs = np.nonzero(np.abs(px-px[2, 2]).sum(2) > 40)
    hat = xs[ys < ys.min()+30].mean()
    pair = Image.new('RGB', (1500, H+110), '#1d1f24')
    pair.paste(fit(guard, 220, 571, 514, 740), (0, 30))
    wide = Image.new('RGB', (image.width+400, image.height), image.getpixel((2, 2)))
    wide.paste(image, (200, 0))
    image, hat = wide, hat+200
    pair.paste(fit(image, ys.min(), ys.max(), hat, 740), (760, 30))
    pen = ImageDraw.Draw(pair)
    pen.text((8, 8), 'REFERENCE 5bf 61.5', fill='white')
    pen.text((768, 8), 'OURS duel', fill='white')
    pair.save(out/'guard_pair.png')

turns = Image.new('RGB', (6*400, 2*750))
for r, who in enumerate(('duel', 'p2')):
    for k in range(6):
        turns.paste(ours(who, k)[0].resize((400, 750), Image.LANCZOS), (k*400, r*750))
turns.save(out/'ours_turnaround.png')
