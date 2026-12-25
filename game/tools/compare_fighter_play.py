#!/usr/bin/env python3
"""Gameplay frames: reference left, ours right, same pose, scale and pixel size.

compare_fighter_play.py <render dir> <reference frame dir>   writes play_pairs.png
Reference frames are looked at only. Ours is first reduced to the reference resolution.
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

out, refs = Path(sys.argv[1]), Path(sys.argv[2])
heads = json.loads((out/'play.json').read_text())
# file, crop box, neck pivot (x, y), build units per reference pixel, source
FRAMES = {
    'p1': ('play_4fb79.png', (0, 150, 378, 720), (216, 392), .42, '4FB 79.0'),
    'p2': ('p2_play_34.png', (0, 0, 220, 290), (88, 86), 1.2, 'gZv'),
    'p3': ('p3_play_34guard.png', (0, 0, 340, 570), (140, 162), .64, '4FB 1064'),
    'p4': ('p4_play_34.png', (0, 0, 85, 140), (46, 56), 2.5, 'gameplay'),
    'bao': ('play_4fb79.png', (980, 50, 1280, 720), (1178, 262), .47, '4FB 79.0'),
}
H = 900
cells = []
for who in heads:
    name, box, neck, unit, source = FRAMES[who]
    reference = Image.open(refs/name).convert('RGB').crop(box)
    k = 3*unit    # our render has 3 px per build unit in the body plane
    x, y = heads[who]
    left, top = x-(neck[0]-box[0])*k, y-(neck[1]-box[1])*k
    image = Image.open(out/f'play_{who}.png').convert('RGB')
    wide = Image.new('RGB', (image.width+1600, image.height+1600), image.getpixel((2, 2)))
    wide.paste(image, (800, 800))
    mine = wide.crop([round(v+800) for v in (left, top, left+reference.width*k, top+reference.height*k)])
    mine = mine.resize(reference.size, Image.LANCZOS)
    size = (round(reference.width*H/reference.height), H)
    pair = Image.new('RGB', (size[0]*2+10, H+26), '#15171b')
    for i, (part, label) in enumerate(((reference, f'REFERENCE {source}'), (mine, f'OURS {who}'))):
        pair.paste(part.resize(size, Image.BICUBIC), (i*(size[0]+10), 26))
        ImageDraw.Draw(pair).text((i*(size[0]+10)+6, 7), label, fill='white')
    pair.save(out/f'play_pair_{who}.png')
    cells.append(pair)
sheet = Image.new('RGB', (sum(c.width+30 for c in cells), H+26))
x = 0
for cell in cells:
    sheet.paste(cell, (x, 0))
    x += cell.width+30
sheet.save(out/'play_pairs.png')
