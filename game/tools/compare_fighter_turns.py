#!/usr/bin/env python3
"""Reference left, ours right, at the nearest camera yaw. Body height is equalised.

compare_fighter_turns.py <render dir> <reference crop dir>   writes turnaround_<who>.png
A view without reference footage says so instead of showing ours alone as a match.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]/'research/spec/frames/characters'
YAWS = [0, 45, 90, 180, -45, -70]
# view: (reference file, crop or None, our yaw, note)
VIEWS = {
    'p1': [('fighter_jackets.jpg', (0, 0, 320, 450), 0, 'front, G 36'), ('p1_34.png', None, 45, '3/4, 4FB 656.07'),
           ('p1_side.png', None, -70, 'side about 70 deg, 4FB 655.27'), (None, None, 180, 'back')],
    'p2': [('fighter_masks.jpg', (0, 0, 320, 450), 0, 'front, G 41.25'), (None, None, 45, '3/4 standing'),
           ('p2_side.png', None, -70, 'side in play, gZv 196.4, arms raised'), (None, None, 180, 'back')],
    'p3': [('fighter_jackets.jpg', (320, 0, 640, 450), 0, 'front, G 34'), (None, None, 45, '3/4 standing'),
           ('p3_side.png', None, 45, 'side in play, gZv 192.6, arms raised'), (None, None, 180, 'back')],
    'p4': [('fighter_wraps.jpg', (0, 0, 320, 450), 0, 'front, cOZ 41'), ('p4_34_spin.png', None, -45, '3/4, cOZ 39.62'),
           ('p4_side_spin_bald.png', None, -70, 'side, cOZ 39.60, hair not loaded in reference'), (None, None, 180, 'back')],
    'bao': [('fighter_wraps.jpg', (320, 0, 640, 450), 0, 'front, G 40.75'), ('tang_turn.jpg', None, 45, '3/4 bust, U 19.03'),
             ('tang_side.jpg', None, 90, 'side bust, U 19.165'), ('tang_back.jpg', None, 180, 'back bust, U 19.35')],
}
BUST = {'tang_turn.jpg', 'tang_side.jpg', 'tang_back.jpg'}
W, H = 420, 900


def fit(image):
    k = min(W/image.width, H/image.height)
    image = image.resize((round(image.width*k), round(image.height*k)), Image.BICUBIC)
    cell = Image.new('RGB', (W, H), '#15171b')
    cell.paste(image, ((W-image.width)//2, (H-image.height)//2))
    return cell


def body(image):
    """Trim our plain background, keep a small margin."""
    px = np.asarray(image).astype(int)
    ys, xs = np.nonzero(np.abs(px-px[2, 2]).sum(2) > 30)
    return image.crop((max(0, xs.min()-30), max(0, ys.min()-30), min(image.width, xs.max()+30), min(image.height, ys.max()+30)))


out, refs = Path(sys.argv[1]), Path(sys.argv[2])
for who, views in VIEWS.items():
    path = out/f'turn_{who}.png'
    if not path.exists():
        continue
    sheet = Image.open(path).convert('RGB')
    board = Image.new('RGB', (len(views)*(2*W+20), H+34), '#1d1f24')
    draw = ImageDraw.Draw(board)
    for i, (name, crop, yaw, note) in enumerate(views):
        x = i*(2*W+20)
        k = YAWS.index(yaw)
        mine = sheet.crop((k*720, 0, (k+1)*720, 1350))
        if name:
            reference = Image.open((ROOT if name.endswith('.jpg') else refs)/name).convert('RGB')
            reference = reference.crop(crop) if crop else reference
            if name in BUST:
                reference = reference.crop((0, 0, reference.width//2, reference.height)) if reference.width > 1000 else reference
                mine = body(mine)
                mine = mine.crop((0, 0, mine.width, int(mine.height*.52)))
            elif crop:
                reference, mine = reference.crop((66, 50, 254, 430)), body(mine)
            else:
                mine = body(mine)
            board.paste(fit(reference), (x, 34))
        else:
            draw.text((x+90, 450), 'NO REFERENCE FOOTAGE FOUND\nfor this view', fill='#ff9080')
            mine = body(mine)
        board.paste(fit(mine), (x+W, 34))
        draw.text((x+8, 10), f'REFERENCE {who} {note}' if name else f'{who} {note}: ours is inferred', fill='white')
        draw.text((x+W+8, 10), f'OURS yaw {yaw}', fill='white')
    board.save(out/f'turnaround_{who}.png')
    print('saved', out/f'turnaround_{who}.png')
