#!/usr/bin/env python3
"""Reference selector panel (left) against our front render (right), with widths.

compare_fighter_models.py <render dir with turn_*.png> [who ...]
Writes front_<who>.png pairs and widths.md. One panel pixel is one build unit.
Reference panels are looked at and measured only.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

REFS = Path(__file__).resolve().parents[2] / 'research/spec/frames/characters'
PANEL = {'p1': ('fighter_jackets', 0), 'p2': ('fighter_masks', 0), 'p3': ('fighter_jackets', 320),
         'p4': ('fighter_wraps', 0), 'bao': ('fighter_wraps', 320)}
# Landmark rows, in the panel ruler. Skips rows where a fist touches the hip.
ROWS = {'hair/hat': (90, 106), 'face': (118, 140), 'chest+arms': (180, 198), 'biceps..elbow': (204, 222),
        'cuffs': (236, 250), 'fists+hips': (270, 296), 'knees': (312, 330), 'shins': (340, 362),
        'ankles': (374, 386), 'feet': (400, 414)}


def background(rgb, reference):
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    if reference:
        return (r > 205) & (g > 165) & (b < 75) & (r-g < 75)
    return (abs(r-rgb[2, 2, 0].astype(int)) + abs(g-rgb[2, 2, 1].astype(int)) + abs(b-rgb[2, 2, 2].astype(int))) < 24


def reference(who):
    name, x = PANEL[who]
    return Image.open(REFS/f'{name}.jpg').convert('RGB').crop((x, 0, x+320, 450))


def ours(folder, who, view=0):
    sheet = Image.open(folder/f'turn_{who}.png').convert('RGB')
    w = 720
    cell = sheet.crop((view*w, 0, (view+1)*w, sheet.height)).resize((w//3, sheet.height//3), Image.LANCZOS)
    panel = Image.new('RGB', (320, 450), cell.getpixel((2, 2)))
    panel.paste(cell, ((320-cell.width)//2, 0))
    return panel


def figure(image, is_retail):
    mask = ~background(np.asarray(image), is_retail)
    # The panel frame and slider lie outside the figure.
    mask[:, :66] = mask[:, 256:] = False
    mask[:50] = mask[424:] = False
    return mask


def main():
    folder = Path(sys.argv[1])
    lines = ['Silhouette pixels per row (sum of all parts), mean over the rows. Reference / ours / difference.', '']
    whos = sys.argv[2:] or list(PANEL)
    for who in whos:
        a, b = reference(who), ours(folder, who)
        ma, mb = figure(a, True), figure(b, False)
        # Align soles and centre lines before scoring.
        def base(m):
            ys, xs = np.nonzero(m)
            return ys.max(), np.median(xs)
        (ya, xa), (yb, xb) = base(ma), base(mb)
        best = max((np.logical_and(ma, t).sum()/np.logical_or(ma, t).sum(), dy, dx)
                   for dy in range(-6, 7) for dx in range(-6, 7)
                   for t in [np.roll(mb, (dy, dx), (0, 1))])
        mb = np.roll(mb, best[1:], (0, 1))
        lines += [f'### {who}  IoU {best[0]:.3f}  (shift y {best[1]:+d}, x {best[2]:+d}; sole {ya}/{yb})', '',
                  '| rows | reference | ours | diff |', '|---|---:|---:|---:|']
        for label, (lo, hi) in ROWS.items():
            wa, wb = ma[lo:hi].sum(1).mean(), mb[lo:hi].sum(1).mean()
            lines.append(f'| {label} {lo}-{hi} | {wa:.1f} | {wb:.1f} | {100*(wb-wa)/wa:+.1f}% |')
        lines.append('')
        k = 3
        pair = Image.new('RGB', (320*k*3, 450*k+30), '#1d1f24')
        over = np.zeros((450, 320, 3), np.uint8)
        over[ma & mb] = (90, 90, 90)
        over[ma & ~mb] = (255, 60, 40)
        over[mb & ~ma] = (60, 150, 255)
        for i, (im, text) in enumerate([(a, f'REFERENCE {who}'), (b, f'OURS {who}'),
                                        (Image.fromarray(over), 'red: reference only, blue: ours only')]):
            pair.paste(im.resize((320*k, 450*k), Image.BICUBIC), (i*320*k, 30))
            ImageDraw.Draw(pair).text((i*320*k+8, 8), text, fill='white')
        pair.save(folder/f'front_{who}.png')
    (folder/'widths.md').write_text('\n'.join(lines))
    print('\n'.join(lines))


if __name__ == '__main__':
    main()
